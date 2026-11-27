-- System rzadkosci (tfs1098).
--
-- Kazda sztuka wyposazenia moze miec wlasna rzadkosc i wylosowane afiksy - jak w Diablo
-- czy PoE. Stopni jest szesc; z lootu losuja sie cztery pierwsze, Unique i Mythic Unique
-- maja wlasne zrodla (bossowie, orby).
--
-- Co gdzie siedzi na przedmiocie:
--   atrybut "rarity"  - numer stopnia (silnik: ITEM_ATTRIBUTE_RARITY), 0 = common
--   atrybut "mods"    - mechaniczna suma bonusow, "klucz:wartosc;..."; to z niego czyta
--                       C++ (Item::getMods) i dolicza je do armoru, energy shielda,
--                       skilli, statow i odpornosci. Wartosc wyliczamy tutaj, silnik
--                       nie zna afiksow z nazwy
--   atrybut "name"    - nazwa z czlonami afiksow ("Sturdy Plate Armor of the Bear")
--   custom "affixes"  - zapis wylosowanych afiksow, "klucz:wartosc|..."; zrodlo prawdy
--                       dla opisu w kliencie i dla przyszlego ulepszania
--   custom "ilvl"     - poziom przedmiotu, z ktorego liczyly sie zakresy rolli
--
-- "mods" jest tylko wyliczone z "affixes" i z gemow w socketach (custom "sockets",
-- data/lib/core/sockets.lua) - zawsze przez RARITY.rebuildMods, nigdy recznie.
--
-- WAZNE: bonusy zalozonego przedmiotu sa dodawane przy zakladaniu i odejmowane przy
-- zdejmowaniu (MoveEvent::EquipItem / DeEquipItem). Podmiana afiksow na przedmiocie,
-- ktory siedzi w slocie, rozjechalaby ten bilans - ulepszanie ma dzialac wylacznie na
-- przedmiocie poza slotami (RARITY.canModify).
--
-- Pula afiksow: data/lib/core/rarity_affixes.lua
-- Losowanie przy dropie: data/lib/core/scrap.lua (SCRAP.dropMonsterLoot)

RARITY = {
	COMMON = 0,
	MAGIC = 1,
	RARE = 2,
	LEGENDARY = 3,
	UNIQUE = 4,
	MYTHIC = 5,

	-- Stopnie. affixes = ile afiksow dostaje przedmiot przy losowaniu.
	-- fixed = przedmiot ma z gory ustalone staty, nie losujemy mu nic.
	tiers = {
		[0] = {key = "common", name = "Common", color = "#c8c8c8", affixes = 0},
		[1] = {key = "magic", name = "Magic", color = "#6a9bff", affixes = 1},
		[2] = {key = "rare", name = "Rare", color = "#b45ef7", affixes = 3},
		[3] = {key = "legendary", name = "Legendary", color = "#ffd24a", affixes = 3, aspect = true},
		[4] = {key = "unique", name = "Unique", color = "#d08a3c", fixed = true},
		[5] = {key = "mythic", name = "Mythic Unique", color = "#3fdc84", fixed = true},
	},

	-- Wagi losowania stopnia przy dropie. Unique i Mythic tu nie wystepuja: nie sypia
	-- sie z ogolnej puli, tylko z wlasnych zrodel.
	dropWeights = {
		[0] = 1000,
		[1] = 240,
		[2] = 55,
		[3] = 5,
	},

	-- Poziom przedmiotu z potwora. Bez wpisu liczy sie z doswiadczenia (patrz
	-- RARITY.monsterItemLevel); tabela jest na recznie ustawione wyjatki.
	monsterLevels = {},

	-- Sufit poziomu przedmiotu.
	maxItemLevel = 100,

	-- Stale unikaty rozpoznajemy po typie, takze dla juz istniejacych sztuk.
	-- Efekty przy zakladaniu/zdejmowaniu definiuje items.xml.
	uniques = {
		[2195] = {"Speed +200%"},
		[2474] = {"Speed +180%"},
		[2656] = {"Grants invisibility while equipped"},
	},
}

