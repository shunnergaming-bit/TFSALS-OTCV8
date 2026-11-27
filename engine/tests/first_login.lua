-- Pierwsze logowanie (creaturescripts/scripts/first_items.lua i login.lua), audyt 26.11.2026,
-- znalezisko 12-05: przedmioty startowe i powitanie nie moga przepasc, gdy gracz rozlaczy sie przed
-- uplywem opoznienia, i nie moga zostac wydane dwa razy.
-- Uruchomienie: cd server && lua5.4 tests/first_login.lua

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
dofile("data/lib/core/storages.lua")
ITEM_BAG = 1987
MESSAGE_EVENT_ADVANCE, MESSAGE_STATUS_DEFAULT = 1, 2
configKeys = {SERVER_NAME = 1}
configManager = {getString = function() return "UROBOROUS" end}
json = {encode = function() return "{}" end}
PETS = nil

local online, events = {}, {}
function Player(id) return online[id] end
function addEvent(fn, delay, ...)
	events[#events + 1] = {fn = fn, delay = delay, args = {...}}
end
local function runEvents()
	local list = events
	events = {}
	for _, e in ipairs(list) do
		e.fn(table.unpack(e.args))
	end
end

local nextId = 0
local function character(lastLogin, storage)
	return {lastLogin = lastLogin, storage = storage or {}, items = {}, bagRefused = false}
end
-- Nowy obiekt gracza przy kazdym logowaniu (jak w silniku: nowe id), dane postaci wspolne.
local function login(data)
	nextId = nextId + 1
	local p = {id = nextId, data = data, sent = {}, windows = 0, opcodes = 0, registered = {}}
	function p:getId() return self.id end
	function p:getLastLoginSaved() return self.data.lastLogin end
	function p:getStorageValue(key)
		local v = self.data.storage[key]
		if v == nil then return -1 end
		return v
	end
	function p:setStorageValue(key, value) self.data.storage[key] = value end
	function p:getSex() return 1 end
	function p:addItem(id, count)
		if id == ITEM_BAG and self.data.bagRefused then
			return nil
		end
		local item = {id = id, inside = {}}
		function item:addItem(inner) self.inside[#self.inside + 1] = inner return {id = inner} end
		self.data.items[#self.data.items + 1] = item
		return item
	end
	function p:sendOutfitWindow() self.windows = self.windows + 1 end
	function p:sendTextMessage(kind, text) self.sent[#self.sent + 1] = text end
	function p:sendExtendedOpcode() self.opcodes = self.opcodes + 1 end
	function p:updateClientExpDisplay() end
	function p:sendScrapState() end
	function p:registerEvent(name) self.registered[#self.registered + 1] = name end
	online[p.id] = p
	return p
end
local function logout(p)
	online[p.id] = nil
	p.data.lastLogin = 1795000000 -- silnik zapisuje date przy wylogowaniu
end

local function load(path)
	local env = setmetatable({}, {__index = _G})
	local chunk = assert(loadfile(path, "t", env))
	chunk()
	return env.onLogin
end
local firstItemsLogin = load("data/creaturescripts/scripts/first_items.lua")
local playerLogin = load("data/creaturescripts/scripts/login.lua")
local PENDING = PlayerStorageKeys.firstLoginPending
check(type(PENDING) == "number", "storages.lua: firstLoginPending zdefiniowany")

-- kolejnosc jak w creaturescripts.xml: PlayerLogin, potem FirstItems
local function fullLogin(data)
	local p = login(data)
	check(playerLogin(p) == true, "login.lua zwraca true")
	check(firstItemsLogin(p) == true, "first_items.lua zwraca true")
	return p
end
local function count(data, id)
	local n = 0
	for _, item in ipairs(data.items) do
		if item.id == id then n = n + 1 end
	end
	return n
end

-- ---------------------------------------------------------------- 1. zwykle pierwsze logowanie
local fresh = character(0)
local p = fullLogin(fresh)
eq(fresh.storage[PENDING], 0, "pierwsze logowanie: znacznik 'do wydania'")
eq(#fresh.items, 0, "onLogin niczego nie wydaje od razu (pakiety przed 0x17)")
eq(p.windows, 0, "onLogin nie otwiera okna outfitu od razu")
eq(#events, 2, "zaplanowane: powitanie i przedmioty")
for _, e in ipairs(events) do
	check(e.delay >= 1000, "opoznienie co najmniej 1000 ms")
end
runEvents()
eq(fresh.storage[PENDING], 1, "po wydaniu znacznik = 1")
eq(#fresh.items, 4, "cztery przedmioty startowe")
eq(count(fresh, ITEM_BAG), 1, "torba wydana")
eq(p.windows, 1, "okno outfitu otwarte raz")
eq(p.opcodes, 1, "tracker otwarty raz")
logout(p)
p = fullLogin(fresh)
eq(#events, 0, "drugie logowanie: nic do wydania")
runEvents()
eq(#fresh.items, 4, "drugie logowanie: przedmioty nie sa dublowane")
eq(p.windows, 0, "drugie logowanie: bez okna outfitu")
logout(p)

-- ---------------------------------------------------------------- 2. rozlaczenie przed uplywem opoznienia
local dropped = character(0)
p = fullLogin(dropped)
logout(p) -- klient zamkniety w pierwszej sekundzie
runEvents()
eq(#dropped.items, 0, "rozlaczony gracz: zdarzenie nic nie robi")
eq(dropped.storage[PENDING], 0, "rozlaczony gracz: znacznik zostaje 'do wydania'")
p = fullLogin(dropped)
eq(#events, 2, "nastepne logowanie: powitanie i przedmioty zaplanowane ponownie")
runEvents()
eq(#dropped.items, 4, "nastepne logowanie: przedmioty wydane")
eq(p.windows, 1, "nastepne logowanie: okno outfitu")
eq(dropped.storage[PENDING], 1, "nastepne logowanie: znacznik = 1")
logout(p)

-- ---------------------------------------------------------------- 3. szybki relog: dwa zdarzenia, jedno wydanie
local quick = character(0)
p = fullLogin(quick)
logout(p)
local p2 = fullLogin(quick)
runEvents() -- zdarzenia obu logowan
eq(#quick.items, 4, "szybki relog: przedmioty wydane dokladnie raz")
logout(p2)

-- ---------------------------------------------------------------- 4. stara postac nie jest ruszana
local old = character(1790000000)
p = fullLogin(old)
eq(old.storage[PENDING], nil, "stara postac: znacznik nie powstaje")
eq(#events, 0, "stara postac: nic nie jest planowane")
logout(p)

-- ---------------------------------------------------------------- 5. torba sie nie zmiescila
local full = character(0)
full.bagRefused = true
p = fullLogin(full)
local ok, err = pcall(runEvents)
check(ok, "brak torby nie wywraca skryptu (" .. tostring(err) .. ")")
eq(count(full, 2674), 1, "jablko wydane bez torby")
eq(full.storage[PENDING], 1, "brak torby: znacznik = 1")

-- ---------------------------------------------------------------- 6. tekst powitania
local texts = {}
do
	local greeted = character(0)
	local g = fullLogin(greeted)
	runEvents()
	texts = g.sent
end
local found = false
for _, text in ipairs(texts) do
	if text == "Your adventure begins here." then found = true end
	check(not text:find("beginnig", 1, true), "tekst bez literowki: " .. text)
end
check(found, "powitanie nowej postaci wyslane")

print(string.format("first_login: %d sprawdzen, %d bledow", checks, failures))
if failures > 0 then
	os.exit(1)
end
