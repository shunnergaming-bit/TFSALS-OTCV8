-- Test czaru Meteor Shower na atrapie silnika (celownik, 8 meteorow w 10x10, wybuch 3x3, ogien).
-- Uruchamianie z katalogu serwera:  lua5.4 tests/meteor_shower.lua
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
dofile("data/lib/core/meteor_shower.lua")
dofile("data/spells/scripts/attack/meteor_shower.lua")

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
-- potwor na kazdej kratce obszaru 10x10 wokol (106, 100) i pas dookola
local id = 10
for x = 106 - 7, 106 + 6 do for y = 100 - 7, 100 + 6 do
	if not (x == 100 and y == 100) then id = id + 1; creature(id, x, y, "monster") end
end end
walls["106:100"] = true; pzTiles["107:100"] = true

math.randomseed(7)
check("rzucenie prosi o celownik 10", onCastSpell(player) == true and #aims == 1 and aims[1].size == 10 and aims[1].key == "Meteor Shower")
aims[1].callback(player, Position(106, 100, 7))
run(5000)

local meteors, blasts = {}, {}
for _, e in ipairs(effects) do
	if e.id == 2289 then meteors[#meteors + 1] = e elseif e.id == 2290 then blasts[#blasts + 1] = e end
end
check("8 meteorow i 8 wybuchow", #meteors == 8 and #blasts == 8 and #effects == 16)
local inArea, spaced, legal, distinct, seen = true, true, true, 0, {}
for index, m in ipairs(meteors) do
	local dx, dy = m.x - 106, m.y - 100
	if dx < -5 or dx > 4 or dy < -5 or dy > 4 then inArea = false end
	if m.at ~= (index - 1) * 200 then spaced = false end
	local key = m.x .. ":" .. m.y
	if walls[key] or pzTiles[key] then legal = false end
	if not seen[key] then seen[key] = true; distinct = distinct + 1 end
	local b = blasts[index]
	if b.x ~= m.x + 1 or b.y ~= m.y + 1 or b.at ~= m.at + 700 then spaced = false end
end
check("meteory w obszarze 10x10 (-5..+4)", inArea)
check("co 200 ms, wybuch 700 ms po starcie, przesuniety o kratke", spaced)
check("nie spadaja na sciane ani w PZ", legal)
check("kratki losowe (rozne)", distinct >= 5)
local near, fire = true, true
for _, h in ipairs(hits) do
	local best = 99
	for _, m in ipairs(meteors) do
		if m.at + 700 == h.at then
			best = math.min(best, math.max(math.abs(h.target.pos.x - m.x), math.abs(h.target.pos.y - m.y)))
		end
	end
	if best > 1 then near = false end
	if h.kind ~= COMBAT_FIREDAMAGE or h.min ~= -10 or h.max ~= -20 then fire = false end
	if pzTiles[h.target.pos.x .. ":" .. h.target.pos.y] then near = false end
end
check("obrazenia tylko w 3x3 wokol upadku, nie w PZ", #hits > 8 and near)
check("ogien, pelna formula", fire)

pzTiles["100:100"] = true
local before = #effects
onCastSpell(player); aims[2].callback(player, Position(106, 100, 7)); run(3000)
check("z PZ deszcz nie spada", #effects == before)
os.exit(failed == 0 and 0 or 1)