local TIER_BY_KEY = {}
for id, tier in pairs(RARITY.tiers) do
	TIER_BY_KEY[tier.key] = id
end

-- === rozpoznanie przedmiotu ===

local ARMOR_SLOTS = {
	{SLOTP_HEAD, "head"},
	{SLOTP_ARMOR, "body"},
	{SLOTP_LEGS, "legs"},
	{SLOTP_BELT, "belt"},
	{SLOTP_FEET, "feet"},
}

local JEWEL_SLOTS = {
	{SLOTP_NECKLACE, "amulet"},
	{SLOTP_RING, "ring"},
}

-- Etykiety przedmiotu, po ktorych afiksy wybieraja, gdzie moga wypasc. Zwraca tabele
-- w postaci zbioru ({weapon = true}) albo nil dla rzeczy, ktore nie sa wyposazeniem.
function RARITY.tagsOf(itemType)
	if not itemType then
		return nil
	end

	local tags = nil
	local function tag(name)
		tags = tags or {}
		tags[name] = true
	end

	local weaponType = itemType:getWeaponType()
	if weaponType == WEAPON_SHIELD then
		tag("shield")
	elseif weaponType == WEAPON_SWORD or weaponType == WEAPON_CLUB or weaponType == WEAPON_AXE then
		tag("weapon")
		tag("melee")
	elseif weaponType == WEAPON_DISTANCE then
		tag("weapon")
		tag("distance")
	elseif weaponType == WEAPON_WAND then
		tag("weapon")
		tag("wand")
	end

	local slot = itemType:getSlotPosition()
	for _, entry in ipairs(ARMOR_SLOTS) do
		if bit.band(slot, entry[1]) ~= 0 then
			tag("armor")
			tag(entry[2])
		end
	end
	for _, entry in ipairs(JEWEL_SLOTS) do
		if bit.band(slot, entry[1]) ~= 0 then
			tag("jewel")
			tag(entry[2])
		end
	end

	-- Mikstury odnawiajace zycie albo mane (data/lib/core/potions.lua) maja wlasna pule
	-- afiksow. Berserk, antidote i krew demona zostaja bez rzadkosci.
	local potion = POTIONS and POTIONS.recoveryOf(itemType:getId())
	if potion then
		tag("flask")
		if potion.health then
			tag("lifeflask")
		end
		if potion.mana then
			tag("manaflask")
		end
	end

	return tags
end

-- Czy na tym przedmiocie ma sens rzadkosc. Amunicja i rzeczy stackowalne odpadaja:
-- afiksy sa wlasnoscia pojedynczej sztuki, a stos sztuk jej nie utrzyma.
-- Wykluczamy tez czasowe/zuzywalne wyposazenie, lacznie z jego forma po zalozeniu.
local function hasLimitedUses(itemType, visited)
	local id = itemType:getId()
	if visited[id] then
		return false
	end
	visited[id] = true
	if itemType:getDuration() > 0 or itemType:getCharges() > 0
		or itemType:hasShowDuration() or itemType:hasShowCharges() then
		return true
	end
	for _, transformId in ipairs({itemType:getTransformEquipId(), itemType:getTransformDeEquipId()}) do
		if transformId > 0 and hasLimitedUses(ItemType(transformId), visited) then
			return true
		end
	end
	return false
end

function RARITY.canRoll(item)
	if not item then
		return false
	end
	local itemType = ItemType(item:getId())
	if itemType:isStackable() or item:getCharges() > 0
		or (tonumber(item:getAttribute(ITEM_ATTRIBUTE_DURATION)) or 0) > 0
		or hasLimitedUses(itemType, {}) then
		return false
	end
	return RARITY.tagsOf(itemType) ~= nil
end

-- === odczyt ===

