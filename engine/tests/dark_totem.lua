-- Test czaru Dark Totem na atrapie silnika: celownik, wstawanie, totem z atakiem, chowanie.
-- Uruchamianie z katalogu serwera:  lua5.4 tests/dark_totem.lua
local events, hits, effects, aims, now = {}, {}, {}, {}, 0
json = {encode = function(v) return v end}
COMBAT_DEATHDAMAGE, CONST_ME_NONE, ORIGIN_SPELL, TILESTATE_PROTECTIONZONE, CONST_PROP_BLOCKSOLID = 2, 0, 1, 1, 1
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
SPELL_DAMAGE = {values = function(player, stat, element) assert(element == "death") return -10, -20 end}
GROUND_FX = {requestAim = function(player, key, size, callback) aims[#aims + 1] = {key = key, size = size, callback = callback} end}
dofile("data/lib/core/profession_spells.lua")
CONST_ANI_DEATH, CONST_ME_MORTAREA, CONST_ME_POFF, CONST_ME_MAGIC_GREEN = 11, 18, 3, 13
os.mtime = function() return now end
local nextId = 1000
Game.createMonster = function(name, position)
	nextId = nextId + 1
	local m = creature(nextId, position.x, position.y, "totem")
	function m:setMaster(o) self.master = o end
	function m:getMaster() return self.master end
	function m:isMonster() return true end
	function m:rename(n) self.name = n end
	function m:setOutfit(o) self.outfit = o end
	function m:setMaxHealth() end
	function m:addHealth() end
	function m:remove() creatures[self.id] = nil end
	return m
end
dofile("data/lib/core/totems.lua")
dofile("data/lib/core/dark_totem.lua")
dofile("data/spells/scripts/attack/dark_totem.lua")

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

local plainPosition = Position
function Position(...) local p = plainPosition(...); p.sendDistanceEffect = function() end; return p end
local player = creature(1, 100, 100, "player")
function player:getMaxHealth() return 1000 end
function player:sendCancelMessage() end
local enemy = creature(2, 105, 102, "monster")
function enemy:sendDistanceEffect() end
local far = creature(3, 112, 100, "monster")

check("celownik 1, etykieta Dark Totem", onCastSpell(player) == true and aims[1].size == 1 and aims[1].key == "Dark Totem")
aims[1].callback(player, Position(104, 100, 7))
check("wstawanie: efekt 2551 przesuniety o kratke", #effects == 1 and effects[1].id == 2551 and effects[1].x == 105 and effects[1].y == 101)
run(1300)
check("totem jeszcze nie stoi", creatures[1001] == nil)
run(200)
local totem = creatures[1001]
check("po 1.4 s stoi totem na wskazanej kratce z wygladem przedmiotu 60238",
	totem ~= nil and totem.pos.x == 104 and totem.pos.y == 100 and totem.outfit.lookTypeEx == 60238 and totem.name == "Dark Totem")
run(3100)
local death, onlyNear = true, true
for _, h in ipairs(hits) do
	if h.kind ~= COMBAT_DEATHDAMAGE or h.min ~= -6 or h.max ~= -12 then death = false end
	if h.target.id ~= 2 then onlyNear = false end
end
check("co sekunde bije wroga w zasiegu, 0.6 formuly death", #hits == 3 and death and onlyNear)
run(13000)
check("po 15 s totem znika", creatures[1001] == nil)
local last = effects[#effects]
check("chowanie: efekt 2550 przesuniety o kratke", last.id == 2550 and last.x == 105 and last.y == 101)

-- drugi totem zastepuje pierwszy
onCastSpell(player); aims[#aims].callback(player, Position(104, 100, 7)); run(1500)
onCastSpell(player); aims[#aims].callback(player, Position(103, 100, 7)); run(1500)
local standing = 0
for _, c in pairs(creatures) do if c.name == "Dark Totem" then standing = standing + 1 end end
check("limit: jeden totem naraz", standing == 1)
os.exit(failed == 0 and 0 or 1)
