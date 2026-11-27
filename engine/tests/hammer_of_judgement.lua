-- Test czaru Hammer of Judgement na atrapie silnika (celownik, efekt 1993, obszar 9x9, holy po uderzeniu).
-- Uruchamianie z katalogu serwera:  lua5.4 tests/hammer_of_judgement.lua
local events, hits, effects, aims, now = {}, {}, {}, {}, 0
json = {encode = function(v) return v end}
COMBAT_HOLYDAMAGE, CONST_ME_NONE, ORIGIN_SPELL, TILESTATE_PROTECTIONZONE = 3, 0, 1, 1
function addEvent(fn, delay, ...) events[#events + 1] = {fn = fn, at = now + delay, args = {...}} return #events end
local creatures, pzTiles, walls = {}, {}, {}
function Position(x, y, z)
	local p = {x = x, y = y, z = z}
	function p:isSightClear(other) return not walls[other.x .. ":" .. other.y] end
	function p:sendMagicEffect(id) effects[#effects + 1] = {id = id, x = self.x, y = self.y} end
	return p
end
function Tile(p) return {hasFlag = function() return pzTiles[p.x .. ":" .. p.y] == true end} end
local function creature(id, x, y, kind, master)
	local c = {id = id, pos = Position(x, y, 7)}
	function c:getId() return id end
	function c:getPosition() return self.pos end
	function c:getHealth() return 100 end
	function c:isPlayer() return kind == "player" end
	function c:isMonster() return kind == "monster" end
	function c:getMaster() return master end
	function c:getPlayer() return kind == "player" and self or nil end
	function c:getTile() return Tile(self.pos) end
	creatures[id] = c
	return c
end
function Player(id) local c = creatures[id] return c and c:isPlayer() and c or nil end
Game = {getSpectators = function(p, multi, onlyPlayers, rx)
	local list = {}
	for _, c in pairs(creatures) do
		if math.abs(c.pos.x - p.x) <= rx + 2 and math.abs(c.pos.y - p.y) <= rx + 2 then list[#list + 1] = c end
	end
	return list
end}
function doTargetCombat(cid, target, kind, minimum, maximum, effect, origin, a, b, c, hide)
	hits[target.id] = {kind = kind, min = minimum, max = maximum, hide = hide}
end
SPELL_DAMAGE = {values = function(player, stat, element) assert(element == "holy") return -10, -20 end}
GROUND_FX = {requestAim = function(player, key, size, callback) aims[#aims + 1] = {key = key, size = size, callback = callback} end}
dofile("data/lib/core/profession_spells.lua")
dofile("data/spells/scripts/attack/hammer_of_judgement.lua")

local function run(ms)
	now = now + ms
	for id, e in pairs(events) do
		if e.at <= now then events[id] = nil; e.fn(table.unpack(e.args)) end
	end
end
local failed = 0
local function check(label, ok) print((ok and "ok   " or "BLAD ") .. label) if not ok then failed = failed + 1 end end
local function count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end

local player = creature(1, 100, 100, "player")
creature(2, 106, 100, "monster")              -- srodek
creature(3, 102, 96, "monster")               -- rog (-4, -4)
creature(4, 110, 104, "monster")              -- rog (+4, +4)
creature(5, 111, 100, "monster")              -- +5: poza obszarem
creature(6, 101, 100, "monster")              -- -5: poza obszarem
creature(7, 107, 101, "monster", player)      -- przywolanie gracza
creature(8, 105, 101, "player")               -- inny gracz
creature(9, 104, 102, "monster"); walls["104:102"] = true   -- za sciana
creature(10, 108, 98, "monster"); pzTiles["108:98"] = true  -- w strefie ochronnej

check("rzucenie prosi o celownik 9", onCastSpell(player) == true and #aims == 1 and aims[1].size == 9 and aims[1].key == "Hammer of Judgement")
aims[1].callback(player, Position(106, 100, 7))
check("mlot 1993 z kotwica +2", #effects == 1 and effects[1].id == 1993 and effects[1].x == 108 and effects[1].y == 102)
run(400)
check("przed uderzeniem bez obrazen", count(hits) == 0)
run(100)
check("trafione 3 potwory w 9x9", count(hits) == 3 and hits[2] and hits[3] and hits[4])
check("holy x1.5", hits[2].kind == COMBAT_HOLYDAMAGE and hits[2].min == -15 and hits[2].max == -30 and hits[2].hide == false)
pzTiles["100:100"] = true
onCastSpell(player); aims[2].callback(player, Position(106, 100, 7))
check("z PZ mlot nie spada", #effects == 1)
os.exit(failed == 0 and 0 or 1)
