-- Test misji straznika przejscia (lib/core/wolf_guard.lua + scripts/quests/wolf_guard.lua).
--   cd ~/tfs1098/server && lua5.4 tests/wolf_guard.lua
dofile("data/lib/core/storages.lua")
MESSAGE_EVENT_ADVANCE, MESSAGE_STATUS_SMALL = 1, 2
dofile("data/lib/core/wolf_guard.lua")

local failed = 0
local function check(name, ok) if not ok then failed = failed + 1; print("BLAD " .. name) end end

local function newPlayer(access)
	local p = {storage = {}, messages = {}}
	function p:getStorageValue(key) return self.storage[key] or -1 end
	function p:setStorageValue(key, value) self.storage[key] = value end
	function p:sendTextMessage(_, text) self.messages[#self.messages + 1] = text end
	function p:sendCancelMessage(text) self.cancel = text end
	function p:getGroup() return {getAccess = function() return access == true end} end
	function p:getPlayer() return self end
	function p:teleportTo(position) self.teleported = position end
	return p
end
local function monster(name, master)
	local m = {getName = function() return name end, getMaster = function() return master end}
	m.getMonster = function() return m end
	return m
end
local wolf, rat, tamed = monster("Wolf"), monster("Rat"), monster("Wolf", {})
local notMonster = {getMonster = function() return nil end}

local player = newPlayer()
check("na poczatku nie przechodzi", not WOLF_GUARD.mayPass(player))
WOLF_GUARD.onKill(player, wolf)
check("zabicia przed przyjeciem misji sie nie licza", WOLF_GUARD.kills(player) == 0)
check("przyjecie misji", WOLF_GUARD.start(player) and WOLF_GUARD.state(player) == WOLF_GUARD.STATE_ACTIVE)
check("drugie przyjecie nic nie zmienia", not WOLF_GUARD.start(player))
WOLF_GUARD.onKill(player, rat); WOLF_GUARD.onKill(player, tamed); WOLF_GUARD.onKill(player, notMonster)
check("inny potwor, przywolaniec i gracz sie nie licza", WOLF_GUARD.kills(player) == 0)
for _ = 1, 32 do WOLF_GUARD.onKill(player, wolf) end
check("32 wilki", WOLF_GUARD.kills(player) == 32 and player.messages[#player.messages] == "Wolves slain: 32/33.")
check("za wczesnie na raport", not WOLF_GUARD.complete(player) and not WOLF_GUARD.mayPass(player))
WOLF_GUARD.onKill(player, wolf)
check("33. wilk - komunikat o powrocie", WOLF_GUARD.kills(player) == 33 and player.messages[#player.messages]:find("Report back to Guard Rurik", 1, true))
WOLF_GUARD.onKill(player, wolf)
check("licznik nie rosnie ponad wymagane", WOLF_GUARD.kills(player) == 33)
check("samo zabicie jeszcze nie otwiera przejscia", not WOLF_GUARD.mayPass(player))
check("raport konczy misje", WOLF_GUARD.complete(player) and WOLF_GUARD.isDone(player) and WOLF_GUARD.mayPass(player))
check("drugi raport nic nie robi", not WOLF_GUARD.complete(player))
check("konto z dostepem przechodzi bez misji", WOLF_GUARD.mayPass(newPlayer(true)))

-- revscript: rejestracja haka zabic i kratek, cofanie gracza bez misji
local registered, positions, events = {}, {}, {}
function CreatureEvent(name) local e = {name = name}; function e:register() events[name] = self end; return e end
function MoveEvent()
	local e = {}
	function e:type(kind) self.kind = kind end
	function e:position(p) positions[#positions + 1] = p end
	function e:register() events.gate = self end
	return e
end
function Position(x, y, z) return {x = x, y = y, z = z} end
dofile("data/scripts/quests/wolf_guard.lua")
check("cztery kratki przejscia (trzy rzedy mostu i kratka straznika)", #positions == 4 and positions[1].y == 3140 and positions[2].y == 3141 and positions[3].y == 3142 and positions[4].y == 3139 and positions[1].x == 4063 and positions[4].x == 4063 and positions[1].z == 5)
local fresh = newPlayer()
fresh.registerEvent = function(_, name) registered[#registered + 1] = name end
events.WolfGuardLogin.onLogin(fresh)
check("logowanie rejestruje licznik", registered[1] == "WolfGuardKill")
local from = Position(4063, 3139, 5)
check("bez misji gracz jest cofany", events.gate.onStepIn(fresh, nil, positions[1], from) == false and fresh.teleported == from and fresh.cancel == WOLF_GUARD.blockedMessage)
check("po misji przechodzi", events.gate.onStepIn(player, nil, positions[1], from) == true and player.teleported == nil)
check("potwor na kratce nie jest cofany", events.gate.onStepIn({getPlayer = function() return nil end}, nil, positions[1], from) == true)
WOLF_GUARD.start(fresh)
events.WolfGuardKill.onKill(fresh, wolf)
check("hak zabic liczy wilka", WOLF_GUARD.kills(fresh) == 1)

print(string.format("wolf_guard: %d bledow", failed))
os.exit(failed == 0 and 0 or 1)
