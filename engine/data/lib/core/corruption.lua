-- Korupcja przedmiotow (tfs1098) - wzor: Vaal Orb z Path of Exile.
--
-- Corrupted flame (60233) uzyty na zdjetym przedmiocie wyposazenia zuzywa sie, a przedmiot
-- na zawsze dostaje znacznik "corrupted" i jeden losowy wynik (CORRUPTION.outcomes):
-- bez zmian, implicit korupcji, wzmocnienie afiksow, sockety do maksimum albo oslabienie.
-- Opis i decyzje: notes/20-korupcja.md.
--
-- Co gdzie siedzi na przedmiocie:
--   custom "corrupted"  - 1 = przedmiot skorumpowany; zadna dalsza zmiana (flame, dluto,
--                         rzadkosc, przyszle orby) go nie ruszy. Gemy wolno wymieniac.
--   custom "corruption" - implicit korupcji "klucz:wartosc" (moze go nie byc).
--   atrybut "mods"      - implicit dochodzi do sumy w RARITY.rebuildMods (obok afiksow
--                         i gemow), wiec silnik nalicza go sam - bez zmian w C++.
-- Wzmocnienie i oslabienie zmieniaja wartosci w custom "affixes" (zrodlo prawdy dla
-- afiksow), potem "mods" liczy sie od nowa.
--
-- Jak przy afiksach i gemach: zalozonego przedmiotu nie wolno zmieniac (bonusy naliczone
-- przy zakladaniu, odejmowane przy zdejmowaniu) - flame odmawia na zalozonym.

