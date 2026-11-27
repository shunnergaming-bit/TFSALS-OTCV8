-- Test czaru Rocket Bomb na atrapie silnika: celownik 5x5, rakieta + wybuch, ogien w 5x5.
-- Uruchamianie z katalogu serwera:  lua5.4 tests/rocket_bomb.lua
local events, hits, effects, aims, now = {}, {}, {}, {}, 0
json = {encode = function(v) return v end}
COMBAT_FIREDAMAGE, CONST_ME_NONE, ORIGIN_SPELL, TILESTATE_PROTECTIONZONE, CONST_PROP_BLOCKSOLID = 2, 0, 1, 1, 1
function addEvent(fn, delay, ...) events[#events + 1] = {fn = fn, at = now + delay, args = {...}} return #events end
local creatures, pzTiles, walls = {}, {}, {}
function Position(x, y, z)
	local p = {x = x, y = y, z = z}
	function p:isSightClear(other) return true end
	function p:sendMagicEffect(id) effects[#effects + 1] = {id = id, x = self.x, y = self.y, at = now} end
	return p
end
function Tile(p)
	local key = p.x .. ":" .. p.y
	return {
		hasFlag = function() return pzTiles[key] == true end,
		getGround = function() return true end,
		hasProperty = function() return walls[key] == true end,
	}
end
local function creature(id, x, y, kind)
	local c = {id = id, pos = Position(x, y, 7)}
	function c:getId() return id end
	function c:getPosition() return self.pos end
	function c:getHealth() return 100 end
	function c:isPlayer() return kind == "player" end
	function c:isMonster() return kind == "monster" end
	function c:getMaster() return nil end
	function c:getPlayer() return kind == "player" and self or nil end
	function c:getTile() return Tile(self.pos) end
	creatures[id] = c
	return c
end
function Creature(id) return creatures[id] end
function Player(id) local c = creatures[id] return c and c:isPlayer() and c or nil end
Game = {getSpectators = function(p, multi, onlyPlayers, rx)
	local list = {}
	for _, c in pairs(creatures) do
		if math.abs(c.pos.x - p.x) <= rx and math.abs(c.pos.y - p.y) <= rx then list[#list + 1] = c end
	end
	return list
end}
function doTargetCombat(cid, target, kind, minimum, maximum, effect, origin, a, b, c, hide)
	hits[#hits + 1] = {target = target, kind = kind, min = minimum, max = maximum, at = now}
end
SPELL_DAMAGE = {values = function(player, stat, element) assert(element == "fire") return -10, -20 end}
GROUND_FX = {requestAim = function(player, key, size, callback) aims[#aims + 1] = {key = key, size = size, callback = callback} end}
dofile("data/lib/core/profession_spells.lua")
dofile("data/lib/core/rocket_bomb.lua")
dofile("data/spells/scripts/attack/rocket_bomb.lua")

local function run(ms)
	local stop = now + ms
	while true do
		local nextId
		for id, e in pairs(events) do if e.at <= stop and (not nextId or e.at < events[nextId].at) then nextId = id end end
		if not nextId then break end
		local e = events[nextId]; events[nextId] = nil; now = e.at
		e.fn(table.unpack(e.args))
	end
	now = stop
end
local failed = 0
local function check(label, ok) print((ok and "ok   " or "BLAD ") .. label) if not ok then failed = failed + 1 end end

local player = creature(1, 100, 100, "player")
local id = 10
for x = 102, 110 do for y = 96, 104 do id = id + 1; creature(id, x, y, "monster") end end
pzTiles["107:100"] = true

check("celownik 5, etykieta Rocket Bomb", onCastSpell(player) == true and aims[1].size == 5 and aims[1].key == "Rocket Bomb")
aims[1].callback(player, Position(106, 100, 7))
check("rakieta 1873 i wybuch 1874 razem, przesuniete o 3 kratki", #effects == 2 and effects[1].id == 1873 and effects[2].id == 1874
	and effects[1].x == 109 and effects[1].y == 103 and effects[2].x == 109 and effects[2].y == 103)
check("obrazenia dopiero po uderzeniu", #hits == 0)
run(1000)
local inside, fire = true, true
for _, h in ipairs(hits) do
	local p = h.target.pos
	if math.abs(p.x - 106) > 2 or math.abs(p.y - 100) > 2 or pzTiles[p.x .. ":" .. p.y] then inside = false end
	if h.kind ~= COMBAT_FIREDAMAGE or h.min ~= -15 or h.max ~= -30 or h.at ~= 200 then fire = false end
end
check("24 potwory w 5x5 (bez tego w PZ), nikt spoza", #hits == 24 and inside)
check("ogien, 1.5 formuly, 200 ms po rzuceniu", fire)

pzTiles["100:100"] = true
effects = {}
onCastSpell(player); aims[#aims].callback(player, Position(106, 100, 7)); run(1000)
check("z PZ nic nie leci", #effects == 0)
os.exit(failed == 0 and 0 or 1)
