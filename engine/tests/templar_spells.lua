-- Test lib/core/spells_templar.lua na atrapie silnika: wszystkie 36 czarow Templara (Inquisitor,
-- Hierophant, Guardian) razem z prawdziwymi lib/core/profession_spells.lua, totems.lua i auras.lua,
-- oraz spojnosc z blokiem spells.xml, skryptami i drzewkiem (nazwy, spellid = 10000 + id).
--   cd ~/tfs1098/server && lua5.4 tests/templar_spells.lua

local unpack = table.unpack or unpack
local clock = 1000000
os.mtime = function() return clock end

COMBAT_NONE, COMBAT_HEALING, COMBAT_PHYSICALDAMAGE, COMBAT_FIREDAMAGE = 0, 1, 2, 3
COMBAT_ENERGYDAMAGE, COMBAT_EARTHDAMAGE, COMBAT_ICEDAMAGE, COMBAT_HOLYDAMAGE, COMBAT_DEATHDAMAGE = 4, 5, 6, 7, 8
ORIGIN_NONE, ORIGIN_CONDITION, ORIGIN_SPELL, ORIGIN_MELEE, ORIGIN_RANGED = 0, 1, 2, 3, 4
CONDITION_ATTRIBUTES, CONDITION_FIRE, CONDITION_POISON, CONDITION_BLEEDING = 10, 11, 12, 13
CONDITION_PARALYZE, CONDITION_SPELLCOOLDOWN = 14, 15
CONDITIONID_DEFAULT, CONDITIONID_COMBAT = 0, 1
CONDITION_PARAM_SUBID, CONDITION_PARAM_TICKS = 1, 2
CONDITION_PARAM_STAT_MAXMANAPOINTSPERCENT, CONDITION_PARAM_STAT_MAXHITPOINTSPERCENT = 3, 4
MESSAGE_STATUS_SMALL = 1
TILESTATE_PROTECTIONZONE, CONST_PROP_BLOCKSOLID = 1, 1
CONST_ME_NONE, CONST_ME_POFF, CONST_ME_BLOCKHIT, CONST_ME_YELLOW_RINGS, CONST_ME_TELEPORT = 0, 1, 2, 3, 4
CONST_ME_MAGIC_BLUE, CONST_ME_MAGIC_RED, CONST_ME_MAGIC_GREEN, CONST_ME_HOLYDAMAGE = 5, 6, 7, 8
CONST_ME_HOLYAREA, CONST_ME_PURPLEENERGY, CONST_ME_GROUNDSHAKER = 9, 10, 11
CONST_ANI_HOLY, CONST_ANI_SMALLHOLY = 1, 2

