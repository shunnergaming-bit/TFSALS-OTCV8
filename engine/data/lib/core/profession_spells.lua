-- Wspolna baza czarow profesji (notes/28-czary-profesji.md, "Kontrakt wdrazania czarow").
--
-- Kazda profesja ma wlasny modul lib/core/spells_<profesja>.lua (wczytuje go ten plik, jesli
-- istnieje) i rejestruje sie tu przez PROFESSION_SPELLS.register. Wspolne sa:
--   * nauka z drzewka: czar drzewka (spellid 10000 + id w drzewku) da sie rzucic dopiero, gdy ma
--     >= 1 punkt w oknie Spells (Player:onSpellCheck -> PROFESSION_SPELLS.checkCast);
--   * pasywy: module.refresh(player) po logowaniu i po kazdej zmianie punktow w drzewku;
--   * haki obrazen: module.onDealDamage (gracz albo jego totem/przywolanie trafia cel) i
--     module.onTakeDamage (gracz dostaje obrazenia) - jeden hak "ProfessionSpellsDamage"
--     na graczach i na kazdym potworze (Monster:onSpawn);
--   * module.onKill, module.onDeath, module.forget(playerId) (wylogowanie, smierc, logowanie).
--
-- Kontrakt modulu (wszystkie pola poza key i vocations sa opcjonalne):
--   PROFESSION_SPELLS.register({
--     key = "marauder", vocations = {[1] = true, [10] = true, ...},
--     refresh = function(player) end,                       -- pasywy (warunki ticks -1)
--     onDealDamage = function(player, target, primary, primaryType, secondary, secondaryType, origin, source)
--       return primary, primaryType, secondary, secondaryType end, -- wartosci DODATNIE (obrazenia)
--     onTakeDamage = function(player, attacker, primary, primaryType, secondary, secondaryType, origin)
--       return primary, primaryType, secondary, secondaryType end,
--     onKill = function(player, target) end,
--     onDeath = function(player) end,
--     forget = function(playerId) end,
--   })
--
-- Na hosta: lua5.4 tests/profession_spells.lua. Silnik: LuaJIT (Lua 5.1).

local previous = rawget(_G, "PROFESSION_SPELLS")

PROFESSION_SPELLS = {
	-- spellid w spells.xml = idOffset + id czaru w drzewku (notes/28-czary-profesji.md)
	idOffset = 10000,
	idLast = 12999,

	-- Czary drzewek, ktore dzialaly, zanim powstal schemat 10000 + id: sztandary (banners.lua).
	-- id w drzewku -> spellid w spells.xml.
	legacySpellIds = {[602] = 210, [605] = 211, [608] = 213, [908] = 212},

	-- Moduly profesji wczytywane przez ten plik (lib/core/spells_<nazwa>.lua), w tej kolejnosci.
	files = {"priest", "marauder", "warrior", "duelist", "ranger", "shadow", "witch", "sorcerer", "templar"},

	-- Wspolne numery podtypow warunkow (CONDITION_PARAM_SUBID): 10000 + id czaru to glowny warunek
	-- czaru (pasyw albo buff), 20000 + id drugi, 30000 + id trzeci. Rezerwacje many: 40000 + id.
	subIdBase = {main = 10000, second = 20000, third = 30000, reserve = 40000},

	notLearnedMessage = "Add a point to %s in the Spells window to use it.",

	modules = type(previous) == "table" and previous.modules or {},
	byVocation = type(previous) == "table" and previous.byVocation or {},
	-- Oslabienia na stworach (weaken/expose nizej): [id stwora] = {weaken = {klucz = wpis}, expose = {...}}
	debuffs = type(previous) == "table" and previous.debuffs or {},
}

-- ------------------------------------------------------------------
-- Rejestr modulow
-- ------------------------------------------------------------------

function PROFESSION_SPELLS.register(module)
	assert(type(module) == "table" and module.key and module.vocations, "PROFESSION_SPELLS.register: key i vocations")
	PROFESSION_SPELLS.modules[module.key] = module
	for vocationId in pairs(module.vocations) do
		PROFESSION_SPELLS.byVocation[vocationId] = module
	end
	return module
