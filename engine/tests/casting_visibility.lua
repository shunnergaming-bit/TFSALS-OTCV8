-- Pasek rzucania (lib/core/casting.lua), audyt 26.11.2026, znalezisko 03-02: pakiet "start" dostaje
-- tylko gracz, ktory rzucajacego widzi (Smoke Bomb / duch GM nie zdradza sie paskiem), sam
-- rzucajacy dostaje go zawsze, a widz, ktory zobaczyl go w trakcie ladowania - przy najblizszym ticku.
-- Uruchomienie: cd server && lua5.4 tests/casting_visibility.lua

local checks, failures = 0, 0
local function check(cond, label)
	checks = checks + 1
	if not cond then
		failures = failures + 1
		print("FAIL: " .. label)
	end
end
local function eq(a, b, label)
	check(a == b, string.format("%s (jest %s, ma byc %s)", label, tostring(a), tostring(b)))
end

-- ---------------------------------------------------------------- atrapy
local clock = 1000000
os.mtime = function() return clock end
MESSAGE_STATUS_SMALL, CONST_ME_POFF = 1, 3
TILESTATE_PROTECTIONZONE = 1
json = {encode = function(t) return t.action .. ":" .. tostring(t.id) end}

local events = {}
function addEvent(fn, delay, ...)
	events[#events + 1] = {fn = fn, at = clock + delay, args = {...}}
	return #events
end
function stopEvent(id)
	if events[id] then events[id].stopped = true end
end
local function advance(ms)
	local target = clock + ms
	while true do
		local best, bestIndex
		for i, e in ipairs(events) do
			if not e.done and not e.stopped and e.at <= target and (not best or e.at < best.at) then
				best, bestIndex = e, i
			end
		end
		if not best then break end
		clock = best.at
		best.done = true
		best.fn(table.unpack(best.args))
	end
	clock = target
end

function Variant(value) return {value = value} end

local players = {}
function Player(id) return players[id] end
local hidden = {} -- [id rzucajacego] = true: niewidoczny dla pozostalych (stealthMode)
local function newPlayer(id)
	local p = {id = id, packets = {}, x = 100, y = 100, z = 7}
	function p:getId() return self.id end
	function p:getPosition()
		return {x = self.x, y = self.y, z = self.z, sendMagicEffect = function() end}
	end
	function p:getHealth() return 100 end
	function p:getMaxMana() return 100 end
	function p:sendExtendedOpcode(opcode, payload) self.packets[#self.packets + 1] = payload end
	function p:sendTextMessage() end
	function p:canSeeCreature(other)
		return other.id == self.id or not hidden[other.id]
	end
	players[id] = p
	return p
end
Game = {}
function Game.getSpectators()
	local list = {}
	for _, p in pairs(players) do list[#list + 1] = p end
	table.sort(list, function(a, b) return a.id < b.id end)
	return list
end

dofile("data/lib/core/casting.lua")

local function count(p, prefix)
	local n = 0
	for _, payload in ipairs(p.packets) do
		if payload:sub(1, #prefix) == prefix then n = n + 1 end
	end
	return n
end

-- ---------------------------------------------------------------- 1. widoczny rzucajacy: pasek dla wszystkich
local caster, watcher = newPlayer(1), newPlayer(2)
local done = 0
check(CASTING.start(caster, {time = 1000, text = "Test"}, nil, function() done = done + 1 return true end), "cast rozpoczety")
eq(count(caster, "start"), 1, "rzucajacy dostaje swoj pasek")
eq(count(watcher, "start"), 1, "widz dostaje pasek widocznego gracza")
advance(1100)
eq(done, 1, "czar wykonany po czasie ladowania")
eq(count(watcher, "finish"), 1, "widz dostaje zakonczenie")
eq(count(watcher, "start"), 1, "pasek nie jest wysylany drugi raz")

-- ---------------------------------------------------------------- 2. ukryty rzucajacy: tylko on sam
caster.packets, watcher.packets = {}, {}
hidden[1] = true
check(CASTING.start(caster, {time = 1000, text = "Test"}, nil, function() done = done + 1 return true end), "ukryty: cast rozpoczety")
eq(count(caster, "start"), 1, "ukryty: rzucajacy dostaje swoj pasek")
eq(#watcher.packets, 0, "ukryty: widz nie dostaje niczego")
advance(500)
eq(#watcher.packets, 0, "ukryty: nic takze przy kolejnych tickach")
advance(600)
eq(done, 2, "ukryty: czar wykonany")
eq(#watcher.packets, 0, "ukryty: widz nie dostaje takze zakonczenia")
eq(count(caster, "finish"), 1, "ukryty: rzucajacy dostaje zakonczenie")

-- ---------------------------------------------------------------- 3. odsloniecie w trakcie ladowania
caster.packets, watcher.packets = {}, {}
check(CASTING.start(caster, {time = 1000, text = "Test"}, nil, function() return true end), "odsloniecie: cast rozpoczety")
eq(#watcher.packets, 0, "odsloniecie: na poczatku nic")
advance(300)
hidden[1] = nil
advance(200)
eq(count(watcher, "start"), 1, "odsloniecie: widz dostaje pasek przy najblizszym ticku")
advance(600)
eq(count(watcher, "finish"), 1, "odsloniecie: i zakonczenie")

-- ---------------------------------------------------------------- 4. ukrycie w trakcie: zakonczenie dochodzi do tych, ktorzy widzieli start
caster.packets, watcher.packets = {}, {}
check(CASTING.start(caster, {time = 1000, text = "Test"}, nil, function() return true end), "ukrycie w trakcie: cast rozpoczety")
eq(count(watcher, "start"), 1, "ukrycie w trakcie: start widoczny")
hidden[1] = true
advance(1100)
eq(count(watcher, "finish"), 1, "ukrycie w trakcie: pasek jest zamykany u widza")

print(string.format("casting_visibility: %d sprawdzen, %d bledow", checks, failures))
if failures > 0 then
	os.exit(1)
end
