-- Dispatcher opcodow (creaturescripts/scripts/extended_opcode.lua) - poprawki po audycie 26.11.2026:
--   03-03  brak jednego modulu nie wywraca galezi stojacych za nim,
--   03-04  limity czestosci akcji zmieniajacych stan (inspekcja, okno Character, Fate, drzewka, pety),
--   03-05  strona listy marketu ma wlasny kubelek,
--   03-06  inspekcja Fate nie pokazuje niewydanych punktow celu,
--   04-03  paczki opisu drzewka Fate ida z pamieci podrecznej i sa takie same jak kodowane od zera.
-- Uruchomienie: cd server && lua5.4 tests/extended_opcode.lua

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
local function same(a, b)
	if type(a) ~= type(b) then return false end
	if type(a) ~= "table" then return a == b end
	for k, v in pairs(a) do
		if not same(v, b[k]) then return false end
	end
	for k in pairs(b) do
		if a[k] == nil then return false end
	end
	return true
end

-- ---------------------------------------------------------------- atrapy
json = dofile("data/lib/compat/json.lua") or json
local encodeCalls = 0
local realEncode = json.encode
json.encode = function(...)
	encodeCalls = encodeCalls + 1
	return realEncode(...)
end

local clock = 5000000
os.mtime = function() return clock end
local events = {}
function addEvent(fn, delay, ...)
	events[#events + 1] = {fn = fn, at = clock + delay, args = {...}}
	return #events
end
local function advance(ms)
	local target = clock + ms
	while true do
		local best
		for _, e in ipairs(events) do
			if not e.done and e.at <= target and (not best or e.at < best.at) then best = e end
		end
		if not best then break end
		clock = best.at
		best.done = true
		best.fn(table.unpack(best.args))
	end
	clock = target
end

function Position(x, y, z) return {x = x, y = y, z = z} end
for index, name in ipairs({"WEAPON_SWORD", "WEAPON_CLUB", "WEAPON_AXE", "WEAPON_DISTANCE", "WEAPON_SHIELD",
	"WEAPON_WAND", "WEAPON_AMMO", "SLOTP_HEAD", "SLOTP_ARMOR", "SLOTP_LEGS", "SLOTP_BELT", "SLOTP_FEET",
	"SLOTP_NECKLACE", "SLOTP_RING", "SLOTP_POTION", "SLOTP_AMMO", "SPECIALSKILL_CRITICALHITCHANCE",
	"SPECIALSKILL_CRITICALHITAMOUNT", "SPECIALSKILL_LIFELEECHCHANCE", "SPECIALSKILL_LIFELEECHAMOUNT",
	"SPECIALSKILL_MANALEECHCHANCE", "SPECIALSKILL_MANALEECHAMOUNT", "MESSAGE_INFO_DESCR",
	"MESSAGE_EVENT_ADVANCE", "TILESTATE_PROTECTIONZONE"}) do
	_G[name] = index
end
configKeys = {MARKET_OFFER_DURATION = 1}
configManager = {getNumber = function() return 2592000 end}
local queries = 0
db = {storeQuery = function() queries = queries + 1 return nil end}
result = {}

-- moduly, do ktorych dispatcher sie odwoluje
local handled = {}
local function module(name, opcode)
	local m = {opcode = opcode}
	function m.handleOpcode(player, buffer) handled[name] = (handled[name] or 0) + 1 end
	_G[name] = m
	return m
end
module("SKILL_POINTS", 60).stats = {[1] = "strength"}
module("SCRAP", 63)
module("DUNGEON", 68)
module("PLAYER_TITLES", 69)
module("SPELL_TREE", 71)
module("RUNE_EFFECTS", 72)
module("GROUND_FX", 73)
module("POTIONS", 74)
module("PETS", 76)
module("GAME_SHOP", 201)
CASTING = {opcode = 66, mount = function() handled.mount = (handled.mount or 0) + 1 end,
	getSpellName = function() return nil end, interrupt = function() end}

-- drzewko Fate: 700 wezlow z roznymi polami, czesc "talent"
local tree = {}
for i = 1, 700 do
	tree[i] = {id = i, x = i * 3, y = -i, name = "Node " .. i, info = string.rep("Bonus text ", 1 + i % 7),
		stats = i % 3 == 0 and {strength = i % 5} or nil, mods = i % 4 == 0 and {armor = 2, evasion = i} or nil,
		effects = i % 50 == 0 and {{name = "A"}, {name = "B"}} or nil, cost = i % 9 == 0 and 2 or nil,
		kind = i % 10 == 0 and "notable" or nil, pool = i > 600 and "talent" or "passive",
		requires = i > 1 and {i - 1} or nil, neighbors = {i + 1}, sector = i % 6}
end
CREED = {poolOrder = {"passive", "talent"}, pools = {passive = {title = "Passive Points"}, talent = {title = "Talent Points"}},
	nodeStorageBase = 40000, allowSelfReset = true}
function CREED.getTree(player) return player.tree end
function CREED.poolOf(node) return node.pool or "passive" end

local players = {}
Player = setmetatable({}, {__call = function(_, id) return players[id] end})
Player.__index = Player
local function newPlayer(id)
	local p = setmetatable({id = id, sent = {}, cancels = {}, states = 0, spent = 0, tree = tree,
		owned = {[1] = true, [2] = true}, points = {passive = 7, talent = 3}}, Player)
	players[id] = p
	return p
end
function Player:getId() return self.id end
function Player:getGuid() return self.id end
function Player:sendExtendedOpcode(opcode, buffer) self.sent[#self.sent + 1] = {opcode = opcode, buffer = buffer} end
function Player:sendCancelMessage(text) self.cancels[#self.cancels + 1] = text end
function Player:sendTextMessage() end
function Player:getVocation() return {getName = function() return "Warrior" end} end
function Player:getCreedPoints(pool) return self.points[pool] end
function Player:hasCreedNode(node) return self.owned[node.id] == true end
function Player:canReachCreedNode(_, node) return node.id == 3 end
function Player:getStorageValue() return -1 end
function Player:sendSkillPointsState() self.states = self.states + 1 end
function Player:spendSkillPoints() self.spent = self.spent + 1 return 1 end
function Player:buyCreedNode() self.bought = (self.bought or 0) + 1 return true end
function Player:canSee() return true end
function Player:canSeeCreature() return true end
function Player:getPosition() return Position(100, 100, 7) end
function Player:getSkillPointsState() return {stats = {}, points = 5, canReset = true} end
function Player:getSpeed() return 220 end
function Player:getSpecialSkill() return 0 end
function Player:getSlotItem() return nil end

assert(loadfile("data/creaturescripts/scripts/extended_opcode.lua"))()
check(type(onExtendedOpcode) == "function", "dispatcher wczytany")

local function decoded(p, opcode)
	local list = {}
	for _, packet in ipairs(p.sent) do
		if packet.opcode == opcode then
			local ok, data = pcall(json.decode, packet.buffer)
			check(ok and type(data) == "table", "pakiet jest poprawnym JSON-em")
			list[#list + 1] = data
		end
	end
	return list
end

-- ---------------------------------------------------------------- 04-03: paczki drzewka
-- wzorzec: dawny algorytm (kodowanie od zera, paczka = json.encode({t = "nodes", nodes = ...}))
local function referenceChunks(nodes, inspection)
	local list, chunk, bytes = {}, {}, 0
	local function payloadOf(node)
		return {id = node.id, x = node.x, y = node.y, name = node.name, info = node.info, stats = node.stats,
			special = node.special, mods = node.mods, effects = node.effects, cost = node.cost or 1,
			kind = node.kind or (node.subclass and "gate" or "small"), pool = CREED.poolOf(node), icon = node.icon,
			requires = node.requires, neighbors = node.neighbors, sector = node.sector,
			ringLevel = node.ringLevel, ringPrevious = node.ringPrevious}
	end
	local function flush()
		if #chunk == 0 then return end
		local data = {t = "nodes", nodes = chunk}
		if inspection then data.inspectTarget, data.inspectSerial = inspection.target, inspection.serial end
		list[#list + 1] = json.decode(realEncode(data))
		chunk, bytes = {}, 0
	end
	for _, node in ipairs(nodes) do
		local payload = payloadOf(node)
		local size = #realEncode(payload) + 1
		if bytes + size > 5000 then flush() end
		chunk[#chunk + 1] = payload
		bytes = bytes + size
	end
	flush()
	return list
end
local function nodesPackets(list)
	local out = {}
	for _, data in ipairs(list) do
		if data.t == "nodes" then out[#out + 1] = data end
	end
	return out
end

local alice = newPlayer(1)
encodeCalls = 0
alice:sendCreedState()
local firstCalls = encodeCalls
local own = decoded(alice, 62)
eq(own[1].t, "begin", "drzewko: zaczyna sie od begin")
eq(own[1].count, 700, "drzewko: begin podaje liczbe wezlow")
local ownNodes = nodesPackets(own)
local reference = referenceChunks(tree)
check(#ownNodes > 5, "drzewko: kilka paczek nodes (" .. #ownNodes .. ")")
eq(#ownNodes, #reference, "drzewko: tyle samo paczek, co przy kodowaniu od zera")
check(same(ownNodes, reference), "drzewko: tresc paczek identyczna z kodowaniem od zera")
for _, packet in ipairs(alice.sent) do
	check(#packet.buffer <= 8192, "drzewko: kazda wiadomosc miesci sie w limicie 8192 B")
end
local sawDone, sawState = false, false
for _, data in ipairs(own) do
	if data.t == "done" then sawDone = data.count == 700 end
	if data.t == "state" then sawState = true end
end
check(sawDone and sawState, "drzewko: done i state po paczkach")

alice.sent = {}
encodeCalls = 0
alice:sendCreedState()
check(encodeCalls < 10, "drzewko: drugie otwarcie nie koduje wezlow od nowa (" .. encodeCalls .. " wywolan, pierwsze " .. firstCalls .. ")")
check(same(nodesPackets(decoded(alice, 62)), reference), "drzewko: paczki z pamieci podrecznej takie same")

-- inspekcja: tylko pula passive, kazda paczka z numerami inspekcji, punkty celu ukryte (03-06)
local bob = newPlayer(2)
alice.sent, bob.sent = {}, {}
alice:sendCreedState(bob, {target = 1, serial = 77})
eq(#alice.sent, 0, "inspekcja: nic nie idzie do celu")
local inspected = decoded(bob, 62)
local passive = {}
for _, node in ipairs(tree) do
	if node.pool == "passive" then passive[#passive + 1] = node end
end
check(same(nodesPackets(inspected), referenceChunks(passive, {target = 1, serial = 77})),
	"inspekcja: paczki passive z inspectTarget/inspectSerial identyczne z kodowaniem od zera")
for _, data in ipairs(inspected) do
	check(data.inspectTarget == 1 and data.inspectSerial == 77, "inspekcja: kazda wiadomosc niesie numer inspekcji")
	if data.t == "state" then
		eq(data.pools[1].points, 0, "inspekcja: niewydane punkty passive ukryte")
		eq(data.pools[2].points, 0, "inspekcja: niewydane punkty talent ukryte")
		eq(#data.owned, 2, "inspekcja: kupione wezly widoczne")
	end
end
alice.sent = {}
alice:sendCreedUpdate()
local state = decoded(alice, 62)[1]
eq(state.pools[1].points, 7, "wlasne okno: punkty passive widoczne")
eq(state.pools[2].points, 3, "wlasne okno: punkty talent widoczne")
-- duze numery inspekcji nie psuja doklejanego JSON-u
bob.sent = {}
alice:sendCreedState(bob, {target = 4294967295, serial = 2147483647})
for _, data in ipairs(decoded(bob, 62)) do
	check(data.inspectTarget == 4294967295 and data.inspectSerial == 2147483647, "inspekcja: skrajne numery zapisane dokladnie")
end

-- ---------------------------------------------------------------- 03-04: limity
local function send(p, opcode, data)
	onExtendedOpcode(p, opcode, type(data) == "string" and data or realEncode(data))
end
local carol = newPlayer(3)
for _ = 1, 30 do send(carol, 60, {action = "spend", stat = 1}) end
eq(carol.spent, 20, "okno Character: seria 20 akcji przechodzi, reszta czeka")
eq(carol.states, 20, "okno Character: stan tylko dla obsluzonych")
advance(1000)
for _ = 1, 30 do send(carol, 60, {action = "spend", stat = 1}) end
eq(carol.spent, 25, "okno Character: 5 zetonow na sekunde")

local dave = newPlayer(4)
for i = 1, 8 do send(dave, 60, {action = "inspect", target = 1, serial = i}) end
local replies = decoded(dave, 60)
eq(#replies, 8, "inspekcja Info: kazda prosba dostaje odpowiedz")
local full, refused = 0, 0
for _, data in ipairs(replies) do
	if data.error then refused = refused + 1 else full = full + 1 end
end
eq(full, 5, "inspekcja Info: seria 5 pelnych odpowiedzi")
eq(refused, 3, "inspekcja Info: reszta to odmowa z tym samym numerem")
check(dave.cancels[1] == "You are inspecting too fast. Please wait a moment.", "inspekcja Info: komunikat odmowy")
eq(dave.states, 0, "inspekcja Info nie zuzywa kubelka okna Character")
send(dave, 60, {action = "spend", stat = 1})
eq(dave.spent, 1, "inspekcja Info i okno Character maja osobne kubelki")

local erin = newPlayer(5)
for _ = 1, 30 do send(erin, 62, {action = "buy", node = 3}) end
eq(erin.bought, 20, "Fate: seria 20 akcji")
for _ = 1, 30 do send(erin, 71, {action = "add", node = 1}) end
eq(handled.SPELL_TREE, 20, "drzewka czarow: seria 20 akcji")
for _ = 1, 30 do send(erin, 76, {action = "list"}) end
eq(handled.PETS, 20, "pety: seria 20 akcji")
local frank = newPlayer(6)
send(frank, 71, {action = "get"})
eq(handled.SPELL_TREE, 21, "limit liczony osobno dla kazdego gracza")
forgetRequestLimits(erin)
send(erin, 71, {action = "get"})
eq(handled.SPELL_TREE, 22, "wylogowanie czysci kubelki gracza")

-- ---------------------------------------------------------------- 03-05: lista marketu
local gina = newPlayer(7)
queries = 0
for i = 1, 6 do send(gina, 61, {action = "marketList", key = "k" .. i, kind = "own"}) end
eq(queries, 4, "lista marketu: seria 4 stron od razu")
local doneCount = 0
for _, data in ipairs(decoded(gina, 61)) do
	if data.done then doneCount = doneCount + 1 end
end
eq(doneCount, 4, "lista marketu: kazda obsluzona strona konczy sie done")
advance(1100)
eq(queries, 5, "lista marketu: odlozona strona wraca po odnowieniu kubelka (jedna, ostatnia wygrywa)")
local last = decoded(gina, 61)
eq(last[#last].key, "k6", "lista marketu: odlozona zostala ostatnia prosba")
queries = 0
for i = 1, 45 do send(gina, 61, {action = "market", key = "m" .. i, timestamp = 1795000000, counter = i}) end
eq(queries, 40, "dymki ofert marketu maja nadal wlasny kubelek 40 - strony list go nie zuzywaja")

-- ---------------------------------------------------------------- 03-03: brak modulu
local harry = newPlayer(8)
local savedDungeon, savedScrap, savedSkill = DUNGEON, SCRAP, SKILL_POINTS
DUNGEON, SCRAP, SKILL_POINTS = nil, nil, nil
handled = {}
local ok, err = pcall(send, harry, 69, {ids = {1}})
check(ok, "brak DUNGEON/SCRAP/SKILL_POINTS: opcode tytulow nie wywraca dispatchera (" .. tostring(err) .. ")")
eq(handled.PLAYER_TITLES, 1, "brak modulow: tytuly obsluzone")
ok = pcall(send, harry, 74, {action = "init"})
check(ok and handled.POTIONS == 1, "brak modulow: mikstury obsluzone")
ok = pcall(send, harry, 201, {action = "open"})
check(ok and handled.GAME_SHOP == 1, "brak modulow: sklep obsluzony")
ok = pcall(send, harry, 68, {action = "x"})
check(ok and handled.DUNGEON == nil, "brak modulu: jego wlasny opcode jest po prostu pomijany")
ok = pcall(send, harry, 60, {action = "refresh"})
check(ok, "brak SKILL_POINTS: opcode 60 pomijany bez bledu")
DUNGEON, SCRAP, SKILL_POINTS = savedDungeon, savedScrap, savedSkill
local savedCasting = CASTING
CASTING = nil
ok = pcall(send, harry, 66, {action = "mount"})
check(ok, "brak CASTING: opcode 66 pomijany bez bledu")
CASTING = savedCasting
send(harry, 66, {action = "mount"})
eq(handled.mount, 1, "opcode 66 dalej prowadzi do CASTING.mount")
send(harry, 68, {action = "x"})
eq(handled.DUNGEON, 1, "po powrocie modulu jego opcode dziala")

print(string.format("extended_opcode: %d sprawdzen, %d bledow", checks, failures))
if failures > 0 then
	os.exit(1)
end
