-- Rejestr zakresow storage gracza (lib/core/storages.lua, PlayerStorageRanges), audyt 26.11.2026,
-- znalezisko 17-03: zadne dwa zakresy sie nie przecinaja, a numery, ktorych uzywaja moduly, leza
-- w ich wlasnych zakresach. Tak wylapana zostalaby kolizja Fate i drzewek czarow (04-01).
--   cd ~/tfs1098/server && lua5.4 tests/storage_ranges.lua

local checks, failures = 0, 0
local function check(cond, label)
	checks = checks + 1
	if not cond then
		failures = failures + 1
		print("FAIL: " .. label)
	end
end

CONDITION_ATTRIBUTES, CONDITION_REGENERATION, CONDITIONID_DEFAULT = 1, 2, -1
CONDITION_PARAM_TICKS, CONDITION_PARAM_SUBID = 1, 2
CONDITION_PARAM_SKILL_FIST, CONDITION_PARAM_SKILL_MELEE, CONDITION_PARAM_SKILL_DISTANCE = 10, 11, 12
CONDITION_PARAM_STAT_MAGICPOINTS, CONDITION_PARAM_STAT_MAXHITPOINTS, CONDITION_PARAM_STAT_MAXMANAPOINTS = 13, 14, 15
CONDITION_PARAM_SPECIALSKILL_CRITICALHITCHANCE, CONDITION_PARAM_SPECIALSKILL_CRITICALHITAMOUNT = 20, 21
CONDITION_PARAM_SPECIALSKILL_LIFELEECHCHANCE, CONDITION_PARAM_SPECIALSKILL_LIFELEECHAMOUNT = 22, 23
CONDITION_PARAM_SPECIALSKILL_MANALEECHCHANCE, CONDITION_PARAM_SPECIALSKILL_MANALEECHAMOUNT = 24, 25
CONDITION_PARAM_HEALTHGAIN, CONDITION_PARAM_HEALTHTICKS, CONDITION_PARAM_MANAGAIN, CONDITION_PARAM_MANATICKS = 30, 31, 32, 33
SKULL_BLACK = 5
SKILL_POINTS = {bonusPerPoint = 5}
function Condition() return {setParameter = function() end} end
function Vocation(id) return {getId = function() return id end, getDemotion = function() return nil end, getName = function() return 'v' .. id end} end
Player = {}
Game = {getPlayers = function() return {} end}
dofile('data/lib/core/storages.lua')
dofile('data/lib/core/creed.lua')
dofile('data/lib/core/creed_marauder.lua')
dofile('data/lib/core/fate.lua')
CREED.initializeFate()
dofile('data/lib/core/spelltree.lua')