end

function PROFESSION_SPELLS.moduleFor(player)
	if not player then
		return nil
	end
	local vocation = player:getVocation()
	return vocation and PROFESSION_SPELLS.byVocation[vocation:getId()] or nil
end

-- Gracz, ktoremu przypisac trafienie: sam gracz albo pan przywolania/totemu.
function PROFESSION_SPELLS.ownerOf(creature)
	if not creature then
		return nil
	end
	local player = creature.getPlayer and creature:getPlayer()
	if player then
		return player
	end
	local master = creature.getMaster and creature:getMaster()
	return master and master.getPlayer and master:getPlayer() or nil
end

-- ------------------------------------------------------------------
-- Punkty w drzewku i nauka
-- ------------------------------------------------------------------

-- Surowe punkty czaru (0..10) - pasywy licza sie dopiero od 1 punktu.
function PROFESSION_SPELLS.points(player, treeId)
	if not SPELL_TREE or not SPELL_TREE.treesFor then
		return 0
	end
	local node = SPELL_TREE.findNode(SPELL_TREE.treesFor(player), treeId)
	return node and SPELL_TREE.points(player, node) or 0
end

function PROFESSION_SPELLS.knows(player, treeId)
	return PROFESSION_SPELLS.points(player, treeId) >= 1
end

-- id czaru w drzewku dla spellid silnika (nil = czar spoza drzewek, np. stary czar Tibii).
function PROFESSION_SPELLS.treeIdOf(spellId)
	if not spellId then
		return nil
	end
	if spellId >= PROFESSION_SPELLS.idOffset and spellId <= PROFESSION_SPELLS.idLast then
		return spellId - PROFESSION_SPELLS.idOffset
	end
	for treeId, legacy in pairs(PROFESSION_SPELLS.legacySpellIds) do
		if legacy == spellId then
			return treeId
		end
	end
	return nil
end

function PROFESSION_SPELLS.spellIdOf(treeId)
	return PROFESSION_SPELLS.legacySpellIds[treeId] or (PROFESSION_SPELLS.idOffset + treeId)
end

-- Player:onSpellCheck: czar drzewka bez punktu w oknie Spells sie nie rzuca.
function PROFESSION_SPELLS.checkCast(player, spell)
	local treeId = PROFESSION_SPELLS.treeIdOf(spell and spell:id())
	if not treeId then
		return true
	end
	if PROFESSION_SPELLS.knows(player, treeId) then
		return true
	end
	player:sendTextMessage(MESSAGE_STATUS_SMALL, string.format(PROFESSION_SPELLS.notLearnedMessage, spell:name()))
	return false
end

-- Dane czaru dla okna Spells i paska akcji (Assign Spell): tylko czary, ktore naprawde sa
-- w spells.xml pod swoim spellid (sama nazwa nie wystarczy - stary czar Tibii moze miec te sama).
function PROFESSION_SPELLS.castInfo(treeId, name)
	if type(Spell) ~= "function" and type(Spell) ~= "table" then
		return nil
	end
	local ok, spell = pcall(Spell, name)
	if not ok or not spell or spell:id() ~= PROFESSION_SPELLS.spellIdOf(treeId) then
		return nil
	end
	if spell.isEnabled and not spell:isEnabled() then
		return nil
	end
	local info = {sid = spell:id(), words = spell:words(), mana = spell:mana(), cd = spell:cooldown()}
	if spell.group then
		info.group = spell:group()
	end
	return info
end

-- ------------------------------------------------------------------
-- Pasywy i porzadki
-- ------------------------------------------------------------------

