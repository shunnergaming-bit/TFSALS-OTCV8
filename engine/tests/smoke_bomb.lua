-- Test czaru Smoke Bomb na atrapie silnika (efekty w czasie, ukrycie w chmurze 3x3, odkrycie po wyjsciu i na koniec).
-- Uruchamianie z katalogu serwera:  lua5.4 tests/smoke_bomb.lua
local events, effects, now = {}, {}, 0
MESSAGE_STATUS_SMALL = 1
function addEvent(fn, delay, ...) events[#events + 1] = {fn = fn, at = now + delay, args = {...}} return #events end
local creatures = {}
function Position(x, y, z)
	local p = {x = x, y = y, z = z}
	function p:sendMagicEffect(id) effects[#effects + 1] = {id = id, x = self.x, y = self.y, at = now} end
	return p
end
local function creature(id, x, y, kind)
	local c = {id = id, pos = Position(x, y, 7), health = 100, stealth = false, log = {}}
	function c:getId() return id end
	function c:getPosition() return self.pos end
	function c:getHealth() return self.health end
	function c:isPlayer() return kind == "player" end
	function c:isMonster() return kind == "monster" end
	function c:getPlayer() return kind == "player" and self or nil end
	function c:sendTextMessage(_, text) self.log[#self.log + 1] = text end
	if kind == "player" then
		function c:setStealthMode(on) self.stealth = on end
	else
		function c:getTarget() return self.target end
		function c:removeTarget() end
		function c:setTarget(t) self.target = t end
		function c:searchTarget() self.searched = true end
	end
	creatures[id] = c
	return c
end
function Player(id) local c = creatures[id] return c and c:isPlayer() and c or nil end
Game = {getSpectators = function(p, multi, onlyPlayers, rx)
	local list = {}
	for _, c in pairs(creatures) do
		if (not onlyPlayers or c:isPlayer()) and math.abs(c.pos.x - p.x) <= rx and math.abs(c.pos.y - p.y) <= rx then list[#list + 1] = c end
	end
	return list
end}
dofile("data/spells/scripts/support/smoke_bomb_test.lua")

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

local caster = creature(1, 100, 100, "player")
local friend = creature(2, 101, 101, "player")   -- w chmurze
local far = creature(3, 102, 100, "player")      -- 2 kratki: poza chmura
local orc = creature(4, 104, 100, "monster"); orc.target = caster
local rat = creature(5, 104, 101, "monster"); rat.target = far

check("rzucenie", onCastSpell(caster) == true)
check("wybuch 1922 z kotwica +2", #effects == 1 and effects[1].id == 1922 and effects[1].x == 102 and effects[1].y == 102)
check("rzucajacy i gracz obok ukryci od razu", caster.stealth and friend.stealth and not far.stealth)
check("potwor gubi ukrytego, cudzy cel zostaje", orc.target == nil and orc.searched and rat.target == far)
far.pos = Position(101, 100, 7); run(200)
check("kto wejdzie w chmure, znika", far.stealth)
caster.pos = Position(103, 100, 7); run(200)
check("kto wyjdzie, jest widoczny", not caster.stealth and caster.log[#caster.log] == "You are visible again.")
caster.pos = Position(100, 100, 7); run(200)
check("powrot do chmury ukrywa znowu", caster.stealth)
friend.health = 0; run(200)
check("martwy nie jest ukryty", not friend.stealth)
run(12200 - 800 - 100)
check("tuz przed koncem nadal ukryty", caster.stealth)
run(400)
check("po rozwianiu wszyscy widoczni", not caster.stealth and not far.stealth and next(SMOKE_BOMB.hidden) == nil and #SMOKE_BOMB.bombs == 0)
local clouds, fade = 0, nil
for _, e in ipairs(effects) do
	if e.id == 1924 then clouds = clouds + 1 elseif e.id == 1923 then fade = e end
end
check("17 petli chmury 1924 od 300 ms co 700 ms", clouds == 17 and effects[2].id == 1924 and effects[2].at == 300 and effects[3].at == 1000)
check("rozwianie 1923 po 12,2 s", fade and fade.at == 12200 and #effects == 19)
run(3000)
check("po koncu nic nie tyka", next(events) == nil and SMOKE_BOMB.ticking == false)
os.exit(failed == 0 and 0 or 1)
