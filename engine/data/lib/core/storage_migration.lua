-- Jednorazowe przeniesienie starych numerow storage (audyt 26.11.2026, znaleziska 04-01 i 09-04).
--
-- Co bylo zle:
--   * drzewka czarow trzymaly wybor drzewka w 47000 i punkty czaru w 47000 + id czaru, a wezly Fate
--     siedza w 40000 + id wezla - mastery 7000-7115 to te same numery 47000-47115. Wybor drzewka
--     czarow dawal wiec darmowe mastery 7000, punkty w czarach 101-112 - mastery 7101-7112, a reset
--     jednego systemu kasowal dane drugiego;
--   * towarzysz Rangera trzymal dane w 72400/72401, czyli w zakresie petow (72000 + id peta).
-- Nowe zakresy: drzewka czarow 74000+, towarzysz 77000/77001 (lib/core/storages.lua).
--
-- Migracja wykonuje sie raz na postac, przy pierwszym uzyciu ktoregokolwiek z tych systemow po
-- zalogowaniu (STORAGE_MIGRATION.ensure wolaja spelltree.lua, creed.lua i spells_ranger.lua) -
-- kolejnosc zdarzen logowania nie ma wiec znaczenia. Postac zalozona po poprawce nie ma starych
-- wpisow i migracja niczego u niej nie zmienia.
--
-- Wpisy dwuznaczne. Stary numer czaru, ktory jest jednoczesnie numerem wezla Fate (dzis: 47000
-- i 47101-47112), moze byc punktami czaru, kupionym mastery albo jednym i drugim. Rozstrzyga rachunek
-- punktow Fate: z salda puli zeszlo (punkty za poziom - saldo); od tego odejmujemy ceny wezlow
-- pewnych (tych, ktorych numer nie jest dwuznaczny). Jesli reszta pokrywa ceny wszystkich
-- dwuznacznych wezlow - byly kupione i zostaja. Jesli nie - sa skutkiem kolizji: znikaja z Fate,
-- a punkty, ktore mimo to za nie zeszly, wracaja na saldo. Wartosc trafia do drzewka czarow zawsze,
-- gdy jest dla niego poprawna - gracz widzi po migracji te same czary, co przed nia.

STORAGE_MIGRATION = {
	marker = PlayerStorageKeys.storageMigration2026, -- 1 = wykonana
	maxTreeIndex = 3,                                -- najwiecej drzewek czarow w jednej wokacji
}

-- [id sesji gracza] = true: w tej sesji juz sprawdzone (znacznik w storage czytamy raz)
local sessions = {}