CORRUPTION = {
	flameId = 60233,
	attribute = "corrupted",
	implicitAttribute = "corruption",

	-- kolor linii implicit i napisu "Corrupted" w podpowiedzi oraz czerwonej ramki flame
	-- (clientframe 201; grafiki: client/make-map-frames.py i flash-assets/build-rarity-frames.py)
	color = "#e0404a",

	-- Wyniki i ich wagi (suma 100 = procenty).
	outcomes = {
		{key = "untouched", weight = 25},
		{key = "implicit", weight = 30},
		{key = "empower", weight = 15},
		{key = "sockets", weight = 10},
		{key = "ruin", weight = 20},
	},
	empowerFactor = 1.25, -- wzmocnienie: kazdy afiks x1,25 (w gore, min +1)
	ruinFactor = 0.7,     -- oslabienie: kazdy afiks x0,7 (w dol, min 1)

	-- Drop z potworow (exp > 0, bez summonow), w 1/10000 - jak dluto i remover.
	dropChance = 30,

	-- Pula implicitow korupcji. KLUCZA nie zmieniac po wypuszczeniu (zapisany na itemach).
	-- groups: weapon / armor / jewel (jak gemy: tarcza liczy sie do jewel) albo konkretny
	-- tag z RARITY.tagsOf (feet, shield...). mods = klucze "mods" (jeden albo kilka -
	-- "all elemental resistances" to cztery odpornosci naraz). tiers wg ilvl przedmiotu.
	implicits = {
		{key = "c_phys", groups = {"weapon", "jewel"}, mods = {"physinc"},
			label = "%s%% increased Physical Damage",
			tiers = {{ilvl = 1, min = 10, max = 20}, {ilvl = 30, min = 20, max = 35}, {ilvl = 60, min = 35, max = 50}}},
		{key = "c_aspd", groups = {"weapon"}, mods = {"skill0"},
			label = "+%s Attack Speed",
			tiers = {{ilvl = 1, min = 2, max = 3}, {ilvl = 30, min = 3, max = 5}, {ilvl = 60, min = 5, max = 8}}},
		{key = "c_acc", groups = {"weapon"}, mods = {"acc"},
			label = "+%s Accuracy",
			tiers = {{ilvl = 1, min = 40, max = 80}, {ilvl = 30, min = 80, max = 150}, {ilvl = 60, min = 150, max = 250}}},
		{key = "c_strdex", groups = {"weapon"}, mods = {"skill1", "skill4"},
			label = "+%s to Strength and Dexterity",
			tiers = {{ilvl = 1, min = 2, max = 4}, {ilvl = 30, min = 4, max = 7}, {ilvl = 60, min = 7, max = 10}}},
		{key = "c_int", groups = {"weapon", "jewel"}, mods = {"stat3"},
			label = "+%s Intelligence",
			tiers = {{ilvl = 1, min = 1, max = 2}, {ilvl = 30, min = 2, max = 3}, {ilvl = 60, min = 3, max = 5}}},
		{key = "c_life", groups = {"armor", "jewel"}, mods = {"stat0"},
			label = "+%s Maximum Health",
			tiers = {{ilvl = 1, min = 30, max = 60}, {ilvl = 30, min = 60, max = 120}, {ilvl = 60, min = 120, max = 200}}},
		{key = "c_mana", groups = {"armor", "jewel"}, mods = {"stat1"},
			label = "+%s Maximum Mana",
			tiers = {{ilvl = 1, min = 30, max = 60}, {ilvl = 30, min = 60, max = 120}, {ilvl = 60, min = 120, max = 200}}},
		{key = "c_es", groups = {"armor"}, mods = {"es"},
			label = "+%s Energy Shield",
			tiers = {{ilvl = 1, min = 15, max = 30}, {ilvl = 30, min = 30, max = 60}, {ilvl = 60, min = 60, max = 100}}},
		{key = "c_armor", groups = {"armor"}, mods = {"armor"},
			label = "+%s Armor",
			tiers = {{ilvl = 1, min = 60, max = 120}, {ilvl = 30, min = 120, max = 240}, {ilvl = 60, min = 240, max = 400}}},
		{key = "c_eva", groups = {"armor"}, mods = {"eva"},
			label = "+%s Evasion",
			tiers = {{ilvl = 1, min = 50, max = 100}, {ilvl = 30, min = 100, max = 200}, {ilvl = 60, min = 200, max = 320}}},
		{key = "c_allres", groups = {"armor", "jewel"}, mods = {"res1", "res2", "res3", "res9"},
			label = "+%s%% to all Elemental Resistances",
			tiers = {{ilvl = 1, min = 3, max = 5}, {ilvl = 30, min = 5, max = 8}, {ilvl = 60, min = 8, max = 12}}},
		{key = "c_move", groups = {"feet"}, mods = {"speed"}, weight = 150,
			label = "+%s%% Movement Speed",
			tiers = {{ilvl = 1, min = 5, max = 8}, {ilvl = 30, min = 8, max = 12}, {ilvl = 60, min = 12, max = 16}}},
		{key = "c_block", groups = {"shield"}, mods = {"block"}, weight = 150,
			label = "+%s%% Block Chance",
			tiers = {{ilvl = 1, min = 2, max = 3}, {ilvl = 30, min = 3, max = 5}, {ilvl = 60, min = 5, max = 7}}},
	},
}

local IMPLICIT_BY_KEY = {}
for _, implicit in ipairs(CORRUPTION.implicits) do
	IMPLICIT_BY_KEY[implicit.key] = implicit
end

-- === odczyt ===

function CORRUPTION.isCorrupted(item)
	return item ~= nil and tonumber(item:getCustomAttribute(CORRUPTION.attribute)) == 1
end

-- Implicit tej sztuki: {implicit = <definicja>, value = n} albo nil.
function CORRUPTION.implicitOf(item)
	local packed = item and item:getCustomAttribute(CORRUPTION.implicitAttribute)
	if type(packed) ~= "string" then
		return nil
	end
	local key, value = packed:match("^([%w_]+):(-?%d+)$")
	local implicit = key and IMPLICIT_BY_KEY[key]
	if not implicit then
		return nil
	end
	return {implicit = implicit, value = tonumber(value)}
end

