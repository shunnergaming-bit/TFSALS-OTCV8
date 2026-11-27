-- Celownik czarow (lib/core/groundfx.lua), audyt 26.11.2026 (07-05, 08-03, 09-05, 09-07, 10-04):
-- czar rzucony poza strefa ochronna nie moze zostac wycelowany z jej wnetrza; czar rzucony w strefie
-- (nieagresywny - silnik innych tam nie wpuszcza) celuje sie jak dotad.
-- Uruchomienie: cd server && lua5.4 tests/groundfx_aim.lua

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

json = dofile("data/lib/compat/json.lua") or json
TILESTATE_PROTECTIONZONE, CONST_PROP_BLOCKSOLID = 1, 2
local now = 1795000000
local realTime = os.time
os.time = function(t) if t then return realTime(t) end return now end

local pz = {} -- "x:y" -> true
function Position(x, y, z)
	return {x = x, y = y, z = z, isSightClear = function() return true end}
end
function Tile(position)
	return {
		getGround = function() return true end,
		hasProperty = function() return false end,
		hasFlag = function(_, flag) return flag == TILESTATE_PROTECTIONZONE and pz[position.x .. ":" .. position.y] == true end,
	}
end
Game = {getSpectators = function() return {} end}

local function newPlayer(id, x, y)
	local p = {id = id, x = x, y = y, z = 7, sent = {}, cancels = {}}
	function p:getId() return self.id end
	function p:getPosition() return Position(self.x, self.y, self.z) end
	function p:getTile() return Tile(self:getPosition()) end
	function p:sendExtendedOpcode(opcode, buffer) self.sent[#self.sent + 1] = json.decode(buffer) end
	function p:sendCancelMessage(text) self.cancels[#self.cancels + 1] = text end
	return p
end

dofile("data/lib/core/groundfx.lua")
check(type(GROUND_FX.requestAim) == "function" and type(GROUND_FX.handleOpcode) == "function", "modul wczytany")

for x = 90, 95 do pz[x .. ":100"] = true end -- swiatynia: kratki 90..95

local function click(player, key, x, y)
	GROUND_FX.handleOpcode(player, json.encode({a = "aim", s = key, x = x, y = y, z = 7}))
end

-- ---------------------------------------------------------------- 1. zwykly przypadek: poza strefa
local hero = newPlayer(1, 100, 100)
local fired = {}
GROUND_FX.requestAim(hero, "Earthquake", 3, function(caster, position) fired[#fired + 1] = position end)
eq(hero.sent[1].a, "aim", "prosba o celownik wyslana")
click(hero, "Earthquake", 103, 100)
eq(#fired, 1, "poza strefa: klikniecie uruchamia czar")
eq(fired[1].x, 103, "poza strefa: pozycja przekazana")
eq(#hero.cancels, 0, "poza strefa: bez odmowy")

-- ---------------------------------------------------------------- 2. rzucone poza strefa, klikniete ze strefy
fired = {}
GROUND_FX.requestAim(hero, "Earthquake", 3, function(caster, position) fired[#fired + 1] = position end)
hero.x = 95 -- wszedl do swiatyni
click(hero, "Earthquake", 99, 100)
eq(#fired, 0, "wejscie do strefy: klikniecie nie uruchamia czaru")
eq(hero.cancels[1], "This action is not permitted in a protection zone.", "wejscie do strefy: komunikat")
eq(GROUND_FX.pendingAim[hero.id], nil, "wejscie do strefy: celowanie zakonczone")
click(hero, "Earthquake", 99, 100)
eq(#fired, 0, "wejscie do strefy: powtorne klikniecie tez nic nie robi")

-- ---------------------------------------------------------------- 3. rzucone w strefie (czar nieagresywny)
fired, hero.cancels = {}, {}
GROUND_FX.requestAim(hero, "Healing Totem", 1, function(caster, position) fired[#fired + 1] = position end)
click(hero, "Healing Totem", 94, 100)
eq(#fired, 1, "rzucone w strefie: celowanie w strefie dziala jak dotad")
eq(#hero.cancels, 0, "rzucone w strefie: bez odmowy")
fired = {}
GROUND_FX.requestAim(hero, "Healing Totem", 1, function(caster, position) fired[#fired + 1] = position end)
hero.x = 100 -- wyszedl ze strefy
click(hero, "Healing Totem", 101, 100)
eq(#fired, 1, "rzucone w strefie, klikniete poza nia: dziala")

-- ---------------------------------------------------------------- 4. dotychczasowe odmowy bez zmian
fired, hero.cancels = {}, {}
GROUND_FX.requestAim(hero, "Earthquake", 3, function(caster, position) fired[#fired + 1] = position end)
click(hero, "Earthquake", 120, 100)
eq(#fired, 0, "za daleko: odmowa")
eq(hero.cancels[1], "That spot is too far away.", "za daleko: komunikat")
GROUND_FX.requestAim(hero, "Earthquake", 3, function(caster, position) fired[#fired + 1] = position end)
now = now + 13
click(hero, "Earthquake", 101, 100)
eq(#fired, 0, "po czasie: celowanie wygasa")

print(string.format("groundfx_aim: %d sprawdzen, %d bledow", checks, failures))
if failures > 0 then
	os.exit(1)
end