check(type(PlayerStorageRanges) == "table" and #PlayerStorageRanges > 10, "rejestr zakresow istnieje")
local byName = {}
for _, range in ipairs(PlayerStorageRanges) do
	local name, first, last, owner = range[1], range[2], range[3], range[4]
	check(type(name) == "string" and type(owner) == "string" and owner ~= "", "zakres ma nazwe i wlasciciela: " .. tostring(name))
	check(type(first) == "number" and type(last) == "number" and first <= last, "zakres " .. tostring(name) .. " ma poprawne konce")
	check(byName[name] == nil, "nazwa zakresu jest jedna: " .. tostring(name))
	byName[name] = range
end
for i = 1, #PlayerStorageRanges do
	for j = i + 1, #PlayerStorageRanges do
		local a, b = PlayerStorageRanges[i], PlayerStorageRanges[j]
		check(a[3] < b[2] or b[3] < a[2], string.format("zakresy sie nie przecinaja: %s (%d-%d) i %s (%d-%d)",
			a[1], a[2], a[3], b[1], b[2], b[3]))
	end
end
local function inside(name, key, label)
	local range = byName[name]
	check(range ~= nil and key >= range[2] and key <= range[3],
		string.format("%s = %s lezy w zakresie '%s'", label, tostring(key), name))
end
local function rangeOf(key)
	for _, range in ipairs(PlayerStorageRanges) do
		if key >= range[2] and key <= range[3] then return range[1] end
	end
end

-- nazwane klucze: kazdy w jakims zakresie, zaden numer dwa razy
local used = {}
for name, key in pairs(PlayerStorageKeys) do
	check(rangeOf(key) ~= nil, "PlayerStorageKeys." .. name .. " = " .. key .. " ma zakres w rejestrze")
	check(used[key] == nil, string.format("numer %d ma jedna nazwe (%s / %s)", key, name, tostring(used[key])))
	used[key] = name
end

-- Fate: kazdy wezel kazdego drzewka
local fateNodes = 0
local function checkFate(nodes)
	for _, node in ipairs(nodes or {}) do
		fateNodes = fateNodes + 1
		local key = CREED.nodeStorageBase + node.id
		if rangeOf(key) ~= "Fate nodes" then
			inside("Fate nodes", key, "wezel Fate " .. node.id)
		end
	end
end
checkFate(CREED.passives)
for _, tree in pairs(CREED.trees or {}) do checkFate(tree) end
checks = checks + 1
if fateNodes < 3000 then failures = failures + 1 print("FAIL: wczytane drzewko Fate (" .. fateNodes .. " wezlow)") end

-- drzewka czarow
inside("spell trees", SPELL_TREE.storageTree, "SPELL_TREE.storageTree")
local spellNodes = 0
for _, trees in pairs(SPELL_TREE.trees) do
	for _, tree in ipairs(trees) do
		for _, node in ipairs(tree.nodes) do
			spellNodes = spellNodes + 1
			local key = SPELL_TREE.storageNodeBase + node.id
			if rangeOf(key) ~= "spell trees" then
				inside("spell trees", key, "czar " .. node.id)
			end
		end
	end
end
check(spellNodes >= 300, "wczytane drzewka czarow (" .. spellNodes .. " czarow)")
check(rangeOf(SPELL_TREE.legacyStorageTree) == "Fate nodes", "stary numer wyboru drzewka lezy dzis w zakresie Fate (stad migracja)")

-- stale trzymane w modulach: czytane z tekstu plikow, zeby nie ladowac calej reszty silnika
local function constant(path, pattern)
	local file = assert(io.open(path))
	local text = file:read("a")
	file:close()
	return tonumber(text:match(pattern))
end
local literals = {
	{"pets", "data/lib/core/pets.lua", "storageCurrent%s*=%s*(%d+)", "PETS.storageCurrent"},
	{"pets", "data/lib/core/pets.lua", "storageUnlockBase%s*=%s*(%d+)", "PETS.storageUnlockBase"},
	{"rune effects", "data/lib/core/runeeffects.lua", "storageCurrent%s*=%s*(%d+)", "RUNE_EFFECTS.storageCurrent"},
	{"rune effects", "data/lib/core/runeeffects.lua", "storageUnlockBase%s*=%s*(%d+)", "RUNE_EFFECTS.storageUnlockBase"},
	{"ranger companion", "data/lib/core/spells_ranger.lua", "storage%s*=%s*{growth%s*=%s*(%d+)", "RANGER.storage.growth"},
	{"ranger companion", "data/lib/core/spells_ranger.lua", "storage%s*=%s*{growth%s*=%s*%d+,%s*called%s*=%s*(%d+)", "RANGER.storage.called"},
}
for _, entry in ipairs(literals) do
	local value = constant(entry[2], entry[3])
	check(value ~= nil, entry[4] .. " znalezione w " .. entry[2])
	if value then inside(entry[1], value, entry[4]) end
end
-- pety: 72000 + id (do maxId) musi sie zmiescic w zakresie
local maxPet = constant("data/lib/core/pets.lua", "maxId%s*=%s*(%d+)")
check(maxPet ~= nil, "PETS.maxId znalezione")
if maxPet then inside("pets", 72000 + maxPet, "ostatni pet") end

print(string.format("storage_ranges: %d sprawdzen, %d bledow", checks, failures))
if failures > 0 then
	os.exit(1)
end
