-- Test korupcji (data/lib/core/corruption.lua) na atrapach z tests/item_mocks.lua.
-- Uruchamianie z katalogu serwera:  lua5.4 tests/corruption.lua

local M = dofile('tests/item_mocks.lua')
local newItem, fakePlayer, carried, equip = M.newItem, M.fakePlayer, M.carried, M.equip

dofile('data/lib/core/rarity_affixes.lua')
dofile('data/lib/core/rarity.lua')
dofile('data/lib/core/sockets.lua')
dofile('data/lib/core/corruption.lua')

local passed, failed = 0, 0
local function check(label, condition)
	if condition then
		passed = passed + 1
	else
		failed = failed + 1
		print('BLAD: ' .. label)
	end
end

local FLAME = CORRUPTION.flameId
local sturdy, bear = RARITY.affixByKey("sturdy"), RARITY.affixByKey("bear")

-- zbroja rare z dwoma afiksami, ilvl 30
local function rareArmor(player)
	local item = player and carried(player, 102) or newItem(102)
	RARITY.apply(item, RARITY.RARE, 30, {{affix = sturdy, value = 100}, {affix = bear, value = 40}})
	return item
end

-- === dane ===
local total = 0
for _, outcome in ipairs(CORRUPTION.outcomes) do total = total + outcome.weight end
check('wagi wynikow sumuja sie do 100', total == 100)
local keys = {}
for _, implicit in ipairs(CORRUPTION.implicits) do
	check('unikalny klucz ' .. implicit.key, not keys[implicit.key])
	keys[implicit.key] = true
	for i, tier in ipairs(implicit.tiers) do
		check(implicit.key .. ': min <= max', tier.min <= tier.max)
		if i > 1 then check(implicit.key .. ': progi rosna', tier.ilvl > implicit.tiers[i - 1].ilvl) end
	end