-- Po logowaniu i po kazdej zmianie punktow: aury czarow bez punktow gasna, modul profesji
-- naklada pasywy od nowa.
function PROFESSION_SPELLS.refresh(player)
	if AURAS and AURAS.isActive and SPELL_TREE and SPELL_TREE.treesFor then
		for _, tree in ipairs(SPELL_TREE.treesFor(player) or {}) do
			for _, node in ipairs(tree.nodes or {}) do
				if SPELL_TREE.points(player, node) < 1 and AURAS.isActive(player, node.name) then
					AURAS.disable(player, node.name, "Your " .. node.name .. " fades.")
				end
			end
		end
	end
	local module = PROFESSION_SPELLS.moduleFor(player)
	if module and module.refresh then
		local ok, err = pcall(module.refresh, player)
		if not ok then
			print("[PROFESSION_SPELLS] refresh " .. module.key .. ": " .. tostring(err))
		end
	end
end

function PROFESSION_SPELLS.forget(playerId)
	for _, module in pairs(PROFESSION_SPELLS.modules) do
		if module.forget then
			module.forget(playerId)
		end
	end
	if TOTEMS and TOTEMS.clear then
		TOTEMS.clear(playerId)
	end
end

-- Warunek atrybutow na stale (pasyw, aura) - ticks -1 nie zapisuje sie w bazie, wiec refresh
-- po logowaniu naklada go od nowa. params: {[CONDITION_PARAM_...] = wartosc}.
function PROFESSION_SPELLS.setPassive(player, subId, params)
	player:removeCondition(CONDITION_ATTRIBUTES, CONDITIONID_DEFAULT, subId)
	if not params or next(params) == nil then
		return nil
	end
	local condition = Condition(CONDITION_ATTRIBUTES, CONDITIONID_DEFAULT)
	condition:setParameter(CONDITION_PARAM_SUBID, subId)
	condition:setParameter(CONDITION_PARAM_TICKS, -1)
	for key, value in pairs(params) do
		condition:setParameter(key, value)
	end
	player:addCondition(condition)
	return condition
end

function PROFESSION_SPELLS.clearPassive(player, subId)
	player:removeCondition(CONDITION_ATTRIBUTES, CONDITIONID_DEFAULT, subId)
end

-- Rezerwacja many przez aure: maksymalna mana mniejsza o percent %, dopoki aura dziala.
function PROFESSION_SPELLS.reserveMana(player, treeId, percent)
	return PROFESSION_SPELLS.setPassive(player, PROFESSION_SPELLS.subIdBase.reserve + treeId,
		{[CONDITION_PARAM_STAT_MAXMANAPOINTSPERCENT] = math.max(1, 100 - percent)})
end

function PROFESSION_SPELLS.releaseMana(player, treeId)
	PROFESSION_SPELLS.clearPassive(player, PROFESSION_SPELLS.subIdBase.reserve + treeId)
end

-- ------------------------------------------------------------------
-- Pomocniki do celow
-- ------------------------------------------------------------------

-- Wrog dla czarow profesji: potwor, ktory nie jest przywolaniem gracza. Gracze tylko wtedy,
-- gdy allowPlayers (PvP zostaje na razie poza czarami obszarowymi).
function PROFESSION_SPELLS.isEnemy(caster, creature, allowPlayers)
	if not creature or creature == caster then
		return false
	end
	if creature.getId and caster and caster.getId and creature:getId() == caster:getId() then
		return false
	end
	if creature.isPlayer and creature:isPlayer() then
		return allowPlayers == true
	end
	if not (creature.isMonster and creature:isMonster()) then
		return false
	end
	local master = creature:getMaster()
	if master and master:isPlayer() then
		return false
	end
	return true
end