function RARITY.of(item)
	if DUNGEON and DUNGEON.isMap(item) then DUNGEON.ensure(item); return RARITY.COMMON end
	if not item then
		return RARITY.COMMON
	end
	if RARITY.uniques[item:getId()] then
		return RARITY.UNIQUE
	end
	return tonumber(item:getAttribute("rarity")) or RARITY.COMMON
end

function RARITY.tierData(tier)
	return RARITY.tiers[tier] or RARITY.tiers[RARITY.COMMON]
end

function RARITY.tierByKey(key)
	return TIER_BY_KEY[key]
end

function RARITY.itemLevel(item)
	return tonumber(item and item:getCustomAttribute("ilvl")) or 1
end

-- Wylosowane afiksy jako lista {affix = <definicja z RARITY_AFFIXES>, value = <roll>}.
function RARITY.affixesOf(item)
	if item and RARITY.uniques[item:getId()] then
		return {}
	end
	local packed = item and item:getCustomAttribute("affixes")
	if type(packed) ~= "string" or packed == "" then
		return {}
	end

	local entries = {}
	for chunk in packed:gmatch("[^|]+") do
		local key, value = chunk:match("^([^:]+):(-?%d+)$")
		local affix = key and RARITY.affixByKey(key)
		if affix then
			entries[#entries + 1] = {affix = affix, value = tonumber(value)}
		end
	end
	return entries
end

local AFFIX_BY_KEY = nil

function RARITY.affixByKey(key)
	if not AFFIX_BY_KEY then
		AFFIX_BY_KEY = {}
		for _, affix in ipairs(RARITY_AFFIXES) do
			AFFIX_BY_KEY[affix.key] = affix
		end
	end
	return AFFIX_BY_KEY[key]
end

-- === losowanie ===

local function weightedPick(entries, totalWeight)
	if totalWeight <= 0 then
		return nil
	end
	local roll = math.random(totalWeight)
	for _, entry in ipairs(entries) do
		roll = roll - entry.weight
		if roll <= 0 then
			return entry.value
		end
	end
	return entries[#entries] and entries[#entries].value
end

-- Prog wartosci afiksu dla danego poziomu przedmiotu: ostatni wpis o ilvl <= poziom.
local function affixRange(affix, ilvl)
	local range = nil
	for _, tier in ipairs(affix.tiers) do
		if tier.ilvl <= ilvl then
			range = tier
		else
			break
		end
	end
	return range
end

-- Stopien rzadkosci przy dropie. luck to procentowy naddatek do wag stopni powyzej
-- common (100 = dwa razy wieksza szansa na kazdy z nich).
function RARITY.rollTier(luck)
	local entries = {}
	local total = 0
	for tier, weight in pairs(RARITY.dropWeights) do
		if tier ~= RARITY.COMMON and luck and luck > 0 then
			weight = math.floor(weight * (100 + luck) / 100)
		end
		if weight > 0 then
			entries[#entries + 1] = {value = tier, weight = weight}
			total = total + weight
		end
	end
	return weightedPick(entries, total) or RARITY.COMMON
end

-- Losuje liste afiksow dla przedmiotu. Nie zapisuje niczego - patrz RARITY.apply.
function RARITY.rollAffixes(item, count, ilvl)
	if count <= 0 then
		return {}
	end

	local tags = RARITY.tagsOf(ItemType(item:getId()))
	if not tags then
		return {}
	end

	-- kandydaci: afiks pasuje do przedmiotu i ma prog dla tego poziomu
	local candidates = {}
	for _, affix in ipairs(RARITY_AFFIXES) do
		-- afiksy oznaczone jako legacy zostaja tylko po to, zeby stare sztuki dalo sie
		-- opisac; nowe losowania juz ich nie biora
		local fits = not affix.legacy
		if fits then
			fits = false
			for _, group in ipairs(affix.groups) do
				if tags[group] then
					fits = true
					break
				end
			end
		end
		if fits and affixRange(affix, ilvl) then
			candidates[#candidates + 1] = affix
		end
	end

	local chosen = {}
	local usedPools = {}
	for _ = 1, count do
		local entries = {}
		local total = 0
		for _, affix in ipairs(candidates) do
			-- afiks mikstury nie ma pola mod - wyklucza sie po wlasnym kluczu
			local pool = affix.pool or affix.mod or affix.key
			if not usedPools[pool] then
				local weight = affix.weight or 100
				entries[#entries + 1] = {value = affix, weight = weight}
				total = total + weight
			end
		end

		local affix = weightedPick(entries, total)
		if not affix then
			break
		end

		usedPools[affix.pool or affix.mod or affix.key] = true
		local range = affixRange(affix, ilvl)
		chosen[#chosen + 1] = {affix = affix, value = math.random(range.min, range.max)}
	end

	return chosen
end

-- Afiks moze opisywac przedzial - odpowiednik "Adds X to Y Physical Damage" z PoE.
-- Losujemy wtedy tylko dolny koniec, a gorny wyliczamy z niego stalym wspolczynnikiem
-- (affix.pair.scale). Dzieki temu na przedmiocie zapisana zostaje jedna liczba, a oba
-- konce da sie odtworzyc w dowolnym momencie.
function RARITY.pairValue(affix, value)
	if not affix or not affix.pair then
		return nil
	end
	return math.max(value + 1, math.floor(value * affix.pair.scale + 0.5))
end

-- === zapis ===

-- Nazwa przedmiotu z czlonami afiksow. Bierzemy najwyzej jeden prefiks i jeden sufiks -
-- reszta afiksow siedzi w opisie, nie w nazwie.
local function buildName(baseName, entries)
	local prefix, suffix = nil, nil
	for _, entry in ipairs(entries) do
		if entry.affix.kind == "prefix" and not prefix then
			prefix = entry.affix.name:lower()
		elseif entry.affix.kind == "suffix" and not suffix then
			suffix = entry.affix.name:lower()
		end
	end

	local name = baseName
	if prefix then
		name = prefix .. " " .. name
	end
	if suffix then
		name = name .. " of " .. suffix
	end
	return name
end

-- Refresh only the casing of an existing generated name; preserve custom names
-- and all combat attributes, including those of equipped items.
function RARITY.normalizeName(item)
	local entries = RARITY.affixesOf(item)
	if #entries == 0 then return end
	local name = buildName(ItemType(item:getId()):getName(), entries)
	local current = item:getName()
	if current ~= name and current:lower() == name:lower() then
		item:setAttribute("name", name)
	end
end

-- Zapisuje rzadkosc i afiksy na przedmiocie. entries w formacie z RARITY.rollAffixes.
function RARITY.apply(item, tier, ilvl, entries)
	if RARITY.isEquipped(item) then
		return item
	end
	if RARITY.uniques[item:getId()] then
		return item
	end
	entries = entries or {}

	local affixParts = {}
	for _, entry in ipairs(entries) do
		affixParts[#affixParts + 1] = entry.affix.key .. ":" .. entry.value
	end

	item:setAttribute("rarity", tier)
	item:setCustomAttribute("ilvl", ilvl)

	if #entries > 0 then
		item:setCustomAttribute("affixes", table.concat(affixParts, "|"))
		-- Nazwe skladamy zawsze od bazy z ItemType, nigdy od item:getName() - ten po
		-- pierwszym losowaniu zwraca juz nazwe z afiksami i ponowne ulepszenie
		-- doklejaloby czlony jeden na drugi.
		item:setAttribute("name", buildName(ItemType(item:getId()):getName(), entries))
	else
		item:removeCustomAttribute("affixes")
		item:removeAttribute("name")
	end
	-- "mods" z zapisanych afiksow i gemow w socketach (data/lib/core/sockets.lua)
	RARITY.rebuildMods(item)

	return item
end

-- Czesci atrybutu "mods" z afiksow tej sztuki ("armor:120", "attackmin:5"...).
function RARITY.modParts(item)
	local parts = {}
	for _, entry in ipairs(RARITY.affixesOf(item)) do
		-- Afiksy mikstur (pole flask) nie maja klucza "mods": czyta je dopiero
		-- POTIONS.statsOf przy lyku, silnik nic o nich nie wie.
		if entry.affix.mod then
			parts[#parts + 1] = entry.affix.mod .. ":" .. entry.value
			local pairValue = RARITY.pairValue(entry.affix, entry.value)
			if pairValue then
				parts[#parts + 1] = entry.affix.pair.mod .. ":" .. pairValue
			end
		end
	end
	return parts
end

-- Przelicza "mods" od zera: afiksy + gemy w socketach. Jedyne miejsce, ktore pisze ten
-- atrybut - ItemMods::parse sumuje powtorzone klucze, wiec oba zrodla po prostu sie
-- doklejaja. Wolajacy pilnuje, zeby przedmiot nie byl zalozony (RARITY.isEquipped).
function RARITY.rebuildMods(item)
	local parts = RARITY.modParts(item)
	if SOCKETS then
		for _, part in ipairs(SOCKETS.modParts(item)) do
			parts[#parts + 1] = part
		end
	end
	-- implicit korupcji (data/lib/core/corruption.lua)
	if CORRUPTION then
		for _, part in ipairs(CORRUPTION.modParts(item)) do
			parts[#parts + 1] = part
		end
	end
	if #parts > 0 then
		item:setAttribute("mods", table.concat(parts, ";"))
	else
		item:removeAttribute("mods")
	end
end

-- Zdejmuje z przedmiotu wszystko, co dolozyla rzadkosc. Sockety i gemy zostaja -
-- "mods" po czyszczeniu trzyma juz tylko ich bonusy.
function RARITY.clear(item)
	if RARITY.isEquipped(item) then
		return item
	end
	item:removeAttribute("rarity")
	item:removeAttribute("name")
	item:removeCustomAttribute("affixes")
	item:removeCustomAttribute("ilvl")
	RARITY.rebuildMods(item)
	return item
end

-- Pelne losowanie dla swiezo utworzonego przedmiotu. tier pominiety = losujemy.
-- Zwraca nadany stopien.
function RARITY.roll(item, ilvl, tier, luck)
	if item and RARITY.isEquipped(item) then
		return RARITY.of(item)
	end
	if item and RARITY.uniques[item:getId()] then
		-- Nie losujemy afiksow ani nie pozwalamy wymusic innego stopnia.
		item:setAttribute("rarity", RARITY.UNIQUE)
		item:setCustomAttribute("ilvl", math.max(1, math.min(RARITY.maxItemLevel, math.floor(ilvl or 1))))
		return RARITY.UNIQUE
	end
	if not RARITY.canRoll(item) then
		return RARITY.COMMON
	end

	ilvl = math.max(1, math.min(RARITY.maxItemLevel, math.floor(ilvl or 1)))
	tier = tier or RARITY.rollTier(luck)
	RARITY.clear(item)

	local data = RARITY.tierData(tier)
	if data.fixed then
		-- Unique i Mythic maja staty z wlasnej definicji, nie z losowania
		item:setAttribute("rarity", tier)
		item:setCustomAttribute("ilvl", ilvl)
		return tier
	end

	local entries = RARITY.rollAffixes(item, data.affixes or 0, ilvl)
	if #entries == 0 then
		-- nie bylo z czego losowac - zostaje common, zeby nie bylo pustych "rare"
		return RARITY.COMMON
	end

	RARITY.apply(item, tier, ilvl, entries)
	return tier
end

-- Czy przedmiot siedzi w slocie gracza.
--
-- Rodzicem przedmiotu bywa gracz, kontener albo kratka, a Tile nie ma w Lua metody
-- isPlayer - pytanie "czy rodzic jest graczem" wywalaloby sie na przedmiocie lezacym
-- na ziemi. Dlatego pytamy odwrotnie: czy rodzic w ogole umie getSlotItem (samo
-- odczytanie brakujacej metody zwraca nil, nie blad), a jesli tak - czy ktorys slot
-- trzyma dokladnie te sztuke.
function RARITY.isEquipped(item)
	local parent = item and item:getParent()
	if not parent or not parent.getSlotItem then
		return false
	end

	-- Aktywne sloty: standardowy ekwipunek oraz pas. Pola uniwersalne sa magazynem.
	for slot = CONST_SLOT_HEAD, CONST_SLOT_LAST do
		if (slot <= CONST_SLOT_AMMO or slot == CONST_SLOT_BELT) and parent:getSlotItem(slot) == item then
			return true
		end
	end
	return false
end

-- Czy przedmiot wolno ulepszac. Zalozony odpada: jego bonusy sa juz doliczone do
-- gracza (MoveEvent::EquipItem), a zdejmowanie odjeloby inne wartosci niz dodalo
-- zakladanie - staty rozjechalyby sie na stale.
function RARITY.canModify(item)
	if item and RARITY.uniques[item:getId()] then
		return false
	end
	-- skorumpowanego przedmiotu nic juz nie zmienia (data/lib/core/corruption.lua)
	if CORRUPTION and CORRUPTION.isCorrupted(item) then
		return false
	end
	if not RARITY.canRoll(item) then
		return false
	end
	return not RARITY.isEquipped(item)
end

-- Suma bonusow wg klucza "mods" - tym samym, ktorego uzywa C++. Podpowiedz o
-- przedmiocie dolicza z tego naddatek do statow bazy (armor, attack, defense).
function RARITY.modTotals(item)
	local totals = {}
	for _, entry in ipairs(RARITY.affixesOf(item)) do
		local mod = entry.affix.mod
		-- afiksy mikstur nie maja klucza "mods"
		if mod then
			totals[mod] = (totals[mod] or 0) + entry.value

			local pairValue = RARITY.pairValue(entry.affix, entry.value)
			if pairValue then
				local pairMod = entry.affix.pair.mod
				totals[pairMod] = (totals[pairMod] or 0) + pairValue
			end
		end
	end
	return totals
end

-- === opis dla klienta ===

-- Komplet danych o rzadkosci jednej sztuki - uzywa tego podpowiedz o przedmiocie
-- (opcode 61) i etykiety lootu.
function RARITY.describe(item)
	if DUNGEON and DUNGEON.isMap(item) then return DUNGEON.describe(item) end
	local tier = RARITY.of(item)
	local data = RARITY.tierData(tier)

	local lines = {}
	for _, line in ipairs((item and RARITY.uniques[item:getId()]) or {}) do
		lines[#lines + 1] = line
	end
	for _, entry in ipairs(RARITY.affixesOf(item)) do
		-- afiks bez przedzialu ma w etykiecie jedno %s, a nadmiarowy argument
		-- string.format po prostu pomija
		lines[#lines + 1] = string.format(entry.affix.label, entry.value,
			RARITY.pairValue(entry.affix, entry.value))
	end

	return {
		tier = tier,
		key = data.key,
		name = data.name,
		color = data.color,
		lines = lines,
		ilvl = RARITY.itemLevel(item),
	}
end

-- === potwory ===

-- Poziom przedmiotow z tego potwora. Bez wpisu w RARITY.monsterLevels liczymy go
-- z doswiadczenia - rosnie wolno, zeby grubi bossowie nie wyskakiwali od razu na sufit.
function RARITY.monsterItemLevel(mType)
	if not mType then
		return 1
	end

	local override = RARITY.monsterLevels[mType:name():lower()]
	if override then
		return override
	end

	local experience = mType:experience() or 0
	if experience <= 0 then
		return 1
	end
	return math.max(1, math.min(RARITY.maxItemLevel, math.floor(experience ^ 0.45)))
end
