-- Dungeon: powrot po smierci w arenie dopiero po wejsciu do gry (06-01) i czas na lup po bossie (06-02).
--   cd ~/tfs1098/server && lua5.4 tests/dungeon_login.lua

local passed, failed = 0, 0
local function check(label, condition)
	if condition then
		passed = passed + 1
	else
		failed = failed + 1
		print("BLAD: " .. label)
	end
end

-- === atrapa silnika ===
json = dofile("data/lib/compat/json.lua") or json
MESSAGE_EVENT_ADVANCE, CONST_ME_TELEPORT = 1, 11
CONST_SLOT_HEAD, CONST_SLOT_LAST = 1, 10

local positionMeta = {}
positionMeta.__index = positionMeta
positionMeta.__eq = function(a, b) return a.x == b.x and a.y == b.y and a.z == b.z end
function positionMeta:sendMagicEffect() end
function Position(x, y, z) return setmetatable({x = x, y = y, z = z}, positionMeta) end

local events = {}
function addEvent(callback, delay, ...)
	local event = {callback = callback, delay = delay, args = {...}}
	events[#events + 1] = event
	return event
end
function stopEvent(event)
	for index, candidate in ipairs(events) do
		if candidate == event then table.remove(events, index) return end
	end
end
local function runEvents()
	local queue = events
	events = {}
	for _, event in ipairs(queue) do event.callback(table.unpack(event.args)) end
end

local online = {}
function Player(id) return online[id] end
function Monster() return nil end

local function fakePlayer(id, guid)
	local player = {storage = {}, teleports = {}, messages = {}, sent = {}, position = Position(100, 100, 7)}
	function player:getId() return id end
	function player:getGuid() return guid end
	function player:getStorageValue(key) return self.storage[key] or -1 end
	function player:setStorageValue(key, value) self.storage[key] = value end
	function player:getSlotItem() return nil end
	function player:registerEvent() end
	function player:getPosition() return self.position end
	function player:getHealth() return 100 end
	function player:teleportTo(position) self.teleports[#self.teleports + 1] = position; self.position = position; return true end
	function player:sendExtendedOpcode(opcode, text) self.sent[#self.sent + 1] = json.decode(text) end
	function player:sendTextMessage(kind, text) self.messages[#self.messages + 1] = text end
	return player
end

dofile("data/lib/core/dungeon.lua")
local D = DUNGEON

-- === 06-01: logowanie po smierci w arenie ===
local p = fakePlayer(11, 501)
online[11] = p
p:setStorageValue(D.marker, 1)
check("login zwraca true", D.login(p) == true)
check("w samym onLogin nie ma teleportu", #p.teleports == 0)
check("powrot jest zaplanowany z opoznieniem", #events == 1 and events[1].delay == D.loginReturnDelay and D.loginReturnDelay >= 500)
check("addEvent dostaje id gracza, nie obiekt", events[1] and events[1].args[1] == 11)
runEvents()
check("po opoznieniu gracz laduje przy wyjsciu", #p.teleports == 1 and p.teleports[1] == D.exit)
check("udany powrot kasuje znacznik", p:getStorageValue(D.marker) == -1)

-- gracz wylogowal sie, zanim minelo opoznienie: nic sie nie dzieje, znacznik zostaje
local q = fakePlayer(12, 502)
online[12] = q
q:setStorageValue(D.marker, 1)
D.login(q)
online[12] = nil
runEvents()
check("gracza juz nie ma: bez teleportu", #q.teleports == 0)
check("gracza juz nie ma: znacznik zostaje na nastepne logowanie", q:getStorageValue(D.marker) == 1)
online[12] = q
D.login(q)
runEvents()
check("nastepne logowanie doprowadza powrot do konca", #q.teleports == 1 and q:getStorageValue(D.marker) == -1)

-- bez znacznika nic nie jest planowane
local r = fakePlayer(13, 503)
online[13] = r
D.login(r)
check("bez znacznika: zadnego zdarzenia", #events == 0 and #r.teleports == 0)

-- znacznik zdjety w miedzyczasie (np. timer zamknal przebieg): teleportu nie ma
local s = fakePlayer(14, 504)
online[14] = s
s:setStorageValue(D.marker, 1)
D.login(s)
s:setStorageValue(D.marker, -1)
runEvents()
check("znacznik zdjety przed uplywem opoznienia: bez teleportu", #s.teleports == 0)

-- === 06-02: czas na lup po bossie ===
local owner = fakePlayer(21, 601)
online[21] = owner
owner.position = D.spawn
D.run = {guid = 601, playerId = 21, serial = 77, stage = "boss", monster = 9001, inside = true, remaining = 2,
	portals = {}, deadline = os.time() + 600, map = {name = "Aquatic", guardian = "G", boss = "B"},
	data = {difficulty = "Normal", color = "#fff", lines = {}}}
events = {}
check("smierc bossa zwraca true", D.monsterDeath({getId = function() return 9001 end}) == true)
check("etap: complete", D.run and D.run.stage == "complete")
check("przebieg jeszcze trwa (gracz ma czas na lup)", D.run ~= nil and #owner.teleports == 0)
check("zamkniecie zaplanowane po D.completeDelay sekundach", #events == 1 and events[1].delay == D.completeDelay * 1000 and D.completeDelay >= 10)
check("gracz dostaje komunikat z liczba sekund", owner.messages[1] and owner.messages[1]:find(tostring(D.completeDelay), 1, true) ~= nil)
runEvents()
check("po czasie przebieg jest zamkniety", D.run == nil)
check("gracz wraca pod kamien", #owner.teleports == 1 and owner.teleports[1] == D.exit)

-- inny potwor niz boss przebiegu nic nie zmienia
D.run = {guid = 601, playerId = 21, serial = 78, stage = "boss", monster = 9002, inside = true, remaining = 1,
	portals = {}, deadline = os.time() + 600, map = {name = "Aquatic", guardian = "G", boss = "B"},
	data = {difficulty = "Normal", color = "#fff", lines = {}}}
events = {}
D.monsterDeath({getId = function() return 1 end})
check("obcy potwor: etap bez zmian, bez zdarzen", D.run.stage == "boss" and #events == 0)
D.run = nil

print(string.format("dungeon_login: %d sprawdzen, %d bledow", passed, failed))
os.exit(failed == 0 and 0 or 1)