-- Wrogowie w prostokacie wokol pozycji (rx, ry - promien w kratkach).
-- Uwaga: Game.getSpectators z zasiegiem 0 zwraca CALY widok, nie jedna kratke - promien 0 obslugujemy
-- przez kratke.
function PROFESSION_SPELLS.enemiesAround(caster, position, rx, ry, allowPlayers)
	local result = {}
	ry = ry or rx
	local found
	if (rx or 0) <= 0 and (ry or 0) <= 0 then
		local tile = Tile(position)
		found = tile and tile:getCreatures() or {}
	else
		found = Game.getSpectators(position, false, false, math.max(rx, 0), math.max(rx, 0), math.max(ry, 0), math.max(ry, 0)) or {}
	end
	for _, creature in ipairs(found) do
		if PROFESSION_SPELLS.isEnemy(caster, creature, allowPlayers) then
			result[#result + 1] = creature
		end
	end
	return result
end

-- ------------------------------------------------------------------
-- Oslabienia stworow (dzialaja na obrazenia od WSZYSTKICH, nie tylko od rzucajacego)
-- ------------------------------------------------------------------

local function now()
	return os.mtime()
end

local debuffSweep = 0

local function putDebuff(creature, field, key, entry)
	local id = creature:getId()
	local debuffs = PROFESSION_SPELLS.debuffs[id] or {}
	debuffs[field] = debuffs[field] or {}
	debuffs[field][key] = entry
	PROFESSION_SPELLS.debuffs[id] = debuffs
	-- co jakis czas wyrzucamy wygasle wpisy (zabite potwory nie wolaja nic przy znikaniu)
	debuffSweep = debuffSweep + 1
	if debuffSweep >= 200 then
		debuffSweep = 0
		local t = now()
		for cid, entries in pairs(PROFESSION_SPELLS.debuffs) do
			local alive = false
			for _, list in pairs(entries) do
				for k, e in pairs(list) do
					if e.expires < t then list[k] = nil else alive = true end
				end
			end
			if not alive then PROFESSION_SPELLS.debuffs[cid] = nil end
		end
	end
end

-- Stwor zadaje o percent % mniej obrazen przez durationMs. Ten sam klucz odswieza wpis,
-- rozne klucze mnoza sie ze soba (np. ogluszenie Juggernauta i klatwa Occultisty).
function PROFESSION_SPELLS.weaken(creature, key, percent, durationMs)
	putDebuff(creature, "weaken", key, {percent = percent, expires = now() + durationMs})
end

-- Stwor dostaje o percent % wiecej obrazen (combatType = tylko ten typ, nil = kazdy).
function PROFESSION_SPELLS.expose(creature, key, percent, durationMs, combatType)
	putDebuff(creature, "expose", key, {percent = percent, expires = now() + durationMs, combatType = combatType})
end

function PROFESSION_SPELLS.debuffOf(creature, field, key)
	local debuffs = creature and PROFESSION_SPELLS.debuffs[creature:getId()]
	local entry = debuffs and debuffs[field] and debuffs[field][key]
	if entry and entry.expires >= now() then
		return entry
	end
	return nil
end

local function factorOf(creature, field, combatType)
	local debuffs = creature and PROFESSION_SPELLS.debuffs[creature:getId()]
	local list = debuffs and debuffs[field]
	if not list then
		return 1
	end
	local factor, t = 1, now()
	for key, entry in pairs(list) do
		if entry.expires < t then
			list[key] = nil
		elseif not entry.combatType or entry.combatType == combatType then
			factor = factor * (field == "weaken" and (1 - entry.percent / 100) or (1 + entry.percent / 100))
		end
	end
	return factor
end

PROFESSION_SPELLS.debuffFactor = factorOf

-- ------------------------------------------------------------------
-- Haki (data/scripts/creaturescripts/profession_spells.lua)
-- ------------------------------------------------------------------

local function call(module, name, ...)
	local fn = module and module[name]
	if not fn then
		return false
	end
	local ok, a, b, c, d = pcall(fn, ...)
	if not ok then
		print("[PROFESSION_SPELLS] " .. module.key .. "." .. name .. ": " .. tostring(a))
		return false
	end
	return true, a, b, c, d
end

-- Gracz stojacy w strefie ochronnej nie zadaje obrazen niczym, co walczy za niego: totemami,
-- urzadzeniami, przywolaniami ani efektami wycelowanymi przed wejsciem do strefy (audyt 26.11.2026,
-- znaleziska 07-03, 09-05, 10-04). Bez tego dalo sie stanac na skraju swiatyni, postawic totem albo
-- przywolanie na zewnatrz i zbierac doswiadczenie, samemu bedac nietykalnym. Aury maja te sama
-- zasade (gasna w strefie). Leczenie przechodzi - wraca wyzej, zanim tu dojdzie. Postac z dostepem
-- GM jest pomijana, tak jak przy silnikowej fladze IgnoreProtectionZone.
function PROFESSION_SPELLS.shelteredOwner(owner)
	local tile = owner.getTile and owner:getTile()
	if not tile or not tile:hasFlag(TILESTATE_PROTECTIONZONE) then
		return false
	end
	local group = owner.getGroup and owner:getGroup()
	return not (group and group:getAccess())
end

function PROFESSION_SPELLS.onHealthChange(creature, attacker, primary, primaryType, secondary, secondaryType, origin)
	-- Leczenie i zera przechodza bez zmian.
	if primaryType == COMBAT_HEALING or (primary <= 0 and secondary <= 0) then
		return primary, primaryType, secondary, secondaryType
	end
	-- oslabienia: atakujacy zadaje mniej, ofiara dostaje wiecej (od kazdego)
	if attacker then
		local weak = factorOf(attacker, "weaken")
		primary, secondary = primary * weak, secondary * weak
	end
	primary = primary * factorOf(creature, "expose", primaryType)
	secondary = secondary * factorOf(creature, "expose", secondaryType)

	local owner = attacker and PROFESSION_SPELLS.ownerOf(attacker)
	if owner and owner:getId() ~= creature:getId() then
		if PROFESSION_SPELLS.shelteredOwner(owner) then
			return 0, primaryType, 0, secondaryType
		end
		local module = PROFESSION_SPELLS.moduleFor(owner)
		local source = attacker
		if TOTEMS and TOTEMS.striking then
			source = TOTEMS.striking
		end
		local ok, p, pt, s, st = call(module, "onDealDamage", owner, creature, primary, primaryType, secondary, secondaryType, origin, source)
		if ok and p then
			primary, primaryType, secondary, secondaryType = p, pt or primaryType, s or secondary, st or secondaryType
		end
	end
	local victim = creature:getPlayer()
	if victim then
		local module = PROFESSION_SPELLS.moduleFor(victim)
		local ok, p, pt, s, st = call(module, "onTakeDamage", victim, attacker, primary, primaryType, secondary, secondaryType, origin)
		if ok and p then
			primary, primaryType, secondary, secondaryType = p, pt or primaryType, s or secondary, st or secondaryType
		end
	end
	return math.max(0, math.floor(primary)), primaryType, math.max(0, math.floor(secondary)), secondaryType
end

function PROFESSION_SPELLS.onKill(player, target)
	local owner = PROFESSION_SPELLS.ownerOf(player)
	if owner then
		call(PROFESSION_SPELLS.moduleFor(owner), "onKill", owner, target)
	end
end

function PROFESSION_SPELLS.onDeath(player)
	call(PROFESSION_SPELLS.moduleFor(player), "onDeath", player)
	PROFESSION_SPELLS.forget(player:getId())
end

function PROFESSION_SPELLS.onLogin(player)
	PROFESSION_SPELLS.forget(player:getId())
	PROFESSION_SPELLS.refresh(player)
end

function PROFESSION_SPELLS.onMonsterSpawn(monster)
	monster:registerEvent("ProfessionSpellsDamage")
end

-- ------------------------------------------------------------------
-- Wczytanie modulow profesji (core.lua dofile'uje tylko ten plik)
-- ------------------------------------------------------------------

function PROFESSION_SPELLS.loadModules(prefix)
	prefix = prefix or "data/lib/core/"
	for _, name in ipairs(PROFESSION_SPELLS.files) do
		local path = prefix .. "spells_" .. name .. ".lua"
		local file = io.open(path, "r")
		if file then
			file:close()
			dofile(path)
		end
	end
end
