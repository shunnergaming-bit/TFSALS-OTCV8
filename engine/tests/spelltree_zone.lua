-- Zmiany w drzewku czarow tylko w strefie ochronnej (SPELL_TREE.handleOpcode, audyt 03-01 i 07-04).
--   cd ~/tfs1098/server && lua5.4 tests/spelltree_zone.lua

local passed, failed = 0, 0
local function check(label, condition)
	if condition then
		passed = passed + 1
	else
		failed = failed + 1
		print("BLAD: " .. label)
	end
end

json = dofile("data/lib/compat/json.lua") or json
TILESTATE_PROTECTIONZONE = 1
dofile("data/lib/core/spelltree.lua")

local function fakePlayer(level, vocationId, inPz)
	local storage, sent = {}, {}
	local player = {
		sent = sent,
		inPz = inPz,
		getLevel = function() return level end,
		getVocation = function() return {getId = function() return vocationId end, getDemotion = function() return nil end} end,
		getStorageValue = function(_, key) return storage[key] or -1 end,
		setStorageValue = function(_, key, value) storage[key] = value end,
		sendExtendedOpcode = function(_, opcode, text) sent[#sent + 1] = json.decode(text) end,
	}
	function player:getTile()
		return {hasFlag = function(_, flag) return self.inPz and flag == TILESTATE_PROTECTIONZONE end}
	end
	return player
end

local function send(player, request)
	SPELL_TREE.handleOpcode(player, json.encode(request))
	return player.sent[#player.sent]
end

local trees = SPELL_TREE.trees[1]
local tree = trees[1]
local first = tree.nodes[1]

-- poza strefa: nic sie nie zmienia, przychodzi stan z komunikatem
local p = fakePlayer(50, 1, false)
local state = send(p, {action = "choose", tree = tree.key})
check("poza PZ: wybor drzewka odrzucony", SPELL_TREE.chosen(p, trees) == nil)
check("poza PZ: komunikat o strefie", state and state.message == SPELL_TREE.zoneMessage)
check("poza PZ: stan dalej bez wybranego drzewka", state and state.chosen == "")

state = send(p, {action = "get"})
check("poza PZ: samo pobranie stanu dziala i nie ma komunikatu", state and state.action == "state" and state.message == "")

-- w strefie: wybor i punkt przechodza
p.inPz = true
state = send(p, {action = "choose", tree = tree.key})
check("w PZ: drzewko wybrane", SPELL_TREE.chosen(p, trees) == tree and state.chosen == tree.key)
state = send(p, {action = "add", node = first.id})
check("w PZ: punkt dodany", SPELL_TREE.points(p, first) == 1)

-- po wyjsciu ze strefy: dodawanie, zdejmowanie i reset stoja
p.inPz = false
state = send(p, {action = "add", node = first.id})
check("poza PZ: drugi punkt odrzucony", SPELL_TREE.points(p, first) == 1 and state.message == SPELL_TREE.zoneMessage)
state = send(p, {action = "remove", node = first.id})
check("poza PZ: zdjecie punktu odrzucone", SPELL_TREE.points(p, first) == 1 and state.message == SPELL_TREE.zoneMessage)
state = send(p, {action = "reset"})
check("poza PZ: reset odrzucony", SPELL_TREE.points(p, first) == 1 and SPELL_TREE.chosen(p, trees) == tree)
check("poza PZ: reset daje komunikat o strefie", state.message == SPELL_TREE.zoneMessage)

-- gracz bez kafla (np. w trakcie teleportu) traktowany jak poza strefa
local q = fakePlayer(50, 1, true)
q.getTile = function() return nil end
send(q, {action = "choose", tree = tree.key})
check("brak kafla: zmiana odrzucona", SPELL_TREE.chosen(q, trees) == nil)

-- nieznana akcja i smieci: bez odpowiedzi, bez bledu
local before = #p.sent
SPELL_TREE.handleOpcode(p, json.encode({action = "explode"}))
SPELL_TREE.handleOpcode(p, "{zly json")
check("nieznana akcja i zly JSON nie daja odpowiedzi", #p.sent == before)

-- w strefie reset dalej dziala
p.inPz = true
send(p, {action = "reset"})
check("w PZ: reset zdejmuje punkty", SPELL_TREE.points(p, first) == 0)

print(string.format("spelltree_zone: %d sprawdzen, %d bledow", passed, failed))
os.exit(failed == 0 and 0 or 1)