end
check('kazda kategoria ma implicity', #CORRUPTION.candidates(newItem(100)) > 0
	and #CORRUPTION.candidates(newItem(102)) > 0 and #CORRUPTION.candidates(newItem(103)) > 0)
local function hasKey(list, key)
	for _, implicit in ipairs(list) do if implicit.key == key then return true end end
	return false
end
check('buty: movement speed w puli', hasKey(CORRUPTION.candidates(newItem(109)), "c_move"))
check('zbroja: brak movement speed', not hasKey(CORRUPTION.candidates(newItem(102)), "c_move"))
check('tarcza: block w puli', hasKey(CORRUPTION.candidates(newItem(104)), "c_block"))
check('miecz: brak block', not hasKey(CORRUPTION.candidates(newItem(100)), "c_block"))

-- === kto moze byc skorumpowany ===
check('stack nie', not CORRUPTION.canCorrupt(newItem(107, 5)))
check('staly unikat nie', not CORRUPTION.canCorrupt(newItem(108)))
check('zwykla zbroja tak', CORRUPTION.canCorrupt(newItem(102)))

-- === wyniki wymuszone ===
local item = rareArmor()
check('bez zmian', CORRUPTION.corrupt(item, "untouched") == "untouched")
check('znacznik', CORRUPTION.isCorrupted(item))
check('bez zmian: mods te same', item.attrs.mods == "armor:100;stat0:40")
check('drugi raz nie', not CORRUPTION.canCorrupt(item))
check('rarity nie zmieni skorumpowanego', not RARITY.canModify(item))

item = rareArmor()
check('wzmocnienie', CORRUPTION.corrupt(item, "empower") == "empower")
check('afiksy x1.25', item.custom.affixes == "sturdy:125|bear:50" and item.attrs.mods == "armor:125;stat0:50")

item = rareArmor()
check('oslabienie', CORRUPTION.corrupt(item, "ruin") == "ruin")
check('afiksy x0.7', item.custom.affixes == "sturdy:70|bear:28" and item.attrs.mods == "armor:70;stat0:28")

local common = newItem(102)
check('wzmocnienie bez afiksow -> implicit', CORRUPTION.corrupt(common, "empower") == "implicit")
check('implicit zapisany', CORRUPTION.implicitOf(common) ~= nil)
local entry = CORRUPTION.implicitOf(common)
local expected = {}
for _, mod in ipairs(entry.implicit.mods) do expected[#expected + 1] = mod .. ":" .. entry.value end
check('implicit w mods', common.attrs.mods == table.concat(expected, ";"))
check('implicit z puli pancerza', hasKey(CORRUPTION.candidates(newItem(102)), entry.implicit.key))
check('linia implicitu', CORRUPTION.lines(common)[1] == string.format(entry.implicit.label, entry.value))

common = newItem(102)
check('oslabienie bez afiksow -> bez zmian', CORRUPTION.corrupt(common, "ruin") == "untouched")

local helmet = newItem(105)
check('sockety', CORRUPTION.corrupt(helmet, "sockets") == "sockets")
check('helm ma 2 puste sockety', helmet.custom.sockets == "-|-")
local full = newItem(103)
full.custom.sockets = "ruby:1"
check('sockety na maksimum -> implicit', CORRUPTION.corrupt(full, "sockets") == "implicit")
check('gem zostal i daje bonus obok implicitu', full.custom.sockets == "ruby:1"
	and full.attrs.mods:find("res3:3", 1, true) ~= nil)

-- implicit + gem + afiks razem; czyszczenie GM
item = rareArmor()
item.custom.sockets = "amethyst:2"
CORRUPTION.corrupt(item, "implicit")
local parts = item.attrs.mods
check('mods: afiksy, gem i implicit', parts:find("^armor:100;stat0:40;armor:70;") ~= nil)
CORRUPTION.clear(item)
check('clear: bez znacznika i implicitu', not CORRUPTION.isCorrupted(item) and item.attrs.mods == "armor:100;stat0:40;armor:70")

-- === uzycie przez gracza ===
local player = fakePlayer()
local flame = carried(player, FLAME, 2)
local target = rareArmor(player)
check('uzycie', CORRUPTION.use(player, flame, target))
check('flame zuzyty', flame.count == 1)
check('cel skorumpowany', CORRUPTION.isCorrupted(target))
check('komunikat', #player.messages == 1)
check('odswiezenie podpowiedzi', player.refreshed == 1)
check('drugi raz odmowa', not CORRUPTION.use(player, flame, target)
	and player.cancels[#player.cancels] == "This item is already corrupted.")

local worn = rareArmor()
equip(player, worn, CONST_SLOT_ARMOR)
check('zalozony: odmowa', not CORRUPTION.use(player, flame, worn)
	and player.cancels[#player.cancels] == "Take the item off first.")
check('zalozony: flame nie zuzyty', flame.count == 1)
check('cudzy przedmiot: odmowa', not CORRUPTION.use(player, flame, rareArmor()))
check('cel to nie przedmiot: odmowa', not CORRUPTION.use(player, flame, player))

-- dluto odmawia na skorumpowanym, gemy wolno wkladac
local socketed = carried(player, 102)
socketed.custom.sockets = "-"
CORRUPTION.corrupt(socketed, "untouched")
check('dluto: odmowa', not SOCKETS.addSocket(player, carried(player, SOCKETS.chiselId, 1), socketed)
	and player.cancels[#player.cancels] == "Corrupted items cannot be modified.")
check('gem: wolno', SOCKETS.insert(player, carried(player, SOCKETS.gemByKey("ruby").ids[1], 1), socketed))

-- === losowanie ===
math.randomseed(11)
local seen = {}
for _ = 1, 3000 do
	local outcome = CORRUPTION.corrupt(rareArmor())
	seen[outcome] = (seen[outcome] or 0) + 1
end
for _, outcome in ipairs(CORRUPTION.outcomes) do
	check('wynik wystepuje: ' .. outcome.key, (seen[outcome.key] or 0) > 0)
end
-- zbroja ma 3 sockety maksymalnie i ich nie ma, wiec "sockets" zawsze sie udaje (~10%)
check('rozklad wynikow z grubsza zgodny', seen.untouched > 600 and seen.untouched < 900
	and seen.implicit > 750 and seen.implicit < 1050)

print(string.format('corruption: %d ok, %d bledow', passed, failed))
os.exit(failed == 0 and 0 or 1)
