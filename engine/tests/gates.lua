-- Blokady przejsc a czary przenoszace postac (lib/core/gates.lua, audyt 12-01 i 12-02).
--   cd ~/tfs1098/server && lua5.4 tests/gates.lua

local passed, failed = 0, 0
local function check(label, condition)
	if condition then
		passed = passed + 1
	else
		failed = failed + 1
		print("BLAD: " .. label)
	end
end

dofile("data/lib/core/storages.lua")
dofile("data/lib/core/wolf_guard.lua")
dofile("data/lib/core/gate_guards.lua")

-- atrapa klasy Creature z "silnikowym" teleportTo
local engineCalls = {}
Creature = {}
function Creature.teleportTo(self, position, pushMovement)
	engineCalls[#engineCalls + 1] = {creature = self, position = position, push = pushMovement}
	self.position = position
	return true
end

local function pos(x, y, z) return {x = x, y = y, z = z} end

local function newPlayer(position, access)
	local p = {storage = {}, position = position, cancels = {}}
	function p:getStorageValue(key) return self.storage[key] or -1 end
	function p:setStorageValue(key, value) self.storage[key] = value end
	function p:getGroup() return {getAccess = function() return access == true end} end
	function p:getPlayer() return self end
	function p:getPosition() return self.position end
	function p:sendCancelMessage(text) self.cancels[#self.cancels + 1] = text end
	p.teleportTo = function(self, ...) return Creature.teleportTo(self, ...) end -- dziedziczenie po Creature
	return p
end

dofile("data/lib/core/gates.lua")
local engineTeleport = GATES.rawTeleportTo

-- === zbior kratek ===
local count = 0
for _ in pairs(GATES.tiles) do count = count + 1 end
check("7 pilnowanych kratek: 4 Rurika i 3 Hadwina", count == 7)
for y = 3139, 3142 do check("Rurik pilnuje 4063," .. y, GATES.tiles["4063:" .. y .. ":5"] ~= nil) end
for y = 3264, 3266 do check("Hadwin pilnuje 4102," .. y, GATES.tiles["4102:" .. y .. ":5"] ~= nil) end

-- === Rurik: przeskok przez linie ===
local hero = newPlayer(pos(4062, 3141, 5))
check("Blink przez linie Rurika jest zatrzymany", hero:teleportTo(pos(4065, 3141, 5)) == false)
check("gracz zostaje na miejscu", hero.position.x == 4062 and #engineCalls == 0)
check("gracz dostaje komunikat straznika", hero.cancels[1] == WOLF_GUARD.blockedMessage)
check("skok po skosie przez linie tez", hero:teleportTo(pos(4066, 3139, 5)) == false)
check("skok na sama pilnowana kratke tez", hero:teleportTo(pos(4063, 3140, 5)) == false)
check("ruch po tej samej stronie jest wolny", hero:teleportTo(pos(4059, 3139, 5)) == true and hero.position.x == 4059)
hero.position = pos(4062, 3141, 5)

-- kazda para kratek po dwoch stronach mostu Rurika w zasiegu 7
local leaks = 0
for x1 = 4056, 4062 do for y1 = 3139, 3142 do
	for x2 = 4064, 4070 do for y2 = 3139, 3142 do
		if math.max(x2 - x1, math.abs(y2 - y1)) <= 7 then
			local runner = newPlayer(pos(x1, y1, 5))
			if GATES.blocked(runner, runner.position, pos(x2, y2, 5)) == nil then leaks = leaks + 1 end
			if GATES.blocked(runner, pos(x2, y2, 5), pos(x1, y1, 5)) == nil then leaks = leaks + 1 end
		end
	end end
end end
check("zaden skok przez most Rurika nie przechodzi (w obie strony)", leaks == 0)

-- === Hadwin: wszystkie trzy rzedy ===
leaks = 0
for x1 = 4099, 4101 do for y1 = 3264, 3266 do
	for x2 = 4103, 4106 do for y2 = 3264, 3266 do
		local runner = newPlayer(pos(x1, y1, 5))
		if GATES.blocked(runner, runner.position, pos(x2, y2, 5)) == nil then leaks = leaks + 1 end
		if GATES.blocked(runner, pos(x2, y2, 5), pos(x1, y1, 5)) == nil then leaks = leaks + 1 end
	end end
end end
check("zaden skok przez most Hadwina nie przechodzi (w obie strony)", leaks == 0)

-- === kto moze przejsc ===
local done = newPlayer(pos(4062, 3141, 5))
done:setStorageValue(WOLF_GUARD.storageState, WOLF_GUARD.STATE_DONE)
check("gracz po misji przeskakuje Rurika", done:teleportTo(pos(4065, 3141, 5)) == true and done.position.x == 4065)
local gm = newPlayer(pos(4101, 3265, 5), true)
check("konto z dostepem przeskakuje Hadwina", gm:teleportTo(pos(4104, 3265, 5)) == true)
local opened = newPlayer(pos(4101, 3265, 5))
check("bez zgody Hadwin zatrzymuje", opened:teleportTo(pos(4104, 3265, 5)) == false and opened.cancels[1] == GATE_GUARDS.list["Guard Hadwin"].blockedMessage)
GATE_GUARDS.open(opened, "Guard Hadwin")
check("po otwarciu przejscia przeskok dziala", opened:teleportTo(pos(4104, 3265, 5)) == true)

-- === czego blokada nie rusza ===
local before = #engineCalls
local far = newPlayer(pos(4000, 3141, 5))
check("daleki teleport (swiatynia, /goto) przechodzi", far:teleportTo(pos(4134, 2931, 6)) == true)
far.position = pos(4050, 3141, 5)
check("teleport dalszy niz maxDistance przechodzi", far:teleportTo(pos(4070, 3141, 5)) == true)
local otherFloor = newPlayer(pos(4062, 3141, 6))
check("inne pietro przechodzi", otherFloor:teleportTo(pos(4065, 3141, 6)) == true)
local monster = {position = pos(4062, 3141, 5), getPlayer = function() return nil end, getPosition = function(self) return self.position end}
check("potwor przechodzi", Creature.teleportTo(monster, pos(4065, 3141, 5)) == true)
check("stwor bez getPlayer przechodzi", Creature.teleportTo({position = pos(4062, 3141, 5)}, pos(4065, 3141, 5)) == true)
check("te wywolania doszly do silnika", #engineCalls == before + 5)

-- zejscie z pilnowanej kratki (odeslanie przez straznika) dziala zawsze
local onGate = newPlayer(pos(4063, 3141, 5))
check("odeslanie z kratki blokady dziala", onGate:teleportTo(pos(4062, 3141, 5), true) == true and engineCalls[#engineCalls].push == true)
check("odeslanie na druga strone tez (wraca tam, skad przyszedl)", newPlayer(pos(4063, 3140, 5)):teleportTo(pos(4064, 3140, 5), true) == true)

-- zly argument i blad w sprawdzeniu nie zatrzymuja teleportu
check("pozycja nil idzie do silnika bez sprawdzania", pcall(function() return hero:teleportTo(nil) end))
local broken = newPlayer(pos(4062, 3141, 5))
broken.getPosition = function() error("boom") end
check("blad w sprawdzeniu nie blokuje teleportu", broken:teleportTo(pos(4065, 3141, 5)) == true)

-- /reload global: plik wykonany drugi raz nie owija teleportTo po raz drugi
dofile("data/lib/core/gates.lua")
check("po ponownym wczytaniu oryginal z silnika zostaje ten sam", GATES.rawTeleportTo == engineTeleport)
local reloaded = newPlayer(pos(4062, 3141, 5))
before = #engineCalls
check("po ponownym wczytaniu blokada dalej dziala", reloaded:teleportTo(pos(4065, 3141, 5)) == false and #engineCalls == before)
check("po ponownym wczytaniu wolny ruch idzie do silnika raz", reloaded:teleportTo(pos(4060, 3141, 5)) == true and #engineCalls == before + 1)

print(string.format("gates: %d sprawdzen, %d bledow", passed, failed))
os.exit(failed == 0 and 0 or 1)