-- Czesci atrybutu "mods" z implicitu ("stat0:90"...). Wola to RARITY.rebuildMods.
function CORRUPTION.modParts(item)
	local parts = {}
	local entry = CORRUPTION.implicitOf(item)
	if entry then
		for _, mod in ipairs(entry.implicit.mods) do
			parts[#parts + 1] = mod .. ":" .. entry.value
		end
	end
	return parts
end

-- Linie do podpowiedzi: implicit (albo nil, gdy brak).
function CORRUPTION.lines(item)
	local entry = CORRUPTION.implicitOf(item)
	if not entry then
		return nil
	end
	return {string.format(entry.implicit.label, entry.value)}
end

-- Kolor nazwy flame w podpowiedzi i na etykiecie lootu (styl "gem", jak narzedzia socketow).
function CORRUPTION.colorOf(item)
	return item and item:getId() == CORRUPTION.flameId and CORRUPTION.color or nil
end

-- Czy wolno skorumpowac te sztuke (bez warunku "zdjety" - ten sprawdza akcja).
-- Odpadaja rzeczy bez rzadkosci (stacki, zuzywalne) i stale unikaty: C++ pomija "mods"
-- przedmiotow z rarity >= 4 w items.xml (Item::getMods), wiec wynik by nie dzialal.
function CORRUPTION.canCorrupt(item)
	if not item or not RARITY.canRoll(item) or CORRUPTION.isCorrupted(item) then
		return false
	end
	return not RARITY.uniques[item:getId()] and item:getRarity() < RARITY.UNIQUE
end

-- === losowanie ===

local function weightedPick(entries)
	local total = 0
	for _, entry in ipairs(entries) do
		total = total + (entry.weight or 100)
	end
	if total <= 0 then
		return nil
	end
	local roll = math.random(total)
	for _, entry in ipairs(entries) do
		roll = roll - (entry.weight or 100)
		if roll <= 0 then
			return entry
		end
	end
	return entries[#entries]
end

local function tierFor(implicit, ilvl)
	local range = implicit.tiers[1]
	for _, tier in ipairs(implicit.tiers) do
		if tier.ilvl <= ilvl then
			range = tier
		end
	end
	return range
end

-- Implicity pasujace do przedmiotu (kategoria gemow albo konkretny tag).
function CORRUPTION.candidates(item)
	local itemType = ItemType(item:getId())
	local tags = RARITY.tagsOf(itemType) or {}
	local category = SOCKETS.categoryOf(itemType)
	local list = {}
	for _, implicit in ipairs(CORRUPTION.implicits) do
		for _, group in ipairs(implicit.groups) do
			if group == category or tags[group] then
				list[#list + 1] = implicit
				break
			end
		end
	end
	return list
end

-- Przelicza wartosci zapisanych afiksow (wzmocnienie / oslabienie). Zwraca false, gdy
-- przedmiot nie ma afiksow.
local function scaleAffixes(item, factor)
	local entries = RARITY.affixesOf(item)
	if #entries == 0 then
		return false
	end
	local parts = {}
	for _, entry in ipairs(entries) do
		local value = entry.value
		local scaled
		if factor >= 1 then
			scaled = math.max(value + 1, math.ceil(value * factor))
		else
			scaled = math.max(1, math.floor(value * factor))
		end
		parts[#parts + 1] = entry.affix.key .. ":" .. scaled
	end
	item:setCustomAttribute("affixes", table.concat(parts, "|"))
	return true
end

local function addImplicit(item)
	local implicit = weightedPick(CORRUPTION.candidates(item))
	if not implicit then
		return false
	end
	local range = tierFor(implicit, RARITY.itemLevel(item))
	item:setCustomAttribute(CORRUPTION.implicitAttribute, implicit.key .. ":" .. math.random(range.min, range.max))
	return true
end

-- Wykonuje korupcje (bez sprawdzania gracza - to robi CORRUPTION.use). forced = klucz
-- wyniku (komenda GM). Zwraca klucz faktycznego wyniku - po ewentualnym zastepstwie,
-- gdy wylosowany nie ma zastosowania.
function CORRUPTION.corrupt(item, forced)
	local outcome = forced or weightedPick(CORRUPTION.outcomes).key

	if outcome == "empower" and not scaleAffixes(item, CORRUPTION.empowerFactor) then
		outcome = "implicit"
	elseif outcome == "ruin" and not scaleAffixes(item, CORRUPTION.ruinFactor) then
		outcome = "untouched"
	elseif outcome == "sockets" then
		local entries = SOCKETS.read(item)
		local limit = SOCKETS.canSocket(item) and SOCKETS.maxSockets(ItemType(item:getId())) or 0
		if #entries < limit then
			while #entries < limit do
				entries[#entries + 1] = {empty = true}
			end
			-- SOCKETS.write przelicza tez "mods"
			SOCKETS.write(item, entries)
		else
			outcome = "implicit"
		end
	end
	if outcome == "implicit" and not addImplicit(item) then
		outcome = "untouched"
	end

	item:setCustomAttribute(CORRUPTION.attribute, 1)
	RARITY.rebuildMods(item)
	return outcome
end

-- Komunikaty dla gracza po wyniku.
CORRUPTION.messages = {
	untouched = "The flame gutters out. The %s is corrupted, but unchanged.",
	implicit = "Corruption takes hold of the %s: %s.",
	empower = "The flame empowers the %s. Its modifiers grow stronger.",
	sockets = "The %s warps. It now has %d sockets.",
	ruin = "The flame scorches the %s. Its modifiers weaken.",
}

local function isItem(thing)
	local kind = type(thing)
	return (kind == "userdata" or kind == "table") and thing.isItem ~= nil and thing:isItem() == true
end

-- Corrupted flame uzyty na przedmiocie.
function CORRUPTION.use(player, flame, target)
	if flame:getTopParent() ~= player then
		player:sendCancelMessage("The corrupted flame must be in your inventory.")
		return false
	end
	if not isItem(target) then
		player:sendCancelMessage("Use it on an item.")
		return false
	end
	if target:getTopParent() ~= player then
		player:sendCancelMessage("The item must be in your inventory.")
		return false
	end
	if CORRUPTION.isCorrupted(target) then
		player:sendCancelMessage("This item is already corrupted.")
		return false
	end
	if not CORRUPTION.canCorrupt(target) then
		player:sendCancelMessage("This item cannot be corrupted.")
		return false
	end
	if RARITY.isEquipped(target) then
		player:sendCancelMessage("Take the item off first.")
		return false
	end

	local outcome = CORRUPTION.corrupt(target)
	flame:remove(1)
	player:getPosition():sendMagicEffect(CONST_ME_MORTAREA)

	local name = target:getName()
	local text
	if outcome == "implicit" then
		local lines = CORRUPTION.lines(target)
		text = string.format(CORRUPTION.messages.implicit, name, lines and lines[1] or "")
	elseif outcome == "sockets" then
		text = string.format(CORRUPTION.messages.sockets, name, SOCKETS.count(target))
	else
		text = string.format(CORRUPTION.messages[outcome], name)
	end
	player:sendTextMessage(MESSAGE_INFO_DESCR, text)
	SOCKETS.refreshTooltips(player)
	return true
end

-- Flame z zabitego potwora - lista przedmiotow bez rodzica dla SCRAP.dropMonsterLoot.
function CORRUPTION.rollDrops(monster)
	local mType = monster and monster:getType()
	if not mType or monster:getMaster() or mType:experience() <= 0 then
		return {}
	end
	if math.random(10000) > CORRUPTION.dropChance then
		return {}
	end
	local item = Game.createItem(CORRUPTION.flameId, 1)
	return item and {item} or {}
end

-- GM: zdejmuje korupcje (znacznik i implicit). Zmienionych wartosci afiksow nie cofa.
function CORRUPTION.clear(item)
	item:removeCustomAttribute(CORRUPTION.attribute)
	item:removeCustomAttribute(CORRUPTION.implicitAttribute)
	RARITY.rebuildMods(item)
end