-- Plan migracji: lista zapisow {numer, wartosc} i opis do logu. Niczego nie zmienia - z tej samej
-- funkcji korzysta przebieg "na sucho" na danych z bazy.
function STORAGE_MIGRATION.plan(player)
	local plan = {sets = {}, moved = 0, fateCleared = {}, fateKept = {}, refunded = {}, notes = {}}
	local function set(key, value)
		plan.sets[#plan.sets + 1] = {key, value}
	end

	-- A. drzewka czarow -----------------------------------------------------------------------
	if SPELL_TREE and SPELL_TREE.trees and SPELL_TREE.legacyStorageNodeBase then
		local entries, seen = {}, {}
		local function consider(oldKey, newKey, maximum, label)
			if seen[newKey] then
				return
			end
			seen[newKey] = true
			local value = player:getStorageValue(oldKey)
			if value > 0 then
				entries[#entries + 1] = {oldKey = oldKey, newKey = newKey, value = value,
					valid = value <= maximum, label = label}
			end
		end
		consider(SPELL_TREE.legacyStorageTree, SPELL_TREE.storageTree, STORAGE_MIGRATION.maxTreeIndex, "chosen tree")
		-- czary wszystkich wokacji: postac po zmianie wokacji moze miec punkty z poprzedniej
		for _, trees in pairs(SPELL_TREE.trees) do
			for _, tree in ipairs(trees) do
				for _, node in ipairs(tree.nodes) do
					consider(SPELL_TREE.legacyStorageNodeBase + node.id, SPELL_TREE.storageNodeBase + node.id,
						SPELL_TREE.maxPoints, node.name)
				end
			end
		end

		-- ktore stare numery sa tez numerami wezlow Fate tej postaci
		local fateTree = CREED and CREED.getTree and CREED.getTree(player) or nil
		local groups = {}
		if fateTree then
			for _, entry in ipairs(entries) do
				local node = CREED.findNode(fateTree, entry.oldKey - CREED.nodeStorageBase)
				-- wartosc niepoprawna dla drzewka czarow moze byc tylko numerem efektu mastery
				if node and not node.granted and entry.valid then
					entry.fateNode = node
					local pool = CREED.poolOf(node)
					local group = groups[pool]
					if not group then
						group = {cost = 0, entries = {}, ids = {}}
						groups[pool] = group
					end
					group.cost = group.cost + (node.cost or 1)
					group.entries[#group.entries + 1] = entry
					group.ids[node.id] = true
				end
			end
		end

		for pool, group in pairs(groups) do
			local cfg = CREED.pools[pool]
			local paidFor = player:getStorageValue(cfg.paidFor)
			local granted = paidFor >= 0 and CREED.totalForLevel(pool, paidFor) or 0
			local balance = player:getCreedPoints(pool)
			local certain = 0
			for _, node in ipairs(fateTree) do
				if not node.granted and not group.ids[node.id] and CREED.poolOf(node) == pool
						and player:hasCreedNode(node) then
					certain = certain + (node.cost or 1)
				end
			end
			local paid = math.max(0, math.min(group.cost, granted - balance - certain))
			if paid >= group.cost then
				for _, entry in ipairs(group.entries) do
					plan.fateKept[#plan.fateKept + 1] = entry.fateNode.id
				end
			else
				for _, entry in ipairs(group.entries) do
					entry.clearFate = true
					plan.fateCleared[#plan.fateCleared + 1] = entry.fateNode.id
				end
				if paid > 0 then
					set(cfg.points, balance + paid)
					plan.refunded[pool] = paid
				end
				-- licznik "wydano" (zwrot przy resecie) nie moze dalej trzymac ceny zdjetych wezlow
				local spent = player:getStorageValue(cfg.spent)
				if spent > certain then
					local adjusted = math.max(certain, spent - group.cost)
					if adjusted ~= spent then
						set(cfg.spent, adjusted)
						plan.notes[#plan.notes + 1] = string.format("%s spent counter %d -> %d", pool, spent, adjusted)
					end
				end
			end
		end

		for _, entry in ipairs(entries) do
			if entry.valid then
				set(entry.newKey, entry.value)
				plan.moved = plan.moved + 1
			end
			if entry.fateNode then
				if entry.clearFate then
					set(entry.oldKey, -1)
				end -- kupione mastery zostaje pod starym numerem: to jest jego numer
			elseif entry.valid then
				set(entry.oldKey, -1)
			end -- wartosc niepoprawna i poza Fate: nie nasza, zostaje
		end
	end

	-- B. towarzysz Rangera ----------------------------------------------------------------------
	if RANGER and RANGER.legacyStorage then
		for name, oldKey in pairs(RANGER.legacyStorage) do
			local value = player:getStorageValue(oldKey)
			if value >= 0 then
				set(RANGER.storage[name], value)
				set(oldKey, -1)
				plan.moved = plan.moved + 1
			end
		end
	end
	return plan
end

function STORAGE_MIGRATION.describe(plan)
	local parts = {string.format("%d entries moved", plan.moved)}
	if #plan.fateCleared > 0 then
		table.sort(plan.fateCleared)
		parts[#parts + 1] = "Fate nodes removed (not paid for): " .. table.concat(plan.fateCleared, ", ")
	end
	if #plan.fateKept > 0 then
		table.sort(plan.fateKept)
		parts[#parts + 1] = "Fate nodes kept (paid for): " .. table.concat(plan.fateKept, ", ")
	end
	for pool, amount in pairs(plan.refunded) do
		parts[#parts + 1] = string.format("%d %s points returned", amount, pool)
	end
	for _, note in ipairs(plan.notes) do
		parts[#parts + 1] = note
	end
	return table.concat(parts, "; ")
end

-- Wykonuje migracje, jesli postac jej jeszcze nie przeszla. Zwraca plan albo nil.
function STORAGE_MIGRATION.ensure(player)
	local id = player:getId()
	if sessions[id] then
		return nil
	end
	sessions[id] = true
	if player:getStorageValue(STORAGE_MIGRATION.marker) == 1 then
		return nil
	end
	-- Najpierw caly plan (same odczyty), dopiero potem zapisy: blad w liczeniu nie zostawia
	-- postaci w polowie. Nieudana proba wraca przy nastepnym logowaniu.
	local ok, plan = pcall(STORAGE_MIGRATION.plan, player)
	if not ok then
		print(string.format("[STORAGE_MIGRATION] %s: %s", player:getName(), tostring(plan)))
		return nil
	end
	for _, entry in ipairs(plan.sets) do
		player:setStorageValue(entry[1], entry[2])
	end
	player:setStorageValue(STORAGE_MIGRATION.marker, 1)
	if #plan.sets > 0 then
		print(string.format("[STORAGE_MIGRATION] %s: %s", player:getName(), STORAGE_MIGRATION.describe(plan)))
	end
	return plan
end

function STORAGE_MIGRATION.forget(playerId)
	sessions[playerId] = nil
end
