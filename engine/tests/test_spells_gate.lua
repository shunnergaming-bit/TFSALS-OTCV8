-- Czary testowe tylko dla kont testowych i GM (lib/core/test_spells.lua, audyt 07-01).
--   cd ~/tfs1098/server && lua5.4 tests/test_spells_gate.lua

local passed, failed = 0, 0
local function check(label, condition)
	if condition then
		passed = passed + 1
	else
		failed = failed + 1
		print("BLAD: " .. label)
	end
end

MESSAGE_STATUS_SMALL = 1
dofile("data/lib/core/test_spells.lua")

local function spellOf(id)
	return {id = function() return id end, name = function() return "spell " .. id end}
end

local function playerOf(accountId, access)
	local player = {messages = {}}
	function player:getGroup() return {getAccess = function() return access end} end
	function player:getAccountId() return accountId end
	function player:sendTextMessage(kind, text) self.messages[#self.messages + 1] = text end
	return player
end

-- kazdy spellid z listy musi byc w spells.xml jako wlaczony czar bez wokacji
local xml = assert(io.open("data/spells/spells.xml")):read("a")
xml = xml:gsub("<!%-%-.-%-%->", "")
local count = 0
for id, name in pairs(TEST_SPELLS.spells) do
	count = count + 1
	local entry = xml:match('<instant[^>]-spellid="' .. id .. '"[^>]->')
	check("spellid " .. id .. " (" .. name .. ") jest w spells.xml", entry ~= nil)
	check("spellid " .. id .. " ma nazwe z listy", entry ~= nil and entry:find('name="' .. name .. '"', 1, true) ~= nil)
end
check("lista ma 12 czarow", count == 12)

-- czar spoza listy: wolno kazdemu, bez komunikatu
local stranger = playerOf(7, false)
check("zwykly czar przechodzi u obcego gracza", TEST_SPELLS.mayCast(stranger, spellOf(10101)) == true)
check("zwykly czar nie daje komunikatu", #stranger.messages == 0)
check("brak czaru (nil) nie blokuje", TEST_SPELLS.mayCast(stranger, nil) == true)

-- czar testowy: obcy gracz dostaje odmowe i komunikat
for id in pairs(TEST_SPELLS.spells) do
	local other = playerOf(7, false)
	check("obcy gracz nie rzuci czaru " .. id, TEST_SPELLS.mayCast(other, spellOf(id)) == false)
	check("odmowa czaru " .. id .. " ma komunikat", other.messages[1] == TEST_SPELLS.message)
end

-- konto testowe i konto z dostepem: wolno
local tester = playerOf(3, false)
check("konto testowe rzuca level up", TEST_SPELLS.mayCast(tester, spellOf(201)) == true)
check("konto testowe nie dostaje komunikatu", #tester.messages == 0)
local gm = playerOf(1, true)
check("konto z dostepem rzuca smoke bomb test", TEST_SPELLS.mayCast(gm, spellOf(206)) == true)

-- hak w Player:onSpellCheck jest wpiety i lib jest wczytywany
local hook = assert(io.open("data/events/scripts/player.lua")):read("a")
check("Player:onSpellCheck wola TEST_SPELLS.mayCast", hook:find("TEST_SPELLS.mayCast(self, spell)", 1, true) ~= nil)
local core = assert(io.open("data/lib/core/core.lua")):read("a")
check("core.lua wczytuje test_spells.lua", core:find("dofile('data/lib/core/test_spells.lua')", 1, true) ~= nil)

print(string.format("test_spells_gate: %d sprawdzen, %d bledow", passed, failed))
os.exit(failed == 0 and 0 or 1)