-- ---------------------------------------------------------------- zdarzenia (addEvent)
local events = {}
function addEvent(fn, delay, ...)
	events[#events + 1] = {at = clock + (delay or 0), fn = fn, args = {...}}
	return #events
end
function stopEvent(id)
	if events[id] then
		events[id].cancelled = true
	end
end
-- Puszcza zdarzenia po kolei (czas, potem kolejnosc dodania) az do clock + ms.
local function advance(ms)
	local target = clock + ms
	while true do
		local nextIndex, nextEvent
		for i = 1, #events do
			local e = events[i]
			if not e.done and not e.cancelled and e.at <= target and (not nextEvent or e.at < nextEvent.at) then
				nextIndex, nextEvent = i, e
			end
		end
		if not nextEvent then
			break
		end
		nextEvent.done = true
		clock = math.max(clock, nextEvent.at)
		nextEvent.fn(unpack(nextEvent.args))
	end
	clock = target
end

-- ---------------------------------------------------------------- mapa i stwory
local effects, beams = {}, {}
local positionMeta = {}
positionMeta.__index = positionMeta
function Position(x, y, z)
	return setmetatable({x = x, y = y, z = z or 7}, positionMeta)
end
function positionMeta.sendMagicEffect(self, e) effects[#effects + 1] = {x = self.x, y = self.y, e = e} end
function positionMeta.sendDistanceEffect(self, to, e) beams[#beams + 1] = {from = self, to = to, e = e} end
function positionMeta.isSightClear() return true end

local creatures, nextId = {}, 100
local blocked, pz = {}, {}
local function key(x, y) return x .. ":" .. y end

local function creaturesAt(x, y, z)
	local result = {}
	for _, c in pairs(creatures) do
		if c.pos.x == x and c.pos.y == y and c.pos.z == (z or 7) then
			result[#result + 1] = c
		end
	end
	table.sort(result, function(a, b) return a.id < b.id end)
	return result
end

function Tile(pos)
	if blocked[key(pos.x, pos.y)] == "void" then
		return nil
	end
	return {
		getGround = function() return true end,
		hasProperty = function(_, prop) return blocked[key(pos.x, pos.y)] == true end,
		hasFlag = function(_, flag) return pz[key(pos.x, pos.y)] == true end,
		getCreatures = function() return creaturesAt(pos.x, pos.y, pos.z) end,
	}
end

local hits = {}
local function newCreature(kind, x, y, opts)
	opts = opts or {}
	nextId = nextId + 1
	local c = {id = opts.id or nextId, kind = kind, pos = Position(x, y, 7), health = opts.health or 1000,
		maxHealth = opts.maxHealth or 1000, mana = opts.mana or 1000, maxMana = opts.maxMana or 1000,
		conditions = {}, removedConditions = {}, messages = {}, eventList = {}, events = {}, vocation = opts.vocation,
		points = {}, direction = 2, name = opts.name or (kind .. nextId), manaSpent = 0}
	c.getId = function() return c.id end
	c.getName = function() return c.name end
	c.getPosition = function() return Position(c.pos.x, c.pos.y, c.pos.z) end
	c.getHealth = function() return c.health end
	c.getMaxHealth = function() return c.maxHealth end
	c.addHealth = function(_, v) c.health = math.max(0, math.min(c.maxHealth, c.health + v)) return true end
	c.setMaxHealth = function(_, v) c.maxHealth = v end
	c.getMana = function() return c.mana end
	c.getMaxMana = function() return c.maxMana end
	c.addMana = function(_, v) c.mana = math.max(0, math.min(c.maxMana, c.mana + v)) end
	c.addManaSpent = function(_, v) c.manaSpent = c.manaSpent + v end
	c.isPlayer = function() return c.kind == "player" end
	c.isMonster = function() return c.kind == "monster" end
	c.getPlayer = function() return c.kind == "player" and c or nil end
	c.getMaster = function() return c.master end
	c.setMaster = function(_, m) c.master = m end
	c.getVocation = function() return {getId = function() return c.vocation end} end
	c.getParty = function() return c.party end
	c.getTarget = function() return c.target end
	c.getDirection = function() return c.direction end
	c.getTile = function() return Tile(c.pos) end
	c.isRemoved = function() return creatures[c.id] == nil end
	c.sendTextMessage = function(_, _, text) c.messages[#c.messages + 1] = text end
	c.sendCancelMessage = function(_, text) c.messages[#c.messages + 1] = text end
	c.addCondition = function(_, cond)
		c.conditions[cond.params[CONDITION_PARAM_SUBID] or cond.kind] = cond
	end
	c.removeCondition = function(_, kind, condId, subId)
		if subId then
			c.conditions[subId] = nil
		else
			c.removedConditions[#c.removedConditions + 1] = kind
		end
	end
	c.registerEvent = function(_, name)
		if not c.events[name] then
			c.events[name] = true
			c.eventList[#c.eventList + 1] = name
		end
		return true
	end
	c.teleportTo = function(_, pos) c.pos = Position(pos.x, pos.y, pos.z) end
	c.rename = function(_, name) c.name = name end
	c.setOutfit = function(_, outfit) c.outfit = outfit end
	c.remove = function() creatures[c.id] = nil end
	creatures[c.id] = c
	if kind == "player" then
		c:registerEvent("ProfessionSpellsDamage")
	else
		c:registerEvent("ProfessionSpellsDamage")
	end
	return c
end

function Creature(id)
	if type(id) == "table" then
		id = id.id
	end
	return creatures[id]
end
function Player(id)
	local c = Creature(id)
	return c and c.kind == "player" and c or nil
end

Game = {}
function Game.getSpectators(pos, multifloor, onlyPlayers, minX, maxX, minY, maxY)
	local result = {}
	for _, c in pairs(creatures) do
		if c.pos.z == pos.z and math.abs(c.pos.x - pos.x) <= maxX and math.abs(c.pos.y - pos.y) <= maxY
				and (not onlyPlayers or c.kind == "player") then
			result[#result + 1] = c
		end
	end
	table.sort(result, function(a, b) return a.id < b.id end)
	return result
end
function Game.createMonster(name, pos)
	local m = newCreature("monster", pos.x, pos.y, {name = name})
	m.health, m.maxHealth = 100, 100
	return m
end

function Condition(kind, id)
	return {kind = kind, id = id, params = {},
		setParameter = function(self, k, v) self.params[k] = v end,
		addDamage = function() end}
end

function Variant(value)
	if type(value) == "number" then
		return {getNumber = function() return value end}
	end
	return {getNumber = function() return 0 end, getPosition = function() return value end}
end

-- Walka: srednia z przedzialu, haki onHealthChange w kolejnosci rejestracji (jak silnik:
-- origin NONE omija haki), smierc potwora -> onKill zabojcy i zdjecie z mapy.
local lastHit
function doTargetCombat(cid, target, combatType, minimum, maximum, effectId, origin)
	local attacker = cid ~= 0 and creatures[cid] or nil
	local damage = math.floor((-minimum - maximum) / 2)
	local p, pt, s, st = damage, combatType, 0, COMBAT_NONE
	if origin ~= ORIGIN_NONE then
		for _, name in ipairs(target.eventList) do
			if name == "ProfessionSpellsDamage" then
				p, pt, s, st = PROFESSION_SPELLS.onHealthChange(target, attacker, p, pt, s, st, origin)
			elseif name == "TemplarAllyGuard" then
				p, pt, s, st = TEMPLAR.onAllyHealthChange(target, attacker, p, pt, s, st, origin)
			end
		end
	end
	local total = math.floor(p + s)
	lastHit = {attacker = cid, target = target.id, type = combatType, raw = damage, damage = total, origin = origin}
	hits[#hits + 1] = lastHit
	target.health = math.max(0, target.health - total)
	if target.health == 0 and target.kind == "monster" and creatures[target.id] then
		if attacker then
			PROFESSION_SPELLS.onKill(attacker, target)
		end
		creatures[target.id] = nil
	end
	return true
end

-- ---------------------------------------------------------------- wspolne moduly
SPELL_TREE = {maxPoints = 10}
function SPELL_TREE.treesFor(player) return {player} end
function SPELL_TREE.findNode(trees, id) return {id = id} end
function SPELL_TREE.points(player, node) return player.points and player.points[node.id] or 0 end

SPELL_DAMAGE = {}
function SPELL_DAMAGE.range() return 100, 200 end
function SPELL_DAMAGE.values() return -100, -200 end

-- Spell(name): mana i id z bloku czarow profesji
local blockXml = assert(io.open("data/spells/blocks/templar.xml")):read("a")
local spellRows = {}
for tag in blockXml:gmatch("<instant[^>]->") do
	local name = tag:match('name="([^"]+)"')
	spellRows[name] = {id = tonumber(tag:match('spellid="(%d+)"')), mana = tonumber(tag:match('mana="(%d+)"')), tag = tag}
end
function Spell(name)
	local row = spellRows[name]
	if not row then
		return nil
	end
	return {id = function() return row.id end, mana = function() return row.mana end, name = function() return name end}
end

-- Czas rzucania: domyslnie od razu; deferCasts = czar czeka na CASTING.complete().
local deferCasts, pendingCast = false, nil
CASTING = {}
function CASTING.start(player, config, variant, fn)
	if deferCasts then
		pendingCast = {player = player, fn = fn, variant = variant, name = config.spell}
		return true
	end
	return fn(player, variant)
end
function CASTING.isCasting(player) return pendingCast ~= nil and pendingCast.player == player end
function CASTING.getSpellName(player) return pendingCast and pendingCast.name end
function CASTING.interrupt() pendingCast = nil end
function CASTING.complete()
	local p = pendingCast
	pendingCast = nil
	return p.fn(p.player, p.variant)
end

local aims = {}
GROUND_FX = {}
function GROUND_FX.requestAim(player, key, size, cb) aims[#aims + 1] = {player = player, key = key, size = size, cb = cb} end
local function clickAim(pos)
	local a = table.remove(aims)
	a.cb(a.player, pos)
end

dofile("data/lib/core/auras.lua")
dofile("data/lib/core/profession_spells.lua")
dofile("data/lib/core/totems.lua")
dofile("data/lib/core/spells_templar.lua")

local T = TEMPLAR
local S = T.state

local checks, failures = 0, 0
local function check(condition, label)
	checks = checks + 1
	if not condition then
		failures = failures + 1
		print("FAIL: " .. label)
	end
end
local function eq(a, b, label)
	check(a == b, label .. " (jest " .. tostring(a) .. ", ma byc " .. tostring(b) .. ")")
end
local function near(a, b, label)
	check(math.abs(a - b) < 1e-6, label .. " (jest " .. tostring(a) .. ", ma byc " .. tostring(b) .. ")")
end
local function castSpell(player, id, variant)
	return T.cast(player, variant or Variant(player:getPosition()), id)
end
local function hitsOn(target, from)
	local list = {}
	for i = from or 1, #hits do
		if hits[i].target == target.id then
			list[#list + 1] = hits[i]
		end
	end
	return list
end
local function monster(x, y, health)
	local m = newCreature("monster", x, y)
	m.health, m.maxHealth = health or 10000, health or 10000
	return m
end
local function wipe()
	for id, c in pairs(creatures) do
		if c.kind == "monster" then
			creatures[id] = nil
		end
	end
end

local inq = newCreature("player", 100, 100, {vocation = 31, name = "Inquisitor"})
local hiero = newCreature("player", 200, 100, {vocation = 32, name = "Hierophant"})
local guard = newCreature("player", 300, 100, {vocation = 33, name = "Guardian"})
local ally = newCreature("player", 302, 100, {vocation = 9, name = "Ally"})
local party = {leader = guard, members = {ally}}
party.getMembers = function() return {unpack(party.members)} end
party.getLeader = function() return party.leader end
guard.party, ally.party = party, party
for _, p in ipairs({inq, hiero, guard}) do
	for id in pairs(T.spells) do
		if math.floor(id / 100) == ({[31] = 22, [32] = 23, [33] = 24})[p.vocation] and not T.passives[id] then
			p.points[id] = 1
		end
	end
end

-- ---------------------------------------------------------------- rejestracja i liczby
check(PROFESSION_SPELLS.modules.templar ~= nil, "modul zarejestrowany w PROFESSION_SPELLS")
for _, voc in ipairs({8, 31, 32, 33}) do
	check(PROFESSION_SPELLS.byVocation[voc] == PROFESSION_SPELLS.modules.templar, "wokacja " .. voc .. " -> modul Templara")
end
check(T.isTemplar(inq) and T.isTemplar(guard) and not T.isTemplar(ally), "Templar i podklasy tak, Priest nie")
eq(T.value(inq, 2201, "damage"), 120, "Smite 1 pkt: 120%")
inq.points[2201] = 10
eq(T.value(inq, 2201, "damage"), 165, "Smite 10 pkt: 165%")
inq.points[2201] = 1
eq(T.passive(inq, 2205, "regen"), nil, "pasyw bez punktow nie dziala")
eq(T.statOf(2301), "intelligence", "Hierophant z Intelligence")
eq(T.statOf(2201), "strength", "Inquisitor z Strength")
local values = 0
for id in pairs(T.spells) do
	check(T.values[id] ~= nil, T.spells[id] .. ": liczby w TEMPLAR.values")
	values = values + 1
	if not T.passives[id] then
		check(type(T.casts[id]) == "function", T.spells[id] .. ": funkcja czaru")
	end
end
eq(values, 36, "36 czarow")

-- ---------------------------------------------------------------- Inquisitor: Smite i ziemia
local m1 = monster(101, 100)
check(castSpell(inq, 2201, Variant(m1.id)), "Smite rzucony")
eq(lastHit.damage, 180, "Smite: 120% z 100-200 (srednio 180)")
eq(lastHit.type, COMBAT_HOLYDAMAGE, "Smite: holy")
local tile = T.groundAt(inq.id, m1.pos)
check(tile ~= nil and tile.expires == clock + 2200, "kratka celu poswiecona na 2,2 s")
local before = m1.health
advance(1000)
eq(before - m1.health, 15, "poswiecona ziemia: 10% obrazen broni co sekunde")
advance(2000)
check(T.groundAt(inq.id, m1.pos) == nil, "ziemia gasnie po czasie")

-- Hallowed Ground: dluzsza ziemia i regeneracja na niej
inq.points[2205] = 10
T.consecrate(inq, inq.pos, 1000)
check(T.groundAt(inq.id, inq.pos).expires == clock + 4000, "Hallowed Ground 10 pkt: +3 s ziemi")
inq.health = 500
advance(1000)
eq(inq.health, 506, "Hallowed Ground 10 pkt: 0,6% zycia na sekunde na wlasnej ziemi")
inq.health = 1000

-- Holy Armor: slad ziemi i mniej obrazen od wrogow na niej
check(castSpell(inq, 2202), "Holy Armor rzucony")
inq.pos = Position(103, 100)
advance(250)
check(T.groundAt(inq.id, Position(103, 100)) ~= nil, "Holy Armor: kratka pod nogami poswiecona")
local attacker = monster(104, 100)
T.consecrate(inq, attacker.pos, 3000)
doTargetCombat(attacker.id, inq, COMBAT_PHYSICALDAMAGE, -100, -100, 0, ORIGIN_MELEE)
eq(lastHit.damage, 89, "Holy Armor 1 pkt: wrog na ziemi zadaje 11% mniej")
local far = monster(110, 110)
doTargetCombat(far.id, inq, COMBAT_PHYSICALDAMAGE, -100, -100, 0, ORIGIN_MELEE)
eq(lastHit.damage, 100, "wrog poza ziemia bez zmian")
advance(13000)
wipe()
inq.pos = Position(100, 100)
inq.health = 1000

-- ---------------------------------------------------------------- Judgment
local judged = monster(104, 100)
local neighbour = monster(105, 100)
check(castSpell(inq, 2203, Variant(judged.id)), "Judgment rzucony")
local entry = T.judgmentOf(inq)
check(entry and entry.cid == judged.id and entry.rate == 25, "wyrok na celu, zapis 25% (1 pkt)")
eq(entry.cap, 2000, "limit zapisu: 10x maks. atak broni")
doTargetCombat(inq.id, judged, COMBAT_PHYSICALDAMAGE, -400, -400, 0, ORIGIN_MELEE)
near(entry.record, 100, "zapis 25% z 400 (tez zwykle ataki)")
doTargetCombat(inq.id, neighbour, COMBAT_PHYSICALDAMAGE, -400, -400, 0, ORIGIN_MELEE)
near(entry.record, 100, "obrazenia innego wroga sie nie zapisuja")
local mark = #hits
advance(8250)
check(T.judgmentOf(inq) == nil, "wyrok minal")
eq(#hitsOn(judged, mark + 1), 1, "wybuch trafil cel")
eq(#hitsOn(neighbour, mark + 1), 1, "wybuch trafil wroga obok (3x3)")
eq(hitsOn(neighbour, mark + 1)[1].damage, 100, "wybuch = zapis")

-- limit zapisu i wybuch po smierci celu (z kratki celu)
local weak = monster(104, 102, 600)
local close = monster(104, 103)
T.judge(inq, weak)
doTargetCombat(inq.id, weak, COMBAT_PHYSICALDAMAGE, -20000, -20000, 0, ORIGIN_MELEE)
check(creatures[weak.id] == nil, "cel zginal")
check(T.judgmentOf(inq) == nil, "smierc celu odpala wyrok od razu (onKill)")
eq(hitsOn(close)[1].damage, 2000, "zapis obciety do limitu 2000")

-- Verdict: fala odpala wyrok z premia
wipe()
inq.direction = 1 -- wschod
local front = monster(102, 100)
local side = monster(103, 101)
T.judge(inq, front)
S.judgment[inq.id].record = 100
mark = #hits
check(castSpell(inq, 2204), "Verdict rzucony")
eq(hitsOn(front, mark + 1)[1].damage, 157, "Verdict 1 pkt: 105% (srednio 157)")
check(#hitsOn(side, mark + 1) >= 1, "fala ma 3 kratki szerokosci")
check(T.judgmentOf(inq) == nil, "Verdict odpalil wyrok")
local blast = hitsOn(side, mark + 1)
local detonationDamage = blast[#blast].damage
-- zapis: 100 + 25% z 157 = 139.25; x1.22 = 169.885 -> 169
eq(detonationDamage, 169, "wyrok z Verdict: +22% zapisu")

-- Consecrate: celownik 5x5, podwojny zapis
wipe()
inq.mana = 1000
check(castSpell(inq, 2206), "Consecrate: celownik")
eq(aims[#aims].size, 5, "celownik 5x5")
local spot = Position(110, 100)
clickAim(spot)
eq(inq.mana, 965, "35 many po kliknieciu")
check(inq.conditions[12206] and inq.conditions[12206].params[CONDITION_PARAM_TICKS] == 12000, "cooldown 12 s po kliknieciu")
local corner = T.groundAt(inq.id, Position(112, 102))
check(corner and corner.percent == 22 and corner.consecrateUntil, "naroznik 5x5 poswiecony, 22%/s")
local onHoly = monster(111, 101)
T.judge(inq, onHoly)
doTargetCombat(inq.id, onHoly, COMBAT_PHYSICALDAMAGE, -100, -100, 0, ORIGIN_MELEE)
near(T.judgmentOf(inq).record, 50, "na Consecrate zapis podwojny (2 x 25%)")
mark = #hits
advance(1000)
check(#hitsOn(onHoly, mark + 1) >= 1, "Consecrate bije co sekunde")

-- Condemn: do 3 celow, czesciowy zapis
wipe()
S.judgment[inq.id] = nil
inq.pos = Position(100, 100)
local main = monster(102, 100)
local c2, c3, c4 = monster(103, 100), monster(100, 103), monster(104, 104)
local farAway = monster(110, 100)
inq.target = main
T.judge(inq, main)
mark = #hits
check(castSpell(inq, 2207), "Condemn rzucony")
local condemned = S.condemned[inq.id]
check(condemned and condemned.targets[main.id] and condemned.targets[c2.id] and condemned.targets[c3.id], "3 cele w 4 kratkach")
check(not condemned.targets[c4.id] and not condemned.targets[farAway.id], "czwarty i daleki bez Condemn")
eq(hitsOn(main, mark + 1)[1].damage, 123, "Condemn 1 pkt: 82%")
local record = T.judgmentOf(inq).record
doTargetCombat(inq.id, c2, COMBAT_PHYSICALDAMAGE, -1000, -1000, 0, ORIGIN_MELEE)
near(T.judgmentOf(inq).record - record, 1000 * 0.25 * 0.28, "Condemn: 28% normalnego zapisu do wyroku")
inq.target = nil

-- Absolution: leczenie z zapisu bez wybuchu
S.judgment[inq.id].record = 1000
inq.health, inq.mana = 500, 0
mark = #hits
check(castSpell(inq, 2208), "Absolution rzucona")
eq(inq.health, 620, "Absolution: min(28% z 1000, 12% zycia) = 120")
eq(inq.mana, 100, "Absolution: +10% many")
eq(#hits, mark, "bez wybuchu")
check(T.judgmentOf(inq) == nil, "wyrok zdjety")
check(castSpell(inq, 2208) == false, "bez wyroku Absolution sie nie rzuca")
inq.health, inq.mana = 1000, 1000

-- Scourge: linia 4 kratek, podwojnie na poswieconej ziemi
wipe()
S.ground[inq.id] = nil
inq.direction = 1
local l1, l4 = monster(101, 100), monster(104, 100)
local off = monster(105, 100)
T.consecrate(inq, l4.pos, 5000)
mark = #hits
check(castSpell(inq, 2209), "Scourge rzucony")
eq(#hitsOn(l1, mark + 1), 1, "Scourge: wrog na zwyklej kratce raz")
eq(#hitsOn(l4, mark + 1), 2, "Scourge: wrog na poswieconej ziemi dwa razy")
eq(#hitsOn(off, mark + 1), 0, "piata kratka poza linia")
check(T.groundAt(inq.id, Position(102, 100)) ~= nil, "linia poswiecona")

-- Inquisition: wybuch przenosi wyrok na najgrubszego wroga
wipe()
local center = monster(102, 100)
local thin, thick = monster(103, 100, 500), monster(102, 101, 20000)
check(castSpell(inq, 2210), "Inquisition rzucona")
T.judge(inq, center)
S.judgment[inq.id].record = 300
T.detonateJudgment(inq, 0)
local next = T.judgmentOf(inq)
check(next and next.cid == thick.id, "nowy wyrok na wrogu z najwiekszym zyciem")
eq(next and next.record, 66, "przeniesienie 22% z 300")

-- Incorruptible: +zycie, mniej DoT i oczyszczenie na ziemi
inq.points[2211] = 10
T.refresh(inq)
local lifeCondition = inq.conditions[12211]
check(lifeCondition and lifeCondition.params[CONDITION_PARAM_STAT_MAXHITPOINTSPERCENT] == 110, "Incorruptible 10 pkt: +10% zycia")
T.consecrate(inq, inq.pos, 5000)
doTargetCombat(0, inq, COMBAT_EARTHDAMAGE, -100, -100, 0, ORIGIN_CONDITION)
eq(lastHit.damage, 50, "Incorruptible 10 pkt: -50% DoT na ziemi")
inq.removedConditions = {}
advance(1000)
local cleansed = {}
for _, kind in ipairs(inq.removedConditions) do cleansed[kind] = true end
check(cleansed[CONDITION_POISON] and cleansed[CONDITION_FIRE] and cleansed[CONDITION_BLEEDING] and cleansed[CONDITION_PARALYZE],
	"Incorruptible: oczyszcza trucizne, ogien, krwawienie i spowolnienie")
inq.points[2211] = nil
T.refresh(inq)
check(inq.conditions[12211] == nil, "bez punktow pasyw zdjety")

-- Final Judgment: wszyscy w 4 kratkach, wybuch razem
wipe()
S.judgment[inq.id], S.inquisition[inq.id] = nil, nil
S.ground[inq.id] = nil -- obrazenia ziemi tez by sie zapisaly
local f1, f2 = monster(102, 100), monster(100, 104)
local fOut = monster(106, 100)
check(castSpell(inq, 2212), "Final Judgment rzucony")
local final = S.final[inq.id]
check(final.targets[f1.id] and final.targets[f2.id] and not final.targets[fOut.id], "naznaczeni wszyscy w 4 kratkach")
doTargetCombat(inq.id, f1, COMBAT_PHYSICALDAMAGE, -200, -200, 0, ORIGIN_MELEE)
near(final.targets[f1.id].record, 110, "Final Judgment 1 pkt: zapis 55%")
eq(final.expires, clock + 6500, "Final Judgment 1 pkt: 6,5 s")
mark = #hits
advance(7000)
check(S.final[inq.id] == nil, "Final Judgment minal")
local detonated = false
for _, h in ipairs(hitsOn(f1, mark + 1)) do
	if h.damage == 110 then detonated = true end
end
check(detonated, "wybuch zapisu kazdego celu (110)")
check(#hitsOn(f2, mark + 1) == 0, "cel bez zapisu nie wybucha")

-- ---------------------------------------------------------------- Hierophant
wipe()
advance(20000)
local h1 = monster(203, 100)
local h1n = monster(204, 100)
mark = #hits
check(castSpell(hiero, 2301, Variant(h1.id)), "Arcane Bolt rzucony")
eq(hitsOn(h1, mark + 1)[1].damage, 165, "Arcane Bolt 1 pkt: 110%")
advance(1000)
eq(#hitsOn(h1n, mark + 1), 0, "sigil jeszcze nie pulsowal")
advance(750)
eq(#hitsOn(h1n, mark + 1), 1, "gasnacy sigil pulsuje raz po 1,5 s (3x3)")
advance(3000)
eq(#hitsOn(h1n, mark + 1), 1, "tylko raz")

-- Mana Shield
check(castSpell(hiero, 2302), "Mana Shield wlaczony")
check(AURAS.isActive(hiero, "Mana Shield"), "aura aktywna")
hiero.health, hiero.mana = 1000, 1000
doTargetCombat(h1.id, hiero, COMBAT_PHYSICALDAMAGE, -100, -100, 0, ORIGIN_MELEE)
eq(lastHit.damage, 75, "Mana Shield 1 pkt: 25% z many")
eq(hiero.mana, 1000 - 37, "1,45 many za punkt obrazen (25 -> 37)")
hiero.mana = 10
doTargetCombat(h1.id, hiero, COMBAT_PHYSICALDAMAGE, -100, -100, 0, ORIGIN_MELEE)
eq(lastHit.damage, 94, "za malo many: przejmuje tyle, ile starczy (6)")
check(not AURAS.isActive(hiero, "Mana Shield"), "bez many aura gasnie")
hiero.mana = 1000

-- Brand of Light: pulsy, limit 2, przeskok
wipe()
local b1, b2, b3 = monster(203, 100), monster(206, 100), monster(209, 100)
local b1n = monster(203, 101)
mark = #hits
castSpell(hiero, 2304, Variant(b1.id))
castSpell(hiero, 2304, Variant(b2.id))
castSpell(hiero, 2304, Variant(b3.id))
check(T.brandOn(hiero, b1.id, 2304) == nil and T.brandOn(hiero, b3.id, 2304) ~= nil, "najwyzej 2 pietna Brand of Light")
castSpell(hiero, 2304, Variant(b1.id))
advance(1000)
eq(#hitsOn(b1, mark + 1), 1, "pietno pulsuje w celu co sekunde")
eq(#hitsOn(b1n, mark + 1), 1, "i wokol niego (3x3)")
eq(hitsOn(b1, mark + 1)[1].damage, 42, "Brand of Light 1 pkt: 28%")
creatures[b1.id] = nil
advance(1000)
local leaped = T.sigilsOf(hiero)
local moved = false
for _, s in ipairs(leaped) do
	if s.kind == "brand" and s.cid == b1n.id then moved = true end
end
check(moved, "po smierci celu pietno przeskakuje na wroga w 3 kratkach")

-- limit 3 sigili (Grand Hierophant +2)
S.sigils[hiero.id] = nil
for i = 1, 4 do
	T.inscribe(hiero, Position(220 + i, 100), {spell = 2312, pulses = 3, percent = 10})
end
local counted = 0
for _, s in ipairs(T.sigilsOf(hiero)) do if s.counted then counted = counted + 1 end end
eq(counted, 3, "najwyzej 3 sigile naraz")
check(T.sigilsOf(hiero)[1].pos.x == 222, "najstarszy znika")
S.grand[hiero.id] = {expires = clock + 10000, speed = 0, pulse = 30}
eq(T.sigilLimit(hiero), 5, "Grand Hierophant: +2 sigile")
S.grand[hiero.id] = nil
S.sigils[hiero.id] = nil

-- Mana Tithe: +mana i mana za puls
hiero.points[2305] = 10
T.refresh(hiero)
check(hiero.conditions[12305] and hiero.conditions[12305].params[CONDITION_PARAM_STAT_MAXMANAPOINTSPERCENT] == 130, "Mana Tithe 10 pkt: +30% many")
hiero.mana = 500
local tithe = monster(230, 100)
T.pulse(hiero, {kind = "sigil", pos = Position(230, 100), percent = 10})
eq(hiero.mana, 503, "Mana Tithe 10 pkt: 0,3% maks. many za trafiony puls")
T.pulse(hiero, {kind = "sigil", pos = Position(240, 140), percent = 10})
eq(hiero.mana, 503, "puls bez trafienia nie oddaje many")
hiero.points[2305] = nil
T.refresh(hiero)
hiero.mana = 1000

-- Holy Totem: celownik, totem kladzie znaki pod wrogiem
wipe()
check(castSpell(hiero, 2303), "Holy Totem: celownik")
clickAim(Position(205, 100))
local totems = TOTEMS.list(hiero, "hierophant")
eq(#totems, 1, "totem stoi")
eq(hiero.mana, 970, "30 many po postawieniu")
local foe = monster(208, 100)
mark = #hits
advance(2000)
local inscribed = false
for _, s in ipairs(T.sigilsOf(hiero)) do
	if s.spell == 2303 and s.pos.x == 208 and not s.counted then inscribed = true end
end
check(inscribed, "co 2 s znak pod najblizszym wrogiem (poza limitem sigili)")
for _, h in ipairs(hitsOn(foe, mark + 1)) do
	check(h.attacker == hiero.id, "obrazenia znaku od Hierophanta (nie od totemu)")
end
advance(3000)
check(#hitsOn(foe, mark + 1) >= 3, "znak pulsuje 3 razy")

-- Spirit Totem: mana i krotkie pietno; limit 1 totem (zastepuje Holy Totem)
check(castSpell(hiero, 2306), "Spirit Totem: celownik")
clickAim(Position(203, 100))
totems = TOTEMS.list(hiero, "hierophant")
check(#totems == 1 and totems[1].kind == "spirit_totem", "limit 1 totem: nowy zastepuje stary")
hiero.mana = 500
S.sigils[hiero.id] = nil
advance(2000)
eq(hiero.mana, 506, "Spirit Totem 1 pkt: 0,6% many co 2 s w 5 kratkach")
check(T.brandOn(hiero, foe.id, 2306) ~= nil, "krotkie pietno na wrogu bez pietna")
hiero.points[2309] = 5
eq(T.totemLimit(hiero), 2, "Sacred Geometry 5 pkt: +1 totem")
hiero.points[2309] = nil
TOTEMS.clear(hiero)

-- Outpouring: 20% obecnej many, wszystkie sigile naraz
wipe()
S.sigils[hiero.id] = nil
check(castSpell(hiero, 2307) == false, "bez sigili Outpouring sie nie rzuca")
local o1 = monster(220, 100)
T.inscribe(hiero, o1.pos, {spell = 2312, pulses = 3, percent = 10})
T.brand(hiero, o1, 2304, 10000, 10)
hiero.mana = 1000
mark = #hits
check(castSpell(hiero, 2307), "Outpouring rzucony")
eq(hiero.mana, 800, "20% obecnej many")
local outHits = hitsOn(o1, mark + 1)
eq(#outHits, 2, "oba sigile pulsuja od razu")
-- puls 10% (srednio 14 z -10/-20 -> 15) + 28% z 200 = 56 -> 71
eq(outHits[1].damage, 71, "dokladka 28% wydanej many na sigil")

-- Sigil of Power: tansze czary, szybsze pulsy
hiero.mana = 1000
check(castSpell(hiero, 2308), "Sigil of Power rzucony")
check(T.sigilOfPowerOf(hiero) ~= nil, "stoi na znaku")
near(T.pulseSpeed(hiero), 1.11, "pulsy +11%")
check(T.payMana(hiero, 100) and hiero.mana == 911, "czar 11% tanszy (100 -> 89)")
hiero.mana = 900
castSpell(hiero, 2304, Variant(o1.id))
eq(hiero.mana, 902, "zwrot 11% kosztu z spells.xml (25 -> +2)")
hiero.pos = Position(203, 100)
check(T.sigilOfPowerOf(hiero) == nil, "poza znakiem bez premii")
hiero.pos = Position(200, 100)
S.sigilOfPower[hiero.id] = nil

-- Sacred Geometry: promien miedzy kotwicami bije wrogow po drodze
wipe()
S.sigils[hiero.id] = nil
hiero.points[2309] = 1
T.inscribe(hiero, Position(220, 100), {spell = 2312, pulses = 50, percent = 0, durationMs = 60000})
T.inscribe(hiero, Position(224, 100), {spell = 2312, pulses = 50, percent = 0, durationMs = 60000})
local between = monster(222, 100)
local beside = monster(222, 102)
mark = #hits
advance(1000)
eq(#hitsOn(between, mark + 1), 1, "wrog na promieniu dostaje raz na sekunde")
eq(hitsOn(between, mark + 1)[1].damage, 16, "Sacred Geometry 1 pkt: 11%")
eq(#hitsOn(beside, mark + 1), 0, "wrog obok promienia nic")
hiero.points[2309] = nil
S.sigils[hiero.id] = nil

-- Divine Conduit: kanal, 12 many na tick, rosnace obrazenia
wipe()
local cTarget = monster(204, 100)
hiero.mana = 1000
deferCasts = true
mark = #hits
check(castSpell(hiero, 2310, Variant(cTarget.id)), "Divine Conduit rzucony")
advance(2600)
local conduitHits = hitsOn(cTarget, mark + 1)
eq(#conduitHits, 5, "5 tickow w trakcie kanalu")
eq(conduitHits[1].damage, 66, "tick 1: 44%")
eq(conduitHits[5].damage, 93, "tick 5: 44% * 1,4 = 61,6%")
eq(hiero.mana, 1000 - 60, "12 many na tick")
CASTING.complete()
eq(#hitsOn(cTarget, mark + 1), 6, "szosty tick na koniec")
deferCasts = false
mark = #hits
castSpell(hiero, 2310, Variant(cTarget.id))
-- bez deferCasts: CASTING.start od razu wola koniec (tick), reszta przez zdarzenia nie startuje
check(#hitsOn(cTarget, mark + 1) >= 1, "kanal bez czasu rzucania dziala")

-- Reliquary: ponizej 15% many sigile gasna i oddaja mane
S.sigils[hiero.id] = nil
S.conduit[hiero.id] = nil
hiero.points[2311] = 1
T.inscribe(hiero, Position(230, 130), {spell = 2312, pulses = 3, percent = 10})
T.inscribe(hiero, Position(231, 130), {spell = 2312, pulses = 3, percent = 10})
hiero.mana = 100
check(T.checkReliquary(hiero), "Reliquary odpalil")
eq(hiero.mana, 100 + 90, "2 sigile x 4,5% maks. many")
eq(#T.sigilsOf(hiero), 0, "sigile zgasly")
hiero.mana = 50
T.inscribe(hiero, Position(232, 130), {spell = 2312, pulses = 3, percent = 10})
check(not T.checkReliquary(hiero), "raz na 60 s")
hiero.points[2311] = nil
S.sigils[hiero.id] = nil

-- Grand Hierophant: kazdy czar zostawia znak
hiero.mana = 1000
check(castSpell(hiero, 2312), "Grand Hierophant rzucony")
local g1 = monster(205, 100)
castSpell(hiero, 2304, Variant(g1.id))
local grandSigil = false
for _, s in ipairs(T.sigilsOf(hiero)) do
	if s.kind == "sigil" and s.spell == 2312 and s.pos.x == 205 then grandSigil = true end
end
check(grandSigil, "czar zostawia znak Grand Hierophanta w miejscu celu")
eq(T.totemLimit(hiero), 2, "Grand Hierophant: +1 totem")
near(T.pulseSpeed(hiero), 1.22, "pulsy +22%")
advance(12000)
check(T.grandOf(hiero) == nil, "Grand Hierophant mija po 11 s")
wipe()
advance(20000)

-- ---------------------------------------------------------------- Guardian
local g = guard
guard.mana, guard.maxMana = 1000, 1000
local enemy = monster(301, 101)
mark = #hits
check(castSpell(g, 2401, Variant(enemy.id)), "Shield Strike rzucony")
eq(#hitsOn(enemy, mark + 1), 1, "bez aur tylko cios fizyczny")
eq(hitsOn(enemy, mark + 1)[1].type, COMBAT_PHYSICALDAMAGE, "Shield Strike: fizyczny")

-- Guardian Aura: rezerwacja, zycie druzyny, przejecie obrazen
check(castSpell(g, 2402), "Guardian Aura wlaczona")
local reserve = g.conditions[40000 + 2402]
check(reserve and reserve.params[CONDITION_PARAM_STAT_MAXMANAPOINTSPERCENT] == 75, "rezerwacja 25% many")
local life = ally.conditions[20000 + 2402]
check(life and life.params[CONDITION_PARAM_STAT_MAXHITPOINTSPERCENT] == 105, "sojusznik w zasiegu: +5% zycia (1 pkt: 5,5 -> 105)")
check(ally.events["TemplarAllyGuard"] and g.events["TemplarAllyGuard"], "hak na sojuszniku i Guardianie")
ally.health, g.health = 1000, 1000
doTargetCombat(enemy.id, ally, COMBAT_PHYSICALDAMAGE, -100, -100, 0, ORIGIN_MELEE)
eq(lastHit.damage, 89, "sojusznik dostaje 89% (11% przejete)")
advance(1)
eq(g.health, 1000 - 11, "Guardian dostaje przejete 11")
mark = #hits
doTargetCombat(enemy.id, g, COMBAT_PHYSICALDAMAGE, -100, -100, 0, ORIGIN_MELEE)
eq(lastHit.damage, 100, "Guardian nie przejmuje sam od siebie")
ally.pos = Position(310, 100)
advance(1000)
check(ally.conditions[20000 + 2402] == nil, "poza zasiegiem premia do zycia zdjeta")
ally.pos = Position(302, 100)
advance(1000)

mark = #hits
check(castSpell(g, 2401, Variant(enemy.id)), "Shield Strike z aura")
local strike = hitsOn(enemy, mark + 1)
check(#strike == 2 and strike[2].type == COMBAT_HOLYDAMAGE and strike[2].damage == 16, "Shield Strike: +11% holy za aure")

-- Aura of Purity: odpornosci, rezerwacje sumuja sie w jednym warunku
check(castSpell(g, 2405), "Aura of Purity wlaczona")
eq(g.conditions[40000 + 2402].params[CONDITION_PARAM_STAT_MAXMANAPOINTSPERCENT], 50, "dwie aury: 50% many zarezerwowane")
ally.health = 1000
doTargetCombat(enemy.id, ally, COMBAT_FIREDAMAGE, -100, -100, 0, ORIGIN_SPELL)
-- 100 * 0.94 = 94; 11% przejete -> 83.66 zostaje
eq(lastHit.damage, 83, "ogien: -6% (Purity) i 11% przejete")
g.health = 1000
advance(1)
-- przejete 10.34, Purity -11% dla przejetych zywiolow -> 9
eq(g.health, 1000 - 9, "przejete zywioly 11% mniej dla Guardiana")

-- Aura of Vigilance i Aura of Resolve: wszystkie cztery = 100%
check(castSpell(g, 2407), "Aura of Vigilance wlaczona")
check(castSpell(g, 2408), "Aura of Resolve wlaczona")
eq(g.conditions[40000 + 2402].params[CONDITION_PARAM_STAT_MAXMANAPOINTSPERCENT], 1, "cztery aury: 100% many (warunek: 1%)")
eq(T.activeAuras(g), 4, "4 aktywne aury")
castSpell(g, 2408)
eq(T.activeAuras(g), 3, "te same slowa gasza aure")
g.points[2411] = 10
T.refresh(g)
eq(g.conditions[40000 + 2402].params[CONDITION_PARAM_STAT_MAXMANAPOINTSPERCENT], 44, "Oathkeeper 10 pkt: rezerwacje -30% (80 -> 56)")
eq(T.auraRange(g), 6, "Oathkeeper 10 pkt: zasieg +2")
g.points[2411] = nil
T.refresh(g)
check(castSpell(g, 2408), "Aura of Resolve wlaczona ponownie")

-- Vigilance: promien we wroga atakujacego sojusznika
local attackerOfAlly = monster(305, 100)
attackerOfAlly.target = ally
mark = #hits
advance(2000)
check(#hitsOn(attackerOfAlly, mark + 1) >= 1, "Vigilance: promien w atakujacego sojusznika")
eq(hitsOn(attackerOfAlly, mark + 1)[1].damage, 49, "Vigilance 1 pkt: 33%")

-- Resolve: ponizej 50% mniej obrazen, ponizej 35% link 100%
ally.health = 400
doTargetCombat(enemy.id, ally, COMBAT_PHYSICALDAMAGE, -100, -100, 0, ORIGIN_MELEE)
-- 100 * 0.945 = 94.5; 11% przejete -> 84.1
eq(lastHit.damage, 84, "Resolve 1 pkt: -5,5% ponizej 50% zycia")
check(S.resolveLink[ally.id] and S.resolveLink[ally.id].guardian == g.id, "spadek ponizej 35%: link Aura of Resolve")
eq(S.resolveLink[ally.id].expires, clock + 2200, "link na 2,2 s (1 pkt)")
doTargetCombat(enemy.id, ally, COMBAT_PHYSICALDAMAGE, -100, -100, 0, ORIGIN_MELEE)
eq(lastHit.damage, 0, "w czasie linku Guardian bierze wszystko")
advance(3000)
check(S.resolveLink[ally.id] == nil or S.resolveLink[ally.id].expires <= clock, "link minal")
ally.health = 300
doTargetCombat(enemy.id, ally, COMBAT_PHYSICALDAMAGE, -10, -10, 0, ORIGIN_MELEE)
check(S.resolveLink[ally.id] == nil, "link raz na 20 s na sojusznika")
ally.health = 1000
for id in pairs(T.guardianAuras) do
	if AURAS.isActive(g, T.guardianAuras[id]) then
		castSpell(g, id)
	end
end
eq(T.activeAuras(g), 0, "wszystkie aury zgaszone")
check(g.conditions[40000 + 2402] == nil, "rezerwacja zdjeta")
check(ally.conditions[20000 + 2402] == nil, "premia do zycia zdjeta po zgaszeniu Guardian Aura")
advance(25000)

-- Intervene: doskok do rannego sojusznika, przejecie, oslona bez sojusznika
wipe()
g.pos, ally.pos = Position(300, 100), Position(305, 100)
ally.health = 400
local nearAlly = monster(306, 100)
mark = #hits
check(castSpell(g, 2403), "Intervene rzucony")
eq(T.distance(g.pos, ally.pos), 1, "Guardian obok sojusznika")
eq(g.pos.x, 304, "na kratce najblizej startu")
eq(#hitsOn(nearAlly, mark + 1), 1, "wrog obok sojusznika trafiony")
ally.health, g.health = 1000, 1000
doTargetCombat(nearAlly.id, ally, COMBAT_PHYSICALDAMAGE, -100, -100, 0, ORIGIN_MELEE)
eq(lastHit.damage, 78, "Intervene 1 pkt: 22% przejete")
g.points[2402], g.points[2403] = 10, 10
castSpell(g, 2402)
S.intervene[g.id].redirect = T.value(g, 2403, "redirect")
eq(T.redirectFraction(g, ally), 60, "stale zrodla najwyzej 60% (20% + 40%)")
castSpell(g, 2402)
g.points[2402], g.points[2403] = 1, 1
advance(9000)
party.members = {}
ally.party = nil
check(castSpell(g, 2403), "Intervene bez sojusznika")
check(S.brace[g.id] and S.brace[g.id].percent == 11, "oslona: polowa przejecia (11%)")
doTargetCombat(nearAlly.id, g, COMBAT_PHYSICALDAMAGE, -100, -100, 0, ORIGIN_MELEE)
eq(lastHit.damage, 89, "oslona: 11% mniej obrazen")
party.members = {ally}
ally.party = party
advance(5000)

-- Rebuke: 3x3 wokol Guardiana i sojusznikow, wrog raz
wipe()
g.pos, ally.pos = Position(300, 100), Position(303, 100)
local r1, r2, rShared, rFar = monster(299, 100), monster(304, 101), monster(301, 101), monster(300, 108)
local r3 = monster(302, 100)
mark = #hits
check(castSpell(g, 2404), "Rebuke rzucony")
eq(#hitsOn(r1, mark + 1), 1, "wrog obok Guardiana")
eq(#hitsOn(r2, mark + 1), 1, "wrog obok sojusznika")
eq(#hitsOn(r3, mark + 1), 1, "wrog obok obu - tylko raz")
eq(#hitsOn(rFar, mark + 1), 0, "daleki wrog nic")
eq(hitsOn(r1, mark + 1)[1].damage, 127, "Rebuke 1 pkt: 85%")

-- Refuge: kopula przejmuje 100% obrazen sojusznikow w srodku, mniej o X%
wipe()
local foe2 = monster(310, 110)
ally.pos = Position(302, 100)
check(castSpell(g, 2406), "Refuge rzucony")
ally.health, g.health = 1000, 1000
doTargetCombat(foe2.id, ally, COMBAT_PHYSICALDAMAGE, -100, -100, 0, ORIGIN_RANGED)
eq(lastHit.damage, 0, "sojusznik w kopule nic nie dostaje")
advance(1)
eq(g.health, 1000 - 78, "Guardian dostaje 78% (Refuge 1 pkt: -22%)")
local inDome = monster(301, 100)
mark = #hits
advance(1000)
check(#hitsOn(inDome, mark + 1) >= 1, "Refuge bije wrogow w kopule co sekunde")
ally.pos = Position(305, 100)
ally.health = 1000
doTargetCombat(foe2.id, ally, COMBAT_PHYSICALDAMAGE, -100, -100, 0, ORIGIN_RANGED)
eq(lastHit.damage, 100, "poza kopula bez przejecia")
advance(7000)

-- Divine Guardian: tarcza na sojuszniku
wipe()
ally.pos = Position(302, 100)
g.mana = 1000
check(castSpell(g, 2409), "Divine Guardian: celownik")
clickAim(Position(302, 100))
eq(g.mana, 970, "30 many po kliknieciu")
check(S.divineOn[ally.id] and S.divineOn[ally.id].caster == g.id, "tarcza na sojuszniku")
local nextToAlly = monster(303, 100)
mark = #hits
advance(1000)
check(#hitsOn(nextToAlly, mark + 1) >= 1, "tarcza tnie wrogow obok sojusznika")
ally.health = 1000
doTargetCombat(nextToAlly.id, ally, COMBAT_PHYSICALDAMAGE, -100, -100, 0, ORIGIN_MELEE)
eq(lastHit.damage, 100, "male trafienie nie rozbija tarczy")
doTargetCombat(nextToAlly.id, ally, COMBAT_PHYSICALDAMAGE, -200, -200, 0, ORIGIN_MELEE)
eq(lastHit.damage, 134, "trafienie > 15% zycia: tarcza pochlania 33%")
check(S.divineOn[ally.id] == nil, "tarcza rozbita")
check(castSpell(g, 2409), "Divine Guardian: celownik (2)")
clickAim(Position(320, 120))
check(S.divineOn[ally.id] == nil, "klik w pusta kratke nic nie robi")

-- Bastion: wymaga aury
wipe()
check(castSpell(g, 2410) == false, "Bastion bez aury sie nie rzuca")
castSpell(g, 2405)
check(castSpell(g, 2410), "Bastion z aura")
local farShooter = monster(310, 100)
local closeEnemy = monster(301, 100)
ally.health = 1000
doTargetCombat(farShooter.id, ally, COMBAT_PHYSICALDAMAGE, -100, -100, 0, ORIGIN_RANGED)
eq(lastHit.damage, 78, "Bastion 1 pkt: -22% od wroga spoza zasiegu aury")
doTargetCombat(closeEnemy.id, ally, COMBAT_PHYSICALDAMAGE, -100, -100, 0, ORIGIN_MELEE)
eq(lastHit.damage, 100, "wrog w zasiegu bez zmian")
mark = #hits
advance(1000)
check(#hitsOn(closeEnemy, mark + 1) >= 1 and #hitsOn(farShooter, mark + 1) == 0, "Bastion bije wrogow w zasiegu aury")
castSpell(g, 2405)
advance(9000)

-- Unbreakable Faith: smiertelny cios przechodzi na Guardiana
wipe()
local killer = monster(303, 100)
check(castSpell(g, 2412), "Unbreakable Faith rzucony")
eq(T.auraRange(g), 6, "zasieg +2")
ally.health, g.health = 50, 1000
doTargetCombat(killer.id, ally, COMBAT_PHYSICALDAMAGE, -300, -300, 0, ORIGIN_MELEE)
eq(ally.health, 1, "sojusznik zostaje z 1 zyciem")
advance(1)
-- nadmiar 251, Guardian -22% (Unbreakable 1 pkt) -> 195
eq(g.health, 1000 - 195, "nadmiar na Guardiana (mniej o 22%)")
g.health = 1000
doTargetCombat(killer.id, g, COMBAT_PHYSICALDAMAGE, -100, -100, 0, ORIGIN_MELEE)
eq(lastHit.damage, 78, "Guardian sam dostaje 22% mniej")
advance(7000)
check(T.unbreakableOf(g) == nil, "Unbreakable Faith mija po 6,5 s")
ally.health = 50
doTargetCombat(killer.id, ally, COMBAT_PHYSICALDAMAGE, -300, -300, 0, ORIGIN_MELEE)
eq(ally.health, 0, "po czasie cios znow zabija")
ally.health = 1000

-- ---------------------------------------------------------------- porzadki
advance(60000)
check(S.loops[guard.id] == nil and S.loops[hiero.id] == nil, "petla staje, gdy nic nie trwa")
-- /reload global: plik wykonuje sie ponownie, stan graczy zostaje
T.judge(inq, monster(101, 100))
dofile("data/lib/core/spells_templar.lua")
check(TEMPLAR.state == S and TEMPLAR.judgmentOf(inq) ~= nil, "reload: stan przezywa podmiane tabeli")
check(PROFESSION_SPELLS.modules.templar.onDealDamage ~= nil, "reload: modul zarejestrowany ponownie")
T = TEMPLAR
T.consecrate(inq, inq.pos, 5000)
T.judge(inq, monster(101, 100))
PROFESSION_SPELLS.forget(inq.id)
check(S.ground[inq.id] == nil and S.judgment[inq.id] == nil and S.loops[inq.id] == nil, "forget czysci stan gracza")
local m = monster(101, 100)
local p1 = T.onAllyHealthChange(m, nil, 100, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE)
eq(p1, 100, "hak sojusznika na potworze bez zmian")
p1 = T.onAllyHealthChange(ally, nil, 100, COMBAT_HEALING, 0, COMBAT_NONE, ORIGIN_NONE)
eq(p1, 100, "leczenie bez zmian")

-- ---------------------------------------------------------------- blok spells.xml, skrypty, drzewko
dofile("data/lib/core/spelltree.lua")
local rowLevel = {1, 1, 6, 12, 12, 18, 24, 24, 30, 36, 36, 42}
local trees = SPELL_TREE.trees[8]
local active = 0
for id, name in pairs(T.spells) do
	local tree = trees[math.floor(id / 100) - 21]
	eq(tree.spells[id % 100], name, "nazwa jak w SPELL_TREE.trees (" .. id .. ")")
	local row = spellRows[name]
	if T.passives[id] then
		check(row == nil, name .. ": pasyw bez wpisu w spells.xml")
	else
		active = active + 1
		check(row ~= nil, name .. ": wpis w bloku")
		if row then
			eq(row.id, 10000 + id, name .. ": spellid = 10000 + id")
			check(row.tag:match('words="' .. name:lower() .. '"') ~= nil, name .. ": slowa = nazwa malymi literami")
			check(row.tag:match('needlearn="0"') ~= nil, name .. ": needlearn=0")
			eq(tonumber(row.tag:match('level="(%d+)"')), rowLevel[id % 100], name .. ": level rzedu")
			local script = row.tag:match('script="([^"]+)"')
			local file = script and io.open("data/spells/scripts/" .. script)
			check(file ~= nil, name .. ": plik skryptu istnieje")
			if file then
				local body = file:read("a")
				file:close()
				check(body:find("TEMPLAR.cast(creature, variant, " .. id .. ")", 1, true) ~= nil, name .. ": skrypt woła swoj czar")
			end
		end
	end
end
eq(active, 30, "30 czarow aktywnych w bloku")
local vocations = 0
for _ in blockXml:gmatch('<vocation name="Templar" />') do vocations = vocations + 1 end
eq(vocations, 30, "kazdy wpis dla Templara")
local spellsXml = assert(io.open("data/spells/spells.xml")):read("a")
local inserted = spellsXml:match("TEMPLAR BEGIN[^\n]*\n(.-)\n[ \t]*<!%-%- === TEMPLAR END")
if inserted and inserted:find("<instant", 1, true) then
	for name, row in pairs(spellRows) do
		check(spellsXml:find('spellid="' .. row.id .. '"', 1, true) ~= nil, name .. ": w spells.xml")
	end
end

print(string.format("templar_spells: %d sprawdzen, %d bledow", checks, failures))
os.exit(failures == 0 and 0 or 1)
