-- Test czaru Toxic Arrow (testowy) na atrapie silnika: celownik 8x8, lucznicy, liczba strzal wg poziomu.
-- Uruchamianie z katalogu serwera:  lua5.4 tests/toxic_arrow_test.lua
local events, hits, effects, aims, now = {}, {}, {}, {}, 0
json = {encode = function(v) return v end}
COMBAT_EARTHDAMAGE, CONST_ME_NONE, ORIGIN_SPELL, TILESTATE_PROTECTIONZONE, CONST_PROP_BLOCKSOLID = 2, 0, 1, 1, 1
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
SPELL_DAMAGE = {values = function(player, stat, element) assert(element == "earth") return -10, -20 end}
GROUND_FX = {requestAim = function(player, key, size, callback) aims[#aims + 1] = {key = key, size = size, callback = callback} end}
dofile("data/lib/core/profession_spells.lua")
dofile("data/lib/core/toxic_arrows.lua")
dofile("data/spells/scripts/attack/toxic_arrow_test.lua")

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
local function variant(text) return {getString = function() return text end} end
local function cast(text)
	effects, hits = {}, {}
	onCastSpell(player, variant(text)); aims[#aims].callback(player, Position(106, 100, 7)); run(8000)
	local arrows, archers, launches = {}, 0, 0
	for _, e in ipairs(effects) do
		if e.id == 978 then arrows[#arrows + 1] = e elseif e.id == 979 then launches = launches + 1 elseif e.id == 974 then archers = archers + 1 end
	end
	return arrows, archers, launches
end
math.randomseed(7)

-- pusty obszar, poziom 1: 3 strzaly na rozne kratki obszaru, 3 lucznikow twarza na wschod
local arrows, archers, launches = cast("")
check("celownik 8, etykieta Toxic Arrow", aims[1].size == 8 and aims[1].key == "Toxic Arrow")
check("3 lucznikow (974 = wschod) i 3 salwy w gore", archers == 3 and launches == 3)
local inArea, seen, distinct = true, {}, 0
for index, a in ipairs(arrows) do
	local dx, dy = a.x - 1 - 106, a.y - 1 - 100
	if dx < -4 or dx > 3 or dy < -4 or dy > 3 or a.at ~= 700 + (index - 1) * 60 then inArea = false end
	if not seen[a.x .. ":" .. a.y] then seen[a.x .. ":" .. a.y] = true; distinct = distinct + 1 end
end
check("poziom 1: 3 strzaly w obszarze, od 700 ms co 60 ms, rozne kratki", #arrows == 3 and inArea and distinct == 3 and #hits == 0)

-- 5 potworow w obszarze, 1 poza; poziom 1 trafia 3 z nich
for index = 1, 5 do creature(10 + index, 103 + index, 99, "monster") end
creature(30, 112, 100, "monster")
arrows = cast("1")
check("poziom 1: 3 strzaly, 3 trafione potwory", #arrows == 3 and #hits == 3)
local earth = true
for _, h in ipairs(hits) do
	if h.kind ~= COMBAT_EARTHDAMAGE or h.min ~= -10 or h.max ~= -20 or h.target.id == 30 or h.at < 1200 then earth = false end
end
check("earth, pelna formula, 500 ms po starcie strzaly, nie poza obszarem", earth)

-- poziom 10: strzala na kazda dozwolona kratke (64 - sciana - PZ), kazdy potwor w obszarze raz
walls["106:100"] = true; pzTiles["107:100"] = true
arrows = cast("10")
local once, count = true, {}
for _, h in ipairs(hits) do count[h.target.id] = (count[h.target.id] or 0) + 1 end
for index = 1, 5 do if count[10 + index] ~= 1 then once = false end end
check("poziom 10: 62 strzaly, 5 potworow po jednym trafieniu", #arrows == 62 and #hits == 5 and once)
arrows = cast("5")
check("poziom 5: 3 + 4/9 z (62 - 3) = 29 strzal", #arrows == 29)
arrows = cast("99")
check("poziom ponad 10 liczy sie jak 10", #arrows == 62)

RANGER = {points = function() return 10 end}
arrows = cast("")
check("bez parametru poziom z punktow Rangera w 1212", #arrows == 62)
RANGER = nil

pzTiles["100:100"] = true
onCastSpell(player, variant("")); effects = {}; aims[#aims].callback(player, Position(106, 100, 7)); run(3000)
check("z PZ nic nie leci", #effects == 0)
os.exit(failed == 0 and 0 or 1)
