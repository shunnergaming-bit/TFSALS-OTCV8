-- Test lib/core/loot_beam.lua na atrapie silnika: wybor efektu, pulsowanie przez 30 s, zmiana kolorow.
--   cd ~/tfs1098/server && lua5.4 tests/loot_beam.lua
local clock = 5000000
os.mtime = function() return clock end
local events = {}
function addEvent(fn, delay, ...) events[#events + 1] = {at = clock + delay, fn = fn, args = {...}} end
local function advance(ms)
	clock = clock + ms
	local due = events
	events = {}
	for _, event in ipairs(due) do
		if event.at <= clock then event.fn(table.unpack(event.args)) else events[#events + 1] = event end
	end
end

local sent = {}
function Position(x, y, z)
	return {x = x, y = y, z = z, sendMagicEffect = function(self, effect) sent[#sent + 1] = effect end}
end

local MAP_ID = 60121 -- Frozen
RARITY = {of = function(item) return item.tier end}
DUNGEON = {isMap = function(item) return item.id == MAP_ID end}
dofile("data/lib/core/rarity_effects.lua")
dofile("data/lib/core/loot_beam.lua")

local function item(tier) return {tier = tier, id = 100, getId = function() return 100 end} end
local map = {tier = 0, id = MAP_ID, getId = function() return MAP_ID end}

-- sam Common: bez efektu
assert(not LOOT_BEAM.start(Position(1, 1, 7), {item(0), item(0)}) and #sent == 0)

-- najwyzsza rzadkosc z calego zrzutu
local itemEffect, mapEffect = LOOT_BEAM.effectsFor({item(1), item(3), item(0)})
assert(itemEffect == RARITY_EFFECTS.item[3] and mapEffect == 0)

-- sam przedmiot Rare: pulsy co 800 ms przez 30 s, zawsze ten sam efekt
assert(LOOT_BEAM.start(Position(1, 1, 7), {item(2)}))
assert(#sent == 1 and sent[1] == RARITY_EFFECTS.item[2])
for _ = 1, 100 do advance(LOOT_BEAM.interval) end
local expected = math.ceil(LOOT_BEAM.duration / LOOT_BEAM.interval)
assert(#sent == expected, "pulsow: " .. #sent .. ", oczekiwano " .. expected)
for _, effect in ipairs(sent) do assert(effect == RARITY_EFFECTS.item[2]) end
assert(#events == 0, "po 30 s nic nie moze zostac w kolejce")

-- mapa przy Common: tylko kolor mapy
sent = {}
assert(LOOT_BEAM.start(Position(1, 1, 7), {item(0), map}))
advance(LOOT_BEAM.interval)
assert(sent[1] == RARITY_EFFECTS.map[MAP_ID] and sent[2] == RARITY_EFFECTS.map[MAP_ID])
for _ = 1, 100 do advance(LOOT_BEAM.interval) end

-- przedmiot Legendary + mapa: na zmiane
sent = {}
assert(LOOT_BEAM.start(Position(1, 1, 7), {item(3), map}))
for _ = 1, 3 do advance(LOOT_BEAM.interval) end
assert(sent[1] == RARITY_EFFECTS.item[3] and sent[2] == RARITY_EFFECTS.map[MAP_ID]
	and sent[3] == RARITY_EFFECTS.item[3] and sent[4] == RARITY_EFFECTS.map[MAP_ID])

print(string.format("loot_beam ok: %d pulsow na zrzut", expected))
