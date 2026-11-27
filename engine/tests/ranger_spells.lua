-- Test lib/core/spells_ranger.lua na atrapie silnika (mapa, stwory, zdarzenia w czasie):
-- liczby z rozpiski (1 i 10 pkt), Far Shot, Weak Points, sztuczki pociskow (Split, Piercing, Ricochet,
-- Barrage, Rain), trucizna w stosach (limit, Virulence, chmura, Plague), pnacza, towarzysz (Growth,
-- etapy, ugryzienie z broni, smierc), aury (Eagle Eye, Nature's Ward, Venom Coat), totem Healing Grove,
-- Flask Charges i hak mikstur, Trailblazer, haki PROFESSION_SPELLS oraz spojnosc z spells.xml i drzewkiem.
--   cd ~/tfs1098/server && lua5.4 tests/ranger_spells.lua

local clock = 1000000
os.mtime = function() return clock end
math.randomseed(7)

COMBAT_NONE, COMBAT_HEALING, COMBAT_PHYSICALDAMAGE, COMBAT_FIREDAMAGE = 0, 1, 2, 3
COMBAT_ENERGYDAMAGE, COMBAT_EARTHDAMAGE, COMBAT_ICEDAMAGE = 4, 5, 6
ORIGIN_NONE, ORIGIN_CONDITION, ORIGIN_SPELL, ORIGIN_MELEE, ORIGIN_RANGED = 0, 1, 2, 3, 4
CONDITION_ATTRIBUTES, CONDITION_PARALYZE, CONDITION_HASTE, CONDITION_SPELLCOOLDOWN = 10, 11, 12, 13
CONDITIONID_DEFAULT, CONDITIONID_COMBAT = 0, 1
CONDITION_PARAM_SUBID, CONDITION_PARAM_TICKS, CONDITION_PARAM_STAT_MAXMANAPOINTSPERCENT = 1, 2, 3
MESSAGE_STATUS_SMALL = 1
TILESTATE_PROTECTIONZONE, TILESTATE_FLOORCHANGE, TILESTATE_TELEPORT = 1, 2, 4
CONST_PROP_BLOCKSOLID, CONST_PROP_BLOCKPROJECTILE = 1, 2
DIRECTION_NORTH, DIRECTION_EAST, DIRECTION_SOUTH, DIRECTION_WEST = 0, 1, 2, 3
for i, name in ipairs({"NONE", "POFF", "MAGIC_RED", "EXPLOSIONHIT", "REDSMOKE", "CARNIPHILA", "SMALLPLANTS",
		"MAGIC_GREEN", "HITBYPOISON", "POISONAREA", "GREENSMOKE", "MAGIC_BLUE", "DRAWBLOOD", "GREEN_RINGS",
		"HITAREA", "TELEPORT"}) do
	_G["CONST_ME_" .. name] = i - 1
end
for i, name in ipairs({"ARROW", "BURSTARROW", "PIERCINGBOLT", "SNIPERARROW", "EARTHARROW", "POISONARROW",
		"ENVENOMEDARROW", "POISON", "SMALLEARTH"}) do
	_G["CONST_ANI_" .. name] = i
end

-- ---------------------------------------------------------------- mapa i stwory
local creatures, nextId = {}, 100
local walls, pz = {}, {}
local combats, effects, events = {}, {}, {}

local function key(x, y, z)
	return x .. ":" .. y .. ":" .. z
end

local PositionMT = {}
PositionMT.__index = {
	sendMagicEffect = function(self, e) effects[#effects + 1] = {x = self.x, y = self.y, e = e} end,
	sendDistanceEffect = function() end,
	isSightClear = function() return true end,
}
function Position(x, y, z)
	return setmetatable({x = x, y = y, z = z}, PositionMT)
end

local function at(pos)
	local list = {}
	for _, c in pairs(creatures) do
		if not c.removed and c.pos.x == pos.x and c.pos.y == pos.y and c.pos.z == pos.z then
			list[#list + 1] = c
		end
	end
	table.sort(list, function(a, b) return a.id < b.id end)
	return list
end

function Tile(pos)
	local k = key(pos.x, pos.y, pos.z)
	return {
		getGround = function() return true end,
		hasFlag = function(_, flag) return flag == TILESTATE_PROTECTIONZONE and pz[k] == true end,
		hasProperty = function() return walls[k] == true end,
		getCreatures = function() return at(pos) end,
		getCreatureCount = function() return #at(pos) end,
	}
end

function Creature(id)
	local c = creatures[id]
	if c and not c.removed then
		return c
	end
	return nil
end

function Player(id)
	local c = Creature(id)
	return c and c.kind == "player" and c or nil
end

local function newCreature(kind, x, y)
	nextId = nextId + 1
	local c = {kind = kind, id = nextId, pos = Position(x, y, 7), health = 1000, maxHealth = 1000, conditions = {},
		events = {}, removed = false, speed = 360}
	c.getId = function() return c.id end
	c.getPosition = function() return Position(c.pos.x, c.pos.y, c.pos.z) end
	c.getHealth = function() return c.health end
	c.getMaxHealth = function() return c.maxHealth end
	c.setMaxHealth = function(_, v) c.maxHealth = v; c.health = math.min(c.health, v) end
	c.addHealth = function(_, v) c.health = math.max(0, math.min(c.maxHealth, c.health + v)) end
	c.isRemoved = function() return c.removed end
	c.isPlayer = function() return c.kind == "player" end
	c.isMonster = function() return c.kind == "monster" end
	c.getPlayer = function() return c.kind == "player" and c or nil end
	c.getMaster = function() return c.master end
	c.setMaster = function(_, m) c.master = m end
	c.getTile = function() return Tile(c.pos) end
	c.teleportTo = function(_, pos) c.pos = Position(pos.x, pos.y, pos.z) end
	c.remove = function() c.removed = true end
	c.setOutfit = function(_, o) c.outfit = o end
	c.rename = function(_, name) c.name = name end
	c.registerEvent = function(_, name) c.events[name] = true end
	c.selectTarget = function(_, t) c.target = t end
	c.addCondition = function(_, cond)
		if c.immune and cond.kind == CONDITION_PARALYZE then
			return false
		end
		c.conditions[cond.params[CONDITION_PARAM_SUBID] or cond.kind] = cond
		return true
	end
	c.removeCondition = function(_, kind, _, subId) c.conditions[subId or kind] = nil end
	return c
end

local function monster(x, y)
	local m = newCreature("monster", x, y)
	creatures[m.id] = m
	return m
end

local function player(x, y, vocation)
	local p = newCreature("player", x, y)
	p.vocation, p.mana, p.maxMana, p.points, p.storage, p.messages, p.slots = vocation or 20, 1000, 1000, {}, {}, {}, {}
	p.manaSpent, p.speedDelta, p.direction = 0, 0, DIRECTION_NORTH
	p.getVocation = function() return {getId = function() return p.vocation end} end
	p.getMana = function() return p.mana end
	p.getMaxMana = function() return p.maxMana end
	p.addMana = function(_, v) p.mana = math.max(0, math.min(p.maxMana, p.mana + v)) end
	p.addManaSpent = function(_, v) p.manaSpent = p.manaSpent + v end
	p.sendTextMessage = function(_, _, text) p.messages[#p.messages + 1] = text end
	p.sendCancelMessage = function(_, text) p.messages[#p.messages + 1] = text end
	p.getStorageValue = function(_, k) return p.storage[k] or -1 end
	p.setStorageValue = function(_, k, v) p.storage[k] = v end
	p.getSlotItem = function(_, slot) return p.slots[slot] end
	p.getParty = function() return nil end
	p.getBaseSpeed = function() return 360 end
	p.changeSpeed = function(_, d) p.speedDelta = p.speedDelta + d end
	p.getTarget = function() return p.target end
	p.getDirection = function() return p.direction end
	p.setDirection = function(_, d) p.direction = d end
	creatures[p.id] = p
	return p
end

local function clearWorld()
	for id in pairs(creatures) do
		creatures[id] = nil
	end
	walls, pz, combats, effects = {}, {}, {}, {}
end

Game = {}
function Game.getSpectators(pos, _, _, rx1, rx2, ry1, ry2)
	local list = {}
	for _, c in pairs(creatures) do
		if not c.removed and c.pos.z == pos.z and math.abs(c.pos.x - pos.x) <= math.max(rx1, rx2)
				and math.abs(c.pos.y - pos.y) <= math.max(ry1, ry2) then
			list[#list + 1] = c
		end
	end
	table.sort(list, function(a, b) return a.id < b.id end)
	return list
end
function Game.createMonster(name, pos)
	if pz[key(pos.x, pos.y, pos.z)] then
		return nil
	end
	local m = monster(pos.x + 1, pos.y)
	m.monsterName = name
	return m
end

function doTargetCombat(cid, target, combatType, minimum, maximum, effect, origin)
	combats[#combats + 1] = {cid = cid, target = target.id, type = combatType, min = minimum, max = maximum, origin = origin}
	if combatType ~= COMBAT_HEALING then
		target.health = math.max(0, target.health - math.floor(-(minimum + maximum) / 2))
	end
	return true
end

function addEvent(fn, delay, ...)
	events[#events + 1] = {at = clock + (delay or 0), fn = fn, args = {...}}
	return #events
end
function stopEvent() end

-- Przesuwa zegar o ms, wykonujac po kolei zdarzenia, ktore przypadly.
local function run(ms)
	local stop = clock + ms
	while true do
		local best
		for i, e in ipairs(events) do
			if e.at <= stop and (not best or e.at < events[best].at) then
				best = i
			end
		end
		if not best then
			break
		end
		local e = table.remove(events, best)
		clock = math.max(clock, e.at)
		e.fn(table.unpack(e.args))
	end
	clock = stop
end

function Condition(kind, id)
	return {kind = kind, id = id, params = {},
		setParameter = function(self, k, v) self.params[k] = v end,
		setFormula = function(self, a, b, c, d) self.formula = {a, b, c, d} end}
end

function Variant(v)
	return {getNumber = function() return type(v) == "number" and v or 0 end, getPosition = function() return v end}
end

-- ---------------------------------------------------------------- wspolne moduly (atrapy)
SPELL_TREE = {maxPoints = 10}
function SPELL_TREE.treesFor() return {} end
function SPELL_TREE.findNode(_, id) return {id = id} end
function SPELL_TREE.points(p, node) return p.points and p.points[node.id] or 0 end

SPELL_DAMAGE = {values = function() return -100, -200 end}

AURAS = {definitions = {}, active = {}}
function AURAS.register(c) AURAS.definitions[c.name] = c end
function AURAS.isActive(p, name) return AURAS.active[p:getId() .. name] == true end
function AURAS.toggle(p, name)
	local k, def = p:getId() .. name, AURAS.definitions[name]
	if AURAS.active[k] then
		AURAS.active[k] = nil
		if def.onStop then def.onStop(p) end
		return true
	end
	AURAS.active[k] = true
	if def.onStart then def.onStart(p) end
	return true
end

TOTEMS = {kinds = {}, placed = {}}
function TOTEMS.define(k, kind) TOTEMS.kinds[k] = kind end
function TOTEMS.place(owner, k, pos, data)
	local t = monster(pos.x, pos.y)
	t.master = owner
	TOTEMS.placed[#TOTEMS.placed + 1] = {totem = t, owner = owner, kind = k, data = data}
	return t, {data = data}
end
function TOTEMS.clear() end

GROUND_FX = {}
local pendingAim
function GROUND_FX.requestAim(p, k, size, callback) pendingAim = {player = p, key = k, size = size, callback = callback} end
local function aim(pos)
	local pending = pendingAim
	pendingAim = nil
	pending.callback(pending.player, pos)
end

CASTING = {started = {}}
function CASTING.start(p, config, variant, cast)
	CASTING.started[#CASTING.started + 1] = config
	return cast(p, variant)
end

POTIONS = {slots = {12, 14}, minCooldown = 1000, cooldown = 3000, readyAt = {}}
function POTIONS.slotOf(p, item) for _, s in ipairs(POTIONS.slots) do if p.slots[s] == item then return s end end end
function POTIONS.statsOf(item) return item and item.stats end
function POTIONS.cooldownLeft(p, slot)
	local e = POTIONS.readyAt[p.id .. ":" .. slot]
	if not e or e.at <= clock then return 0, 0 end
	return e.at - clock, e.total
end
function POTIONS.startCooldown(p, slot, ms) POTIONS.readyAt[p.id .. ":" .. slot] = {at = clock + ms, total = ms} end
function POTIONS.use(p, item)
	local slot = POTIONS.slotOf(p, item)
	if slot and POTIONS.cooldownLeft(p, slot) == 0 then
		POTIONS.startCooldown(p, slot, item.stats.cooldown)
	end
	return true
end

dofile("data/lib/core/profession_spells.lua")
dofile("data/lib/core/toxic_arrows.lua")
dofile("data/lib/core/rocket_bomb.lua")
dofile("data/lib/core/spells_ranger.lua")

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
local function hitsOn(target)
	local list = {}
	for _, c in ipairs(combats) do
		if c.target == target.id then
			list[#list + 1] = c
		end
	end
	return list
end

-- ---------------------------------------------------------------- rejestracja i liczby
check(PROFESSION_SPELLS.modules.ranger ~= nil, "modul zarejestrowany w PROFESSION_SPELLS")
for _, voc in ipairs({4, 19, 20, 21}) do
	check(PROFESSION_SPELLS.byVocation[voc] == PROFESSION_SPELLS.modules.ranger, "wokacja " .. voc .. " -> Ranger")
end
check(AURAS.definitions["Eagle Eye"] and AURAS.definitions["Nature's Ward"] and AURAS.definitions["Venom Coat"], "trzy aury")
check(TOTEMS.kinds.ranger_grove ~= nil, "totem Healing Grove zdefiniowany")
check(POTIONS.rangerWrapped == true, "POTIONS.use owiniete")

-- wartosci "1 -> 10" z tabel rozpiski
local expected = {
	{1001, "damage", 125, 170}, {1001, "weak", 22, 40}, {1002, "heal", 1.2, 3}, {1003, "damage", 95, 140},
	{1003, "shard", 44, 62}, {1004, "damage", 105, 150}, {1004, "weak", 11, 20}, {1005, "reduction", 2, 20},
	{1005, "weakTime", 0.5, 5}, {1006, "damage", 85, 130}, {1007, "damage", 42, 60}, {1008, "perTile", 1, 5.5},
	{1008, "mana", 1, 10}, {1009, "damage", 200, 290}, {1009, "weak", 15, 33}, {1010, "damage", 28, 46},
	{1011, "trick", 3, 30}, {1012, "duration", 8.5, 13}, {1012, "weak", 22, 40},
	{1101, "damage", 120, 165}, {1101, "bite", 22, 40}, {1102, "life", 35, 80}, {1102, "bite", 32, 50},
	{1103, "damage", 85, 130}, {1103, "root", 1.1, 2}, {1104, "damage", 140, 185}, {1104, "entangled", 33, 60},
	{1105, "regen", 0.6, 1.5}, {1106, "growth", 10, 100}, {1106, "stage", 3, 30}, {1107, "damage", 95, 140},
	{1107, "dot", 11, 20}, {1108, "reduction", 2, 20}, {1108, "speed", 10, 55}, {1109, "duration", 11, 20},
	{1109, "life", 22, 40}, {1110, "bite", 55, 100}, {1111, "root", 0.1, 1}, {1111, "regen", 0.1, 1},
	{1112, "duration", 11, 20}, {1112, "damage", 33, 60},
	{1201, "damage", 115, 160}, {1202, "recovery", 22, 40}, {1203, "poison", 11, 20}, {1203, "interval", 5.5, 10},
	{1204, "damage", 95, 140}, {1205, "recovery", 33, 60}, {1206, "stack", 30, 48}, {1207, "damage", 75, 120},
	{1208, "speed", 1, 10}, {1208, "slow", 12, 30}, {1209, "damage", 130, 175}, {1209, "copy", 55, 100},
	{1210, "damage", 55, 100}, {1211, "poison", 3, 30}, {1211, "duration", 0.2, 2}, {1212, "damage", 55, 100}, {1212, "cooldown", 28, 10},
}
local probe = player(0, 0)
for _, row in ipairs(expected) do
	probe.points = {[row[1]] = 1}
	near(RANGER.value(probe, row[1], row[2]), row[3], row[1] .. " " .. row[2] .. " przy 1 pkt")
	probe.points = {[row[1]] = 10}
	near(RANGER.value(probe, row[1], row[2]), row[4], row[1] .. " " .. row[2] .. " przy 10 pkt")
end
probe.points = {}
eq(RANGER.value(probe, 1001, "damage"), 125, "czar aktywny bez punktow liczy sie jak z 1")
eq(RANGER.passive(probe, 1008, "perTile"), 0, "pasyw bez punktow nic nie daje")
eq(RANGER.steps(4) .. RANGER.steps(5) .. RANGER.steps(10), "012", "+1 przy 5 i 10 punktach")
clearWorld()

-- ---------------------------------------------------------------- Far Shot i Weak Points
local deadeye = player(100, 100, 19)
local far = monster(105, 100)
eq(RANGER.farShotBonus(deadeye, far), 0, "bez Far Shot bez premii")
deadeye.points = {[1008] = 1}
eq(RANGER.farShotBonus(deadeye, far), 4, "Far Shot 1 pkt: 4 kratki ponad pierwsza x 1%")
eq(RANGER.farShotBonus(deadeye, far, 2), 8, "mnoznik 2 podwaja premie")
deadeye.points = {[1008] = 10}
local veryFar = monster(110, 100)
eq(RANGER.farShotBonus(deadeye, veryFar), 33, "najwyzej 6 kratek: 6 x 5.5%")
deadeye.points = {}

eq(RANGER.addWeak(deadeye, far, 2), 2, "dwa Weak Points")
eq(RANGER.addWeak(deadeye, far, 5), 3, "najwyzej 3 na wroga")
clock = clock + 10001
eq(RANGER.weakOf(far), 0, "Weak Points gasna po 10 s")
AURAS.active[deadeye.id .. "Eagle Eye"] = true
deadeye.points = {[1005] = 10}
RANGER.addWeak(deadeye, far, 1)
clock = clock + 14000
eq(RANGER.weakOf(far), 1, "Eagle Eye 10 pkt: Weak Points trwaja 15 s")
clock = clock + 1001
eq(RANGER.weakOf(far), 0, "po 15 s znikaja")
AURAS.active[deadeye.id .. "Eagle Eye"] = nil
deadeye.points = {}

-- Power Shot: Weak Point zjedzony, +20% bazowo +22% z czaru, zwrot many
RANGER.addWeak(deadeye, far, 1)
check(RANGER.castSpell(1001, deadeye, Variant(far.id)), "Power Shot poszedl")
local h = hitsOn(far)[1]
eq(h.min, math.floor(-100 * 125 / 100 * 1.42), "Power Shot z Weak Pointem: 125% x 1.42")
eq(RANGER.weakOf(far), 0, "Weak Point zjedzony")
deadeye.mana = 900
run(200)
eq(deadeye.mana, 908, "zwrot many Power Shot")
combats = {}
RANGER.castSpell(1001, deadeye, Variant(far.id))
eq(hitsOn(far)[1].min, -125, "bez Weak Pointa zwykle 125%")

-- Hunter's Mark: Weak Point od razu i co 4 s, leczenie za zjedzone
clearWorld()
deadeye = player(100, 100, 19)
far = monster(103, 100)
RANGER.castSpell(1002, deadeye, Variant(far.id))
eq(RANGER.weakOf(far), 1, "Hunter's Mark daje Weak Point od razu")
run(4000)
eq(RANGER.weakOf(far), 2, "i kolejny po 4 s")
deadeye.health = 500
eq(RANGER.consumeWeak(deadeye, far, "all"), 2, "zjedzone 2")
eq(deadeye.health, 500 + math.floor(1000 * 1.2 * 2 / 100), "leczenie 1.2% maks. zycia za Weak Point")
run(12000)
eq(RANGER.weakOf(far), 2, "znak dawal Weak Points jeszcze po 8 i 12 s")
run(20000)
eq(RANGER.weakOf(far), 0, "po 15 s znak juz nic nie dodaje, stare gasna")

-- ---------------------------------------------------------------- sztuczki pociskow
clearWorld()
deadeye = player(100, 100, 19)
local main = monster(104, 100)
local s1, s2, s3 = monster(105, 101), monster(106, 100), monster(104, 103)
local farAway = monster(109, 100)
RANGER.castSpell(1003, deadeye, Variant(main.id))
eq(#hitsOn(main), 1, "Split Arrow trafia cel")
eq(#hitsOn(s1) + #hitsOn(s2) + #hitsOn(s3), 2, "1 pkt: 2 odlamki do innych wrogow")
eq(#hitsOn(farAway), 0, "odlamki tylko w 4 kratkach od celu")
eq(hitsOn(s1)[1].min, -44, "odlamek 44% obrazen")
eq(RANGER.recentTrick(deadeye), "split", "Barrage zapamietuje rozszczepienie")
combats = {}
deadeye.points = {[1003] = 5, [1011] = 5}
RANGER.castSpell(1003, deadeye, Variant(main.id))
eq(#hitsOn(s1) + #hitsOn(s2) + #hitsOn(s3), 3, "5 pkt + Fletcher's Craft: tyle odlamkow, ilu wrogow (4 mozliwe)")
eq(hitsOn(s1)[1].min, math.floor(-100 * 52 / 100 * 1.15), "odlamek z premia Fletcher's Craft 15%")
deadeye.points = {}

-- Piercing Shot: linia; Weak Points pierwszego wroga wzmacniaja tych z tylu
clearWorld()
deadeye = player(100, 100, 19)
local p1, p2, p3 = monster(102, 100), monster(104, 100), monster(107, 100)
local beyond = monster(108, 100)
local aside = monster(103, 102)
RANGER.addWeak(deadeye, p1, 2)
RANGER.castSpell(1004, deadeye, Variant(p2.id))
eq(CASTING.started[#CASTING.started].time, 400, "Piercing Shot: 0.4 s rzucania")
eq(#hitsOn(p1) + #hitsOn(p2) + #hitsOn(p3), 3, "Piercing Shot przebija trzech wrogow na linii (7 kratek)")
eq(#hitsOn(beyond), 0, "8. kratka juz poza linia")
eq(#hitsOn(aside), 0, "wrog obok linii nietrafiony")
eq(hitsOn(p1)[1].min, math.floor(-100 * 105 / 100 * 1.4), "pierwszy: 2 Weak Points x 20%")
eq(hitsOn(p2)[1].min, math.floor(-100 * 105 / 100 * 1.22), "za nim: +2 x 11%")
eq(RANGER.weakOf(p1), 0, "Piercing Shot zjada wszystkie Weak Points")

-- Ricochet: 3 odbicia przy 1 pkt, Weak Point dodaje odbicie
clearWorld()
deadeye = player(100, 100, 19)
local chain = {}
for i = 1, 7 do
	chain[i] = monster(102 + i * 2, 100)
end
RANGER.castSpell(1006, deadeye, Variant(chain[1].id))
local hitCount = 0
for i = 1, 7 do
	hitCount = hitCount + #hitsOn(chain[i])
end
eq(hitCount, 4, "Ricochet: cel + 3 odbicia")
combats = {}
RANGER.addWeak(deadeye, chain[2], 1)
RANGER.addWeak(deadeye, chain[3], 1)
RANGER.castSpell(1006, deadeye, Variant(chain[1].id))
hitCount = 0
for i = 1, 7 do
	hitCount = hitCount + #hitsOn(chain[i])
end
eq(hitCount, 6, "dwa Weak Points po drodze = 2 odbicia wiecej")

-- Barrage: 4 strzaly w 1 s, kopiuje odbicie; krok przerywa
combats = {}
RANGER.rememberTrick(deadeye, "bounce")
RANGER.castSpell(1007, deadeye, Variant(chain[1].id))
eq(#hitsOn(chain[1]), 1, "pierwsza strzala od razu")
run(1000)
eq(#hitsOn(chain[1]), 4, "4 strzaly w 1 s")
check(#hitsOn(chain[2]) >= 4, "kazda strzala odbija sie raz (ostatnia sztuczka: Ricochet)")
combats = {}
RANGER.castSpell(1007, deadeye, Variant(chain[1].id))
deadeye.pos = Position(100, 101, 7)
run(1000)
eq(#hitsOn(chain[1]), 1, "krok przerywa salwe")
check(deadeye.messages[#deadeye.messages]:find("interrupted") ~= nil, "komunikat o przerwaniu")

-- Rain of Arrows: celownik, mana i cooldown po kliknieciu, 6 uderzen, Weak Point raz na rzut
clearWorld()
deadeye = player(100, 100, 19)
local r1, r2 = monster(105, 100), monster(106, 101)
local ricochetTarget = monster(109, 100)
local outside = monster(111, 100)
-- Rocket Bomb (dawniej Snipe): celownik 5x5, ogien, zjada Weak Points
do
	local rb = monster(100, 105)
	local rbFar = monster(100, 108)
	RANGER.addWeak(deadeye, rb, 2)
	check(RANGER.castSpell(1009, deadeye, Variant(0)), "Rocket Bomb prosi o celownik")
	eq(pendingAim.size, 5, "Rocket Bomb: celownik 5x5")
	aim(Position(100, 105, 7))
	eq(deadeye.mana, 965, "Rocket Bomb: -35 many po kliknieciu")
	local rcd = deadeye.conditions[11009]
	check(rcd and rcd.params[CONDITION_PARAM_TICKS] == 10000, "Rocket Bomb: cooldown 10 s")
	eq(#hitsOn(rb), 0, "rakieta jeszcze leci")
	run(300)
	local h = hitsOn(rb)
	check(#h == 1 and h[1].type == COMBAT_FIREDAMAGE, "Rocket Bomb: jedno trafienie ogniem")
	eq(#hitsOn(rbFar), 0, "Rocket Bomb: poza 5x5 bez obrazen")
	eq(RANGER.weakOf(rb), 0, "Rocket Bomb zjada Weak Points")
	rb:remove(); rbFar:remove()
	deadeye = player(100, 100, 19)
end
check(RANGER.castSpell(1010, deadeye, Variant(0)), "Rain of Arrows prosi o celownik")
eq(pendingAim.size, 5, "celownik 5x5")
eq(deadeye.mana, 1000, "mana jeszcze nie zeszla")
aim(Position(105, 100, 7))
eq(deadeye.mana, 955, "po kliknieciu -45 many")
local cd = deadeye.conditions[11010]
check(cd and cd.kind == CONDITION_SPELLCOOLDOWN and cd.params[CONDITION_PARAM_TICKS] == 12000, "cooldown 12 s na spellid 11010")
run(3000)
eq(#hitsOn(r1), 6, "6 uderzen w 3 s")
eq(#hitsOn(ricochetTarget), 6, "rykoszet do wroga 2 kratki za obszarem")
eq(#hitsOn(outside), 0, "dalej rykoszet nie siega")
eq(RANGER.weakOf(r2), 1, "jeden Weak Point na rzut")

-- Perfect Aim: kazde trafienie zostawia Weak Point, strzaly odbijaja sie do 2 wrogow
clearWorld()
deadeye = player(100, 100, 19)
main = monster(103, 100)
s1, s2, s3 = monster(104, 101), monster(105, 102), monster(106, 103)
RANGER.castSpell(1012, deadeye)
RANGER.castSpell(1001, deadeye, Variant(main.id))
eq(#hitsOn(s1) + #hitsOn(s2) + #hitsOn(s3), 2, "Perfect Aim: Power Shot odbija sie do 2 wrogow")
eq(RANGER.weakOf(main), 1, "trafienie zostawia Weak Point")
eq(RANGER.farShotBonus(deadeye, main), 0, "bez Far Shot Perfect Aim nie daje premii z odleglosci")
deadeye.points = {[1008] = 1}
eq(RANGER.farShotBonus(deadeye, main), 6, "z Far Shot: kazdy cel jak z 7 kratek")
clock = clock + 9000
check(not RANGER.buffActive(deadeye, "perfectAim"), "Perfect Aim 1 pkt trwa 8.5 s")

-- ---------------------------------------------------------------- trucizna w stosach
clearWorld()
local pathfinder = player(100, 100, 21)
local victim = monster(102, 100)
eq(RANGER.stackFromHit(pathfinder, 150), 9, "stos: 30% z 150 przez 5 s = 9 na sekunde")
eq(RANGER.addPoison(pathfinder, victim, 150, 2), 2, "dwa stosy")
run(1000)
eq(#hitsOn(victim), 1, "tick: jedno trafienie na wlasciciela")
eq(hitsOn(victim)[1].min, -18, "2 stosy x 9")
eq(hitsOn(victim)[1].type, COMBAT_EARTHDAMAGE, "trucizna = obrazenia ziemi")
eq(hitsOn(victim)[1].origin, ORIGIN_CONDITION, "origin = stan")
run(4000)
eq(#hitsOn(victim), 5, "5 tickow")
run(2000)
eq(#hitsOn(victim), 5, "potem stosy znikaja")
eq(RANGER.poisonOf(victim), 0, "brak stosow")
check(RANGER.state.poison[victim.id] == nil, "wpis trucizny sprzatniety")

RANGER.addPoison(pathfinder, victim, 10, 10)
RANGER.addPoison(pathfinder, victim, 1000, 1)
eq(RANGER.poisonOf(victim), 10, "najwyzej 10 stosow")
local strongest = 0
for _, s in ipairs(RANGER.state.poison[victim.id].stacks) do
	strongest = math.max(strongest, s.perTick)
end
eq(strongest, 60, "mocny stos wyparl najslabszy")
pathfinder.points = {[1211] = 10}
eq(RANGER.maxStacks(pathfinder), 20, "Virulence 10 pkt: 20 stosow")
eq(RANGER.poisonTicks(pathfinder), 7, "Virulence 10 pkt: +2 s")
eq(RANGER.stackFromHit(pathfinder, 150), 12, "Virulence +30%: 9 -> 11.7 -> 12")
pathfinder.points = {[1211] = 5}
eq(RANGER.maxStacks(pathfinder), 15, "Virulence 5 pkt: 15 stosow")
pathfinder.points = {}
run(8000)

-- Caustic Cloud: stosy nie wygasaja w chmurze
clearWorld()
pathfinder = player(100, 100, 21)
victim = monster(104, 100)
RANGER.addFlask(pathfinder, 2, true)
RANGER.castSpell(1206, pathfinder)
eq(pendingAim.size, 7, "Caustic Cloud: celownik szerszy o 2 ladunki")
aim(Position(104, 100, 7))
eq(RANGER.flaskOf(pathfinder), 0, "chmura zuzyla 2 ladunki")
eq(RANGER.state.zones[pathfinder.id][1].radius, 3, "chmura 7x7")
check(RANGER.inCloud(Position(106, 102, 7)) and not RANGER.inCloud(Position(108, 100, 7)), "zasieg chmury")
RANGER.zonesTick(pathfinder)
eq(RANGER.poisonOf(victim), 1, "wrog w chmurze dostaje stos")
run(5000)
check(RANGER.poisonOf(victim) >= 1, "w chmurze stosy nie wygasaja po 5 s")
victim.pos = Position(110, 100, 7)
run(6000)
eq(RANGER.poisonOf(victim), 0, "poza chmura wygasaja")

-- Plague Arrow: kopia 3 najnowszych stosow na sasiada
clearWorld()
pathfinder = player(100, 100, 21)
victim = monster(103, 100)
local neighbour = monster(105, 100)
RANGER.castSpell(1209, pathfinder, Variant(victim.id))
eq(RANGER.poisonOf(victim), 2, "Plague Arrow: 2 stosy")
check(RANGER.isPlagued(victim), "cel zarazony")
run(2000)
eq(RANGER.poisonOf(neighbour), 2, "po 2 s sasiad dostaje kopie stosow")
check(RANGER.isPlagued(neighbour), "i tez jest zarazony")
local copied = RANGER.state.poison[neighbour.id].stacks[1].perTick
local original = RANGER.stackFromHit(pathfinder, 195)
eq(copied, math.max(1, math.floor(original * 55 / 100)), "kopia 55% sily")
run(20000)

-- Poison Spray: stozek 3 kratek, stosy = liczba trafionych
clearWorld()
pathfinder = player(100, 100, 21)
local c1, c2, c3 = monster(100, 99), monster(101, 98), monster(98, 97)
local behind = monster(100, 102)
pathfinder.direction = DIRECTION_NORTH
RANGER.castSpell(1207, pathfinder)
eq(#RANGER.coneTiles(Position(100, 100, 7), DIRECTION_NORTH, 3), 9, "stozek 1 + 3 + 5 kratek")
eq(#hitsOn(c1) + #hitsOn(c2) + #hitsOn(c3), 3, "trzech w stozku")
eq(#hitsOn(behind), 0, "z tylu nic")
eq(RANGER.poisonOf(c1), 3, "kazdy dostaje 3 stosy (3 trafionych)")
eq(hitsOn(c1)[1].type, COMBAT_EARTHDAMAGE, "Poison Spray to trucizna")
run(10000)

-- ---------------------------------------------------------------- pnacza
clearWorld()
local warden = player(100, 100, 20)
local rooted = monster(103, 100)
check(RANGER.entangle(warden, rooted, 1000), "oplatanie")
local para = rooted.conditions[11103]
check(para and para.kind == CONDITION_PARALYZE and para.formula[1] == -1, "paraliz do zera szybkosci")
eq(para.params[CONDITION_PARAM_TICKS], 1000, "1 s")
warden.points = {[1111] = 10}
RANGER.entangle(warden, rooted, 1000)
eq(rooted.conditions[11103].params[CONDITION_PARAM_TICKS], 2000, "Deep Roots 10 pkt: +1 s")
check(RANGER.isEntangled(rooted), "oplatany")
clock = clock + 2001
check(not RANGER.isEntangled(rooted), "po czasie wolny")
rooted.immune = true
check(not RANGER.entangle(warden, rooted, 1000), "odporny na paraliz nie da sie oplatac")
rooted.immune = nil
warden.points = {}

RANGER.castSpell(1103, warden)
eq(pendingAim.size, 3, "Entangle: celownik 3x3")
local besideRooted = monster(104, 101)
aim(Position(103, 100, 7))
check(RANGER.isEntangled(rooted) and RANGER.isEntangled(besideRooted), "Entangle oplata wszystkich w 3x3")
eq(warden.mana, 984, "Entangle kosztuje 16 many")
pz[key(100, 100, 7)] = true
RANGER.castSpell(1103, warden)
aim(Position(103, 100, 7))
eq(warden.mana, 984, "ze strefy ochronnej czar bojowy z celownikiem nie idzie")
pz = {}

-- ---------------------------------------------------------------- towarzysz
clearWorld()
warden = player(100, 100, 20)
check(RANGER.castSpell(1102, warden, Variant(warden.id)), "Call of the Wild")
local wolf = RANGER.companionOf(warden)
check(wolf ~= nil and wolf.monsterName == "Ranger Companion", "towarzysz przywolany")
eq(wolf.master, warden, "jest przywolaniem gracza")
check(wolf.events.RangerCompanionHealth and wolf.events.RangerCompanionDeath, "zdarzenia towarzysza")
eq(warden.storage[RANGER.storage.called], 1, "storage: przywolany")
eq(wolf.maxHealth, 350, "Wolf: 35% zycia gracza")
eq(wolf.outfit.lookType, 27, "wyglad wilka")
eq(wolf.name, "Wolf", "nazwa Wolf")

local prey = monster(102, 100)
local p, pt, sec = RANGER.onDealDamage(warden, prey, 15, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_SPELL, wolf)
check(p >= 32 and p <= 64, "ugryzienie z broni gracza: 32% z 100-200 (jest " .. p .. ")")
eq(pt, COMBAT_PHYSICALDAMAGE, "ugryzienie fizyczne")
eq(RANGER.growthOf(warden), 1, "+1 Growth za trafienie")
p = RANGER.onDealDamage(warden, prey, 15, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_SPELL, warden)
eq(p, 15, "trafienie samego gracza bez zmian")

RANGER.castSpell(1101, warden, Variant(prey.id))
eq(wolf.target, prey, "Thorn Shot: towarzysz rusza na cel")
p = RANGER.onDealDamage(warden, prey, 15, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_SPELL, wolf)
check(p >= math.floor(32 * 1.22) and p <= math.floor(64 * 1.22), "nastepne ugryzienie +22% (jest " .. p .. ")")
p = RANGER.onDealDamage(warden, prey, 15, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_SPELL, wolf)
check(p <= 64, "tylko jedno ugryzienie wzmocnione")

warden.storage[RANGER.storage.growth] = 149
RANGER.addGrowth(warden, 1)
eq(RANGER.stageOf(RANGER.growthOf(warden)), 2, "150 Growth = Dire Wolf")
eq(wolf.outfit.lookType, 3, "wyglad Dire Wolf")
eq(wolf.maxHealth, math.floor(1000 * 35 * 1.25 / 100), "+25% zycia za etap")
warden.points = {[1106] = 10}
near(RANGER.stageMultiplier(warden), 1.55, "Primal Growth 10 pkt: +30% za etap ponad bazowe 25%")
local before = RANGER.growthOf(warden)
RANGER.addGrowth(warden, 5)
eq(RANGER.growthOf(warden) - before, 10, "Primal Growth 10 pkt: Growth 2x szybciej")
warden.points = {}
warden.storage[RANGER.storage.growth] = 400
RANGER.updateCompanion(warden, true)
eq(wolf.name, "Great Bear", "400 Growth = Great Bear")
check(RANGER.companionSwipes(warden), "Great Bear trafia 3x3")
local side = monster(101, 101)
local swiped = RANGER.swipe(warden.id, prey.id, 40)
eq(swiped, 1, "zamach trafia wroga obok towarzysza")

-- smierc: -10% Growth bez cofania etapu, przywolanie po 30 s
warden.storage[RANGER.storage.growth] = 420
check(RANGER.companionDeath(wolf), "smierc towarzysza")
eq(RANGER.growthOf(warden), 400, "420 - 10% = 378, ale etap Great Bear trzyma 400")
eq(warden.storage[RANGER.storage.called], 0, "storage: nieprzywolany")
wolf.removed = true
check(not RANGER.castSpell(1102, warden, Variant(warden.id)), "przed 30 s nie da sie przywolac")
clock = clock + 30001
check(RANGER.castSpell(1102, warden, Variant(warden.id)), "po 30 s znowu")
wolf = RANGER.companionOf(warden)
eq(wolf.maxHealth, math.floor(1000 * 35 * 1.5 / 100), "Great Bear: +50% zycia")

-- Pounce: za daleko / oplatany cel dostaje wiecej i jest uwolniony
local distant = monster(110, 100)
check(not RANGER.castSpell(1104, warden, Variant(distant.id)), "Pounce: cel 9 kratek od towarzysza - za daleko")
local pounced = monster(104, 102)
RANGER.entangle(warden, pounced, 2000)
combats = {}
check(RANGER.castSpell(1104, warden, Variant(pounced.id)), "Pounce")
check(math.max(math.abs(wolf.pos.x - 104), math.abs(wolf.pos.y - 102)) <= 1, "towarzysz skoczyl obok celu")
local pounceHit = hitsOn(pounced)[1]
eq(pounceHit.min, math.floor(-100 * 140 / 100 * 1.5 * 1.33), "140% x etap 1.5 x oplatany +33%")
check(not RANGER.isEntangled(pounced), "Pounce uwalnia z pnaczy")

-- Nature's Ward i Heart of the Forest
RANGER.castSpell(1108, warden)
check(warden.conditions[41108] and warden.conditions[41108].params[CONDITION_PARAM_STAT_MAXMANAPOINTSPERCENT] == 80,
	"Nature's Ward rezerwuje 20% many")
wolf.pos = Position(101, 100, 7)
near(RANGER.takenFactor(warden, COMBAT_PHYSICALDAMAGE, ORIGIN_MELEE), 0.98, "towarzysz blisko: -2%")
local cp = RANGER.companionHealthChange(wolf, prey, 100, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE)
eq(cp, 98, "towarzysz tez -2%")
wolf.pos = Position(105, 100, 7)
near(RANGER.takenFactor(warden, COMBAT_PHYSICALDAMAGE, ORIGIN_MELEE), 1, "towarzysz daleko: bez redukcji")
check(RANGER.natureWardTick(warden) and wolf.conditions[21108] ~= nil, "daleko: towarzysz biegnie szybciej")
RANGER.castSpell(1108, warden)
check(warden.conditions[41108] == nil, "zgaszenie oddaje mane")
RANGER.castSpell(1112, warden)
wolf.health = 50
cp = RANGER.companionHealthChange(wolf, prey, 500, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE)
eq(cp, 49, "Heart of the Forest: towarzysz nie ginie")
wolf.pos = Position(103, 100, 7)
prey.pos = Position(120, 120, 7)
side.pos = Position(121, 121, 7)
local vineTarget = monster(104, 100)
combats = {}
eq(RANGER.heartTick(warden), 1, "pnacza wokol towarzysza")
check(RANGER.isEntangled(vineTarget), "i oplatanie")

-- Strangling Briars, Spirit Bear, Wild Fury, Deep Roots
combats = {}
check(RANGER.castSpell(1107, warden, Variant(0)), "Strangling Briars")
check(RANGER.isEntangled(vineTarget) and #hitsOn(vineTarget) == 1, "5x5 wokol towarzysza: obrazenia i oplatanie")
run(1000)
eq(#hitsOn(vineTarget), 2, "obrazenia co sekunde oplatania")
RANGER.castSpell(1109, warden, Variant(0))
eq(wolf.name, "Spirit Bear", "Spirit Bear")
check(RANGER.buffActive(warden, "spirit"), "buff trwa")
clock = clock + 21000
check(RANGER.buffActive(warden, "spirit"), "Great Bear: dwa razy dluzej (22 s)")
clock = clock + 1001
RANGER.secondTick(warden)
eq(wolf.name, "Great Bear", "po czasie z powrotem Great Bear")
RANGER.castSpell(1110, warden)
local furyTarget = monster(104, 103)
combats = {}
RANGER.castSpell(1101, warden, Variant(furyTarget.id))
eq(#hitsOn(furyTarget), 2, "Wild Fury: strzala + ugryzienie towarzysza")
warden.points = {[1111] = 10}
RANGER.entangle(warden, furyTarget, 3000)
warden.health = 500
eq(RANGER.deepRootsTick(warden), 1, "Deep Roots: jeden oplatany w 5 kratkach")
eq(warden.health, 510, "regeneracja 1% za oplatanego")
warden.points = {}

-- Healing Grove: totem leczy i oplata raz
RANGER.castSpell(1105, warden)
eq(pendingAim.size, 1, "Healing Grove: celownik punktowy")
aim(Position(108, 108, 7))
eq(#TOTEMS.placed, 0, "dalej niz 5 kratek nie posadzi")
RANGER.castSpell(1105, warden)
aim(Position(102, 102, 7))
local grove = TOTEMS.placed[1]
check(grove and grove.kind == "ranger_grove", "sadzonka posadzona")
warden.health = 500
wolf.pos = Position(103, 103, 7)
wolf.health = 100
local groveEnemy = monster(103, 102)
local entry = {data = grove.data}
eq(RANGER.groveTick(grove.totem, warden, entry), 2, "leczy gracza i towarzysza w 3 kratkach")
eq(warden.health, 506, "0.6% maks. zycia gracza")
eq(wolf.health, 100 + math.floor(wolf.maxHealth * 1.2 / 100), "towarzysz 2x tyle")
check(RANGER.isEntangled(groveEnemy), "wrog w 2 kratkach oplatany")
clock = clock + 2000
RANGER.groveTick(grove.totem, warden, entry)
check(not RANGER.isEntangled(groveEnemy), "drugi raz tego samego nie oplata")

-- reset punktow w Call of the Wild: towarzysz odchodzi
warden.points = {[1102] = 0}
SPELL_TREE.points = function(pl, node)
	if pl == warden and node.id == 1102 then return 0 end
	return pl.points and pl.points[node.id] or 0
end
RANGER.refresh(warden)
check(RANGER.companionOf(warden) == nil and warden.storage[RANGER.storage.called] == 0, "bez punktow towarzysz odchodzi")
SPELL_TREE.points = function(pl, node) return pl.points and pl.points[node.id] or 0 end
-- po logowaniu (storage: przywolany) wraca sam, ale nie w strefie ochronnej
warden.points = {[1102] = 1}
warden.storage[RANGER.storage.called] = 1
pz[key(100, 100, 7)] = true
RANGER.secondTick(warden)
check(RANGER.companionOf(warden) == nil, "w strefie ochronnej nie wraca")
pz = {}
RANGER.secondTick(warden)
check(RANGER.companionOf(warden) ~= nil, "poza strefa wraca sam")
warden.points = {}
run(30000)

-- ---------------------------------------------------------------- Eagle Eye
clearWorld()
deadeye = player(100, 100, 19)
RANGER.castSpell(1005, deadeye)
check(deadeye.conditions[41005] and deadeye.conditions[41005].params[CONDITION_PARAM_STAT_MAXMANAPOINTSPERCENT] == 85,
	"Eagle Eye rezerwuje 15% many")
local close = monster(103, 100)
near(RANGER.takenFactor(deadeye, COMBAT_PHYSICALDAMAGE, ORIGIN_RANGED), 0.98, "nikt w 2 kratkach: -2%")
close.pos = Position(102, 100, 7)
near(RANGER.takenFactor(deadeye, COMBAT_PHYSICALDAMAGE, ORIGIN_RANGED), 1, "wrog w 2 kratkach: bez redukcji")
local tp = RANGER.onTakeDamage(deadeye, close, 100, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE)
eq(tp, 100, "hak obrazen bez zmian, gdy wrog blisko")
RANGER.castSpell(1005, deadeye)

-- ---------------------------------------------------------------- Flask Charges i mikstury
clearWorld()
pathfinder = player(100, 100, 21)
pathfinder.points = {[1201] = 1}
local potion = {stats = {health = {100, 200}, mana = nil, cooldown = 3000}}
pathfinder.slots[12] = potion
POTIONS.use(pathfinder, potion)
eq(RANGER.flaskOf(pathfinder), 1, "lyk z pola daje Flask Charge")
POTIONS.use(pathfinder, potion)
eq(RANGER.flaskOf(pathfinder), 1, "lyk na cooldownie nic nie daje")
clock = clock + 3001
RANGER.castSpell(1202, pathfinder)
pathfinder.health = 500
POTIONS.use(pathfinder, potion)
eq(RANGER.flaskOf(pathfinder), 3, "Herbal Draught: +2 ladunki")
eq(pathfinder.health, 500 + math.floor(150 * 0.22), "Herbal Draught: +22% odnowienia")
near(RANGER.takenFactor(pathfinder, COMBAT_EARTHDAMAGE, ORIGIN_CONDITION), 0.5, "trucizna z warunku o polowe")
near(RANGER.takenFactor(pathfinder, COMBAT_EARTHDAMAGE, ORIGIN_SPELL), 1, "czar trucizny bez zmian")
local deadeyeDrinker = player(90, 90, 19)
deadeyeDrinker.slots[12] = {stats = potion.stats}
POTIONS.use(deadeyeDrinker, deadeyeDrinker.slots[12])
eq(RANGER.flaskOf(deadeyeDrinker), 0, "ladunki tylko dla Pathfindera")

-- Venom Coat: wymaga ladunku, pije 1 co 5.5 s
check(RANGER.castSpell(1203, pathfinder), "Venom Coat")
local target = monster(103, 100)
combats = {}
RANGER.castSpell(1201, pathfinder, Variant(target.id))
eq(RANGER.poisonOf(target), 2, "Toxic Arrow 1 stos + 1 z Venom Coat")
check(RANGER.venomTick(pathfinder), "tick przed czasem nic nie pije")
clock = clock + 5500
check(RANGER.venomTick(pathfinder), "po 5.5 s pije ladunek")
eq(RANGER.flaskOf(pathfinder), 2, "zostaly 2")
RANGER.state.flask[pathfinder.id] = 0
clock = clock + 5500
check(not RANGER.venomTick(pathfinder), "bez ladunkow aura gasnie")
AURAS.active[pathfinder.id .. "Venom Coat"] = nil
check(not RANGER.castSpell(1203, pathfinder), "bez ladunku sie nie wlaczy")

-- Alchemist's Flask: kopia mikstury, cooldown pola, leczenie, stosy, ladunek
clock = clock + 3001
pathfinder.health = 500
local flaskTarget = monster(104, 100)
check(RANGER.castSpell(1205, pathfinder), "Alchemist's Flask prosi o celownik")
aim(Position(103, 100, 7))
check(POTIONS.cooldownLeft(pathfinder, 12) > 0, "pole dostaje cooldown")
eq(RANGER.poisonOf(flaskTarget), 2, "wrog w 3x3: 2 stosy")
eq(RANGER.flaskOf(pathfinder), 1, "+1 Flask Charge")
eq(pathfinder.health, 500, "gracz poza 3x3 nie leczony")
clock = clock + 3001
RANGER.castSpell(1205, pathfinder)
aim(Position(101, 100, 7))
eq(pathfinder.health, 500 + math.floor(150 * 0.33), "gracz w 3x3: 33% mikstury")
clock = clock + 3001
pathfinder.slots[12] = nil
check(not RANGER.castSpell(1205, pathfinder), "bez mikstury w polu nie ma czym rzucic")
pathfinder.slots[12] = potion

-- Hail of Vials: wszystkie ladunki jako fiolki
RANGER.state.flask[pathfinder.id] = 3
combats = {}
check(RANGER.castSpell(1210, pathfinder, Variant(0)), "Hail of Vials")
run(1000)
local vials = 0
for _, c in ipairs(combats) do
	if c.origin == ORIGIN_SPELL then
		vials = vials + 1
	end
end
eq(vials, 3, "3 ladunki = 3 fiolki")
eq(RANGER.flaskOf(pathfinder), 0, "ladunki wydane")
check(not RANGER.castSpell(1210, pathfinder, Variant(0)), "bez ladunkow nie rzuci")

-- Rain of Toxic Arrows: celownik 8x8, strzaly wg punktow (3 przy 1 pkt), kazda bije i daje stos trucizny
RANGER.state.flask[pathfinder.id] = 2
pathfinder.points[1212] = 1
pathfinder.mana = 500
local burst = monster(101, 101)
local outside = monster(110, 110)
effects = {}
check(RANGER.castSpell(1212, pathfinder), "Rain of Toxic Arrows prosi o celownik")
eq(pendingAim.size, 8, "Rain of Toxic Arrows: celownik 8x8")
aim(Position(101, 101, 7))
local rain = 0
for _, e in ipairs(effects) do if e.e == 979 then rain = rain + 1 end end
eq(rain, 3, "3 lucznikow strzela")
eq(pathfinder.conditions[11212].params[CONDITION_PARAM_TICKS], 28000, "cooldown 28 s przy 1 pkt")
pathfinder.points[1212] = 10
eq(RANGER.value(pathfinder, 1212, "cooldown"), 10, "cooldown 10 s przy 10 pkt")
pathfinder.points[1212] = 1
eq(RANGER.poisonOf(burst), 0, "strzaly jeszcze leca")
run(2000)
local fallen = 0
for _, e in ipairs(effects) do if e.e == 978 then fallen = fallen + 1 end end
eq(fallen, 3, "1 pkt: 3 strzaly")
check(RANGER.poisonOf(burst) >= 1, "potwor w obszarze trafiony: stos trucizny")
eq(RANGER.poisonOf(outside), 0, "potwor poza obszarem nietkniety")
eq(RANGER.flaskOf(pathfinder), 2, "ladunki flaszek nie schodza")

-- zabicie zatrutego wroga daje ladunek (raz na sekunde)
RANGER.state.flask[pathfinder.id] = 0
RANGER.state.buffs[pathfinder.id] = nil
RANGER.onKill(pathfinder, burst)
eq(RANGER.flaskOf(pathfinder), 1, "zatruty wrog zabity: +1 ladunek")
RANGER.onKill(pathfinder, burst)
eq(RANGER.flaskOf(pathfinder), 1, "drugi w tej samej sekundzie nic")
run(20000)

-- Swift Stride: odskok od celu
clearWorld()
pathfinder = player(100, 100, 21)
target = monster(102, 100)
local path = RANGER.stridePath(pathfinder, target)
eq(#path, 3, "3 kratki")
eq(path[3].x .. "," .. path[3].y, "97,100", "w strone od celu")
walls[key(98, 100, 7)] = true
eq(#RANGER.stridePath(pathfinder, target), 1, "sciana zatrzymuje odskok")
walls = {}
RANGER.castSpell(1204, pathfinder, Variant(target.id))
run(500)
eq(pathfinder.pos.x, 97, "po odskoku 3 kratki dalej")
eq(RANGER.poisonOf(target), 1, "strzala ze stosem trucizny")
run(10000)

-- Trailblazer: szybkosc i slad
clearWorld()
pathfinder = player(100, 100, 21)
pathfinder.points = {[1208] = 10}
RANGER.refresh(pathfinder)
eq(pathfinder.speedDelta, 36, "+10% szybkosci (changeSpeed)")
RANGER.refresh(pathfinder)
eq(pathfinder.speedDelta, 36, "drugi refresh nie dodaje drugi raz")
RANGER.trailSample(pathfinder)
pathfinder.pos = Position(103, 100, 7)
RANGER.trailSample(pathfinder)
local walker = monster(101, 100)
eq(RANGER.trailTick(pathfinder), 1, "wrog na sladzie")
eq(RANGER.poisonOf(walker), 1, "dostaje stos")
check(walker.conditions[21208] and walker.conditions[21208].formula[1] == -0.3, "i spowolnienie 30%")
clock = clock + 3001
eq(RANGER.trailTick(pathfinder), 0, "slad znika po 3 s")
pathfinder.points = {}
RANGER.refresh(pathfinder)
eq(pathfinder.speedDelta, 0, "bez punktow szybkosc wraca")
RANGER.forget(pathfinder.id)
run(10000)

-- ---------------------------------------------------------------- forget
deadeye = player(100, 100, 19)
RANGER.castSpell(1012, deadeye)
RANGER.addFlask(deadeye, 3, true)
RANGER.forget(deadeye.id)
check(not RANGER.buffActive(deadeye, "perfectAim") and RANGER.flaskOf(deadeye) == 0, "forget czysci buffy i ladunki")

-- ---------------------------------------------------------------- spells.xml, blok i drzewko
local block = assert(io.open("data/spells/blocks/ranger.xml")):read("a")
local xml = assert(io.open("data/spells/spells.xml")):read("a")
dofile("data/lib/core/spelltree.lua")
local levels = {1, 1, 6, 12, 12, 18, 24, 24, 30, 36, 36, 42}
local active = 0
for id, name in pairs(RANGER.spells) do
	local tree = SPELL_TREE.trees[4][math.floor(id / 100) - 9]
	eq(tree.spells[id % 100], name, "nazwa " .. id .. " jak w SPELL_TREE.trees[4]")
	local tag = block:match('(<instant[^>]-name="' .. name:gsub("%p", "%%%0") .. '"[^>]->)')
	if RANGER.passives[id] then
		check(tag == nil, name .. ": pasyw bez wpisu")
		check(RANGER.casts[id] == nil, name .. ": pasyw bez rzucania")
	else
		active = active + 1
		check(tag ~= nil, name .. ": wpis w bloku")
		check(RANGER.casts[id] ~= nil, name .. ": jest RANGER.casts")
		if tag then
			eq(tonumber(tag:match('spellid="(%d+)"')), 10000 + id, name .. ": spellid = 10000 + id")
			eq(tag:match('words="([^"]+)"'), name:lower(), name .. ": slowa = nazwa malymi literami")
			eq(tonumber(tag:match('level="(%d+)"')), levels[id % 100], name .. ": level rzedu")
			check(tag:match('needlearn="0"') ~= nil, name .. ": needlearn=0")
			local cost = RANGER.costs[id]
			if cost.aim or cost.mana == 0 then
				eq(tonumber(tag:match('mana="(%d+)"')), 0, name .. ": mana 0 (placona inaczej)")
			else
				eq(tonumber(tag:match('mana="(%d+)"')), cost.mana, name .. ": mana jak RANGER.costs")
			end
			eq(tonumber(tag:match('cooldown="(%d+)"')), cost.aim and RANGER.aimSpamCooldown or cost.cd, name .. ": cooldown")
			local script = tag:match('script="([^"]+)"')
			local file = script and io.open("data/spells/scripts/" .. script)
			check(file ~= nil, name .. ": plik skryptu istnieje")
			if file then
				local body = file:read("a")
				file:close()
				check(body:find("RANGER.castSpell(" .. id .. ",", 1, true) ~= nil, name .. ": skrypt wola wlasciwe id")
			end
			local inSpells = xml:match('(<instant[^>]-name="' .. name:gsub("%p", "%%%0") .. '"[^>]->)')
			check(inSpells ~= nil and inSpells == tag, name .. ": wpis wstawiony do spells.xml")
		end
	end
end
eq(active, 30, "30 czarow aktywnych")
local _, vocations = block:gsub('<vocation name="', "")
eq(vocations, 120, "kazdy czar dla Rangera i 3 podklas")
local names = {}
for name in xml:gmatch('<instant[^>]-name="([^"]+)"') do
	check(not names[name:lower()], "unikalna nazwa w spells.xml: " .. name)
	names[name:lower()] = true
end

print(string.format("ranger_spells: %d sprawdzen, %d bledow", checks, failures))
os.exit(failures == 0 and 0 or 1)
