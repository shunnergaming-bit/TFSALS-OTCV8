-- Test lib/core/spells_sorcerer.lua na atrapie silnika (swiat stworow, kolejka addEvent, haki obrazen
-- z prawdziwego lib/core/profession_spells.lua): liczby z punktow, Rezonans i reakcje, golemy i ich buffy,
-- Static i lancuchy, chmury burzowe, magia krwi, pakty, bariery, celownik, puls gracza, porzadki,
-- oraz spojnosc z drzewkiem, blokiem data/spells/blocks/sorcerer.xml i spells.xml.
--   cd ~/tfs1098/server && lua5.4 tests/sorcerer_spells.lua

local clock = 1000000
os.mtime = function() return clock end
math.randomseed(7)

-- ---------------------------------------------------------------- stale silnika
COMBAT_NONE, COMBAT_HEALING, COMBAT_PHYSICALDAMAGE, COMBAT_FIREDAMAGE = 0, 1, 2, 3
COMBAT_ENERGYDAMAGE, COMBAT_EARTHDAMAGE, COMBAT_ICEDAMAGE, COMBAT_UNDEFINEDDAMAGE = 4, 5, 6, 99
ORIGIN_NONE, ORIGIN_CONDITION, ORIGIN_SPELL, ORIGIN_MELEE, ORIGIN_RANGED = 0, 1, 2, 3, 4
CONDITION_ATTRIBUTES, CONDITION_PARALYZE, CONDITION_HASTE, CONDITION_SPELLCOOLDOWN = 10, 11, 12, 13
CONDITIONID_DEFAULT, CONDITIONID_COMBAT = 0, 1
CONDITION_PARAM_SUBID, CONDITION_PARAM_TICKS, CONDITION_PARAM_STAT_MAXMANAPOINTSPERCENT = 1, 2, 3
CONDITION_PARAM_STAT_MAXHITPOINTSPERCENT, CONDITION_PARAM_SPEED = 4, 5
CONST_PROP_BLOCKSOLID, TILESTATE_PROTECTIONZONE, MESSAGE_STATUS_SMALL = 1, 1, 1
local effectNames = {"BIGCLOUDS", "BLOCKHIT", "DRAWBLOOD", "ENERGYAREA", "ENERGYHIT", "EXPLOSIONAREA", "FIREAREA",
	"FIREATTACK", "HITAREA", "HITBYFIRE", "MAGIC_BLUE", "MAGIC_RED", "MORTAREA", "POFF", "PURPLEENERGY", "SMALLCLOUDS", "STONES", "NONE"}
for i, name in ipairs(effectNames) do
	_G["CONST_ME_" .. name] = i
end
CONST_ANI_ENERGY, CONST_ANI_FIRE, CONST_ANI_LARGEROCK, CONST_ANI_SMALLSTONE = 1, 2, 3, 4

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
	check(type(a) == "number" and math.abs(a - b) < 1e-6, label .. " (jest " .. tostring(a) .. ", ma byc " .. tostring(b) .. ")")
end

-- ---------------------------------------------------------------- zdarzenia (addEvent)
local queue, eventSeq = {}, 0
function addEvent(fn, delay, ...)
	eventSeq = eventSeq + 1
	queue[#queue + 1] = {id = eventSeq, at = clock + (delay or 0), fn = fn, args = table.pack(...)}
	return eventSeq
end
function stopEvent(id)
	for i, event in ipairs(queue) do
		if event.id == id then
			table.remove(queue, i)
			return true
		end
	end
	return false
end
local function run(ms)
	local untilMs = clock + ms
	while true do
		local best
		for i, event in ipairs(queue) do
			if event.at <= untilMs and (not best or event.at < queue[best].at
					or (event.at == queue[best].at and event.id < queue[best].id)) then
				best = i
			end
		end
		if not best then
			break
		end
		local event = table.remove(queue, best)
		if event.at > clock then
			clock = event.at
		end
		event.fn(table.unpack(event.args, 1, event.args.n))
	end
	clock = untilMs
end

-- ---------------------------------------------------------------- pozycje, kratki, stwory
local effects, missiles = {}, 0
local PositionMeta = {}
PositionMeta.__index = {
	sendMagicEffect = function(self, effect) effects[#effects + 1] = {effect, self.x, self.y} end,
	sendDistanceEffect = function() missiles = missiles + 1 end,
	isSightClear = function() return true end,
}
function Position(x, y, z)
	return setmetatable({x = x, y = y, z = z or 7}, PositionMeta)
end

local creatures = {}
local nextId = 0x10000000
local pz, blocked = {}, {}
local function key(x, y) return x .. ":" .. y end

local function tileAt(position)
	return {
		hasFlag = function(_, flag) return flag == TILESTATE_PROTECTIONZONE and pz[key(position.x, position.y)] == true end,
		getGround = function() return true end,
		hasProperty = function(_, prop) return prop == CONST_PROP_BLOCKSOLID and blocked[key(position.x, position.y)] == true end,
		getCreatureCount = function()
			local n = 0
			for _, c in pairs(creatures) do
				if c.position.x == position.x and c.position.y == position.y and c.position.z == position.z then n = n + 1 end
			end
			return n
		end,
	}
end
function Tile(position) return tileAt(position) end

local function conditionKey(kind, id, subId)
	return kind .. ":" .. (id or CONDITIONID_COMBAT) .. ":" .. (subId or 0)
end

function Condition(kind, id)
	return {kind = kind, id = id or CONDITIONID_COMBAT, params = {},
		setParameter = function(self, k, v) self.params[k] = v end}
end

local function newCreature(kind, x, y, extra)
	nextId = nextId + 1
	local c = {cid = nextId, kind = kind, position = Position(x, y, 7), health = 1000000, maxHealth = 1000000,
		conditions = {}, baseSpeed = 200, removed = false, name = "monster"}
	for k, v in pairs(extra or {}) do
		c[k] = v
	end
	c.getId = function() return c.cid end
	c.getPosition = function() return Position(c.position.x, c.position.y, c.position.z) end
	c.isPlayer = function() return c.kind == "player" end
	c.isMonster = function() return c.kind == "monster" end
	c.getPlayer = function() return c.kind == "player" and c or nil end
	c.getMaster = function() return c.master end
	c.setMaster = function(_, m) c.master = m end
	c.getHealth = function() return c.health end
	c.getMaxHealth = function() return c.maxHealth end
	c.setMaxHealth = function(_, v) c.maxHealth = v end
	c.addHealth = function(_, v) c.health = math.max(0, math.min(c.maxHealth, c.health + v)) return true end
	c.isRemoved = function() return c.removed end
	c.remove = function() c.removed = true creatures[c.cid] = nil end
	c.rename = function(_, n) c.name = n end
	c.setOutfit = function(_, o) c.outfit = o end
	c.teleportTo = function(_, p) c.position = Position(p.x, p.y, p.z) end
	c.getBaseSpeed = function() return c.baseSpeed end
	c.getTile = function() return tileAt(c.position) end
	c.getDirection = function() return c.direction or 1 end
	c.getTarget = function() return c.target end
	c.addCondition = function(_, condition)
		if condition.kind == CONDITION_HASTE then
			for k, v in pairs(c.conditions) do if v.kind == CONDITION_PARALYZE then c.conditions[k] = nil end end
		elseif condition.kind == CONDITION_PARALYZE then
			for k, v in pairs(c.conditions) do if v.kind == CONDITION_HASTE then c.conditions[k] = nil end end
		end
		c.conditions[conditionKey(condition.kind, condition.id, condition.params[CONDITION_PARAM_SUBID])] = condition
	end
	c.removeCondition = function(_, kind, id, subId) c.conditions[conditionKey(kind, id, subId)] = nil end
	c.getCondition = function(_, kind, id, subId) return c.conditions[conditionKey(kind, id, subId)] end
	c.hasCondition = function(_, kind, subId)
		for _, v in pairs(c.conditions) do
			if v.kind == kind and (v.params[CONDITION_PARAM_SUBID] or 0) == (subId or 0) then return true end
		end
		return false
	end
	creatures[c.cid] = c
	return c
end

local function newMonster(x, y) return newCreature("monster", x, y) end

local function newPlayer(vocation, x, y)
	local p = newCreature("player", x, y, {vocation = vocation, health = 1000, maxHealth = 1000, mana = 1000,
		maxMana = 1000, points = {}, messages = {}, cancels = {}, armourPercent = 0, name = "player"})
	p.getVocation = function() return {getId = function() return p.vocation end} end
	p.getMana = function() return p.mana end
	p.getMaxMana = function() return p.maxMana end
	p.addMana = function(_, v) p.mana = math.max(0, math.min(p.maxMana, p.mana + v)) end
	p.addManaSpent = function() end
	p.sendTextMessage = function(_, _, text) p.messages[#p.messages + 1] = text end
	p.sendCancelMessage = function(_, text) p.cancels[#p.cancels + 1] = text end
	p.getArmorValue = function() return 100, p.armourPercent end
	p.addSummon = function(_, m) m.master = p end
	-- addHealth z minusem idzie przez hak obrazen jak w silniku (COMBAT_UNDEFINEDDAMAGE bez atakujacego)
	p.addHealth = function(_, v)
		if v < 0 then
			local primary = PROFESSION_SPELLS.onHealthChange(p, nil, -v, COMBAT_UNDEFINEDDAMAGE, 0, COMBAT_NONE, ORIGIN_NONE)
			v = -primary
		end
		p.health = math.max(0, math.min(p.maxHealth, p.health + v))
		return true
	end
	return p
end

function Creature(id)
	if type(id) == "table" then return id end
	local c = creatures[id]
	return c and not c.removed and c or nil
end
function Player(id)
	local c = Creature(id)
	return c and c.kind == "player" and c or nil
end
function Variant(value) return {getNumber = function() return value end} end

Game = {noRoom = false}
function Game.getSpectators(position, multifloor, onlyPlayers, minX, maxX, minY, maxY)
	local result = {}
	for _, c in pairs(creatures) do
		local p = c.position
		if p.z == position.z and p.x >= position.x - minX and p.x <= position.x + maxX
				and p.y >= position.y - minY and p.y <= position.y + maxY and (not onlyPlayers or c.kind == "player") then
			result[#result + 1] = c
		end
	end
	table.sort(result, function(a, b) return a.cid < b.cid end)
	return result
end
function Game.createMonster(name, position)
	if Game.noRoom then return nil end
	return newCreature("monster", position.x, position.y, {name = name, health = 100, maxHealth = 100})
end

local hits = {}
TOTEMS = {}
function doTargetCombat(casterId, target, combatType, minimum, maximum, effect, origin)
	hits[#hits + 1] = {caster = casterId, target = target:getId(), type = combatType, min = minimum, max = maximum,
		source = TOTEMS.striking, origin = origin}
	target.health = target.health + math.floor((minimum + maximum) / 2)
	if target.health <= 0 then
		target.health = 0
		target:remove()
	end
end
local function hitsBy(player, target, since)
	local list = {}
	for i = (since or 0) + 1, #hits do
		local h = hits[i]
		if h.caster == player:getId() and (not target or h.target == target:getId()) then list[#list + 1] = h end
	end
	return list
end

-- ---------------------------------------------------------------- atrapy wspolnych modulow
SPELL_TREE = {maxPoints = 10}
function SPELL_TREE.treesFor(player) return {player} end
function SPELL_TREE.findNode(trees, id) return {id = id} end
function SPELL_TREE.points(player, node) return player.points and player.points[node.id] or 0 end

SPELL_DAMAGE = {}
function SPELL_DAMAGE.values(player, stat, element)
	SPELL_DAMAGE.last = {stat = stat, element = element}
	return -100, -200
end

AURAS = {definitions = {}, active = {}}
function AURAS.register(config) AURAS.definitions[config.name] = config end
function AURAS.isActive(player, name) return AURAS.active[player:getId() .. name] == true end
function AURAS.disable(player, name)
	if not AURAS.isActive(player, name) then return false end
	AURAS.active[player:getId() .. name] = nil
	AURAS.definitions[name].onStop(player)
	return true
end
function AURAS.toggle(player, name)
	if AURAS.isActive(player, name) then return AURAS.disable(player, name) end
	AURAS.active[player:getId() .. name] = true
	AURAS.definitions[name].onStart(player)
	return true
end

CASTING = {starts = {}}
function CASTING.start(player, config, variant, cast)
	CASTING.starts[#CASTING.starts + 1] = config
	return cast(player, variant or Variant(player:getId()))
end

GROUND_FX = {}
function GROUND_FX.requestAim(player, key, size, callback)
	GROUND_FX.pending = {key = key, size = size, callback = callback, player = player}
end
local function click(x, y)
	local pending = GROUND_FX.pending
	GROUND_FX.pending = nil
	pending.callback(pending.player, Position(x, y, 7))
end

-- efekt runiczny z czaru (Thunderhead): atrapa wyboru gracza + prawdziwy lib
RUNE_EFFECTS = {storageCurrent = 71000, has = function() return true end}
dofile("data/lib/core/rune_override.lua")
dofile("data/lib/core/profession_spells.lua")
dofile("data/lib/core/meteor_shower.lua")
dofile("data/lib/core/spells_sorcerer.lua")
local S = SORCERER
local A = SORCERER.actions

local function cast(id, player, target)
	return S.onCast(id, player, target and Variant(target:getId()) or Variant(player:getId()))
end
local function reset(player)
	S.forget(player:getId())
	for k in pairs(AURAS.active) do
		if k:sub(1, #tostring(player:getId())) == tostring(player:getId()) then AURAS.active[k] = nil end
	end
	player.conditions = {}
	player.health, player.maxHealth, player.mana = 1000, 1000, 1000
end

local elem = newPlayer(28, 100, 100)
local storm = newPlayer(29, 200, 100)
local infer = newPlayer(30, 300, 100)
local sorc = newPlayer(7, 400, 100)
local priest = newPlayer(9, 500, 100)

-- ---------------------------------------------------------------- rejestracja, liczby
check(PROFESSION_SPELLS.moduleFor(elem) and PROFESSION_SPELLS.moduleFor(elem).key == "sorcerer", "Elementalist -> modul sorcerer")
check(PROFESSION_SPELLS.moduleFor(sorc) and PROFESSION_SPELLS.moduleFor(infer).key == "sorcerer", "Sorcerer i Infernalist -> modul sorcerer")
check(PROFESSION_SPELLS.moduleFor(priest) == nil or PROFESSION_SPELLS.moduleFor(priest).key ~= "sorcerer", "Priest nie")
local count, passives = 0, 0
for id, name in pairs(S.spells) do
	count = count + 1
	check(S.values[id] ~= nil, name .. ": liczby w SORCERER.values")
	if S.passives[id] then
		passives = passives + 1
		check(S.actions[id] == nil, name .. ": pasyw bez akcji")
	else
		check(S.actions[id] ~= nil, name .. ": akcja czaru")
	end
end
eq(count, 36, "36 czarow")
eq(passives, 4, "4 pasywy")
eq(S.value(elem, 1901, "damage"), 115, "czar bez punktow liczy sie jak z 1 (115%)")
elem.points[1901] = 10
eq(S.value(elem, 1901, "damage"), 160, "Prismatic Bolt 10 pkt: 160%")
elem.points[1901] = 15
eq(S.value(elem, 1901, "damage"), 160, "najwyzej 10 punktow")
elem.points[1901] = nil
eq(S.passive(elem, 1906, "reaction"), 0, "pasyw bez punktow: 0")
elem.points[1906] = 10
eq(S.passive(elem, 1906, "reaction"), 30, "Cascade 10 pkt: +30%")
elem.points[1906] = nil
eq(S.value(infer, 2107, "debt"), 96, "dlug Demonic Pact 1 pkt: 96%")

local minimum, maximum = S.range(elem, "fire", 115)
eq(minimum, -115, "obrazenia min 115% z 100")
eq(maximum, -230, "obrazenia max 115% z 200")
eq(SPELL_DAMAGE.last.stat, "intelligence", "Sorcerer skaluje sie z Intelligence")
S.range(elem, "earth", 100)
eq(SPELL_DAMAGE.last.element, "earth", "ziemia idzie jako 'earth' (bez poisonIncrease)")

-- ---------------------------------------------------------------- Elementalist: Rezonans i reakcje
local m1, m2 = newMonster(102, 100), newMonster(103, 100)
local before = #hits
check(cast(1901, elem, m1), "Prismatic Bolt rzucony")
eq(CASTING.starts[#CASTING.starts].time, 400, "Prismatic Bolt: cast 0.4 s")
local h = hitsBy(elem, m1, before)
check(#h == 1 and h[1].type == COMBAT_FIREDAMAGE and h[1].min == -115, "1. bolt: ogien 115%")
eq(S.resonanceOf(m1), "fire", "Rezonans ognia")
before = #hits
cast(1901, elem, m1)
h = hitsBy(elem, nil, before)
-- blyskawica 115% w m1, potem Overload: 30% ogien + 30% blyskawica w m1 i m2
eq(#h, 5, "2. bolt (blyskawica) + Overload na dwoch wrogach")
check(h[2].type == COMBAT_FIREDAMAGE and h[2].min == -30 and h[3].type == COMBAT_ENERGYDAMAGE and h[3].min == -30,
	"Overload: pol ogien, pol blyskawica (60%)")
eq(#hitsBy(elem, m2, before), 2, "Overload trafia tez sasiada")
eq(S.resonanceOf(m1), nil, "reakcja zuzywa Rezonans")
before = #hits
cast(1901, elem, m1)
eq(#hitsBy(elem, nil, before), 1, "3. bolt (ziemia) w blokadzie 0.5 s - bez reakcji")
eq(S.resonanceOf(m1), "earth", "zostaje Rezonans ziemi")
check(hits[#hits].type == COMBAT_EARTHDAMAGE, "ziemia = COMBAT_EARTHDAMAGE")
clock = clock + 600
before = #hits
cast(1901, elem, m1)
-- ogien w m1, Magma: kaluza 3x3, 20% ognia w m1 i m2 od razu
h = hitsBy(elem, nil, before)
eq(#h, 3, "4. bolt (ogien) na ziemi = Magma, pierwszy tick od razu")
eq(h[2].min, -20, "Magma 20% na tick")
check(m1:getCondition(CONDITION_PARALYZE, CONDITIONID_DEFAULT, S.subIds.magmaSlow) ~= nil, "Magma spowalnia")
eq(m1:getCondition(CONDITION_PARALYZE, CONDITIONID_DEFAULT, S.subIds.magmaSlow).params[CONDITION_PARAM_SPEED], -60, "Magma: -30% predkosci")
before = #hits
run(1000)
eq(#hitsBy(elem, nil, before), 2, "Magma: drugi tick po sekundzie")
run(1000)
before = #hits
run(1000)
eq(#hitsBy(elem, nil, before), 0, "Magma: po 3 tickach koniec")

local m3 = newMonster(110, 100)
S.resonate(elem, m3:getId(), m3:getPosition(), "lightning")
eq(S.resonate(elem, m3:getId(), m3:getPosition(), "earth"), "fulgurite", "blyskawica + ziemia = Fulgurite")
check(m3:getCondition(CONDITION_PARALYZE, CONDITIONID_DEFAULT, S.subIds.fulguriteSlow) ~= nil, "Fulgurite: -60% ruchu")
eq(m3:getCondition(CONDITION_PARALYZE, CONDITIONID_DEFAULT, S.subIds.fulguriteSlow).params[CONDITION_PARAM_SPEED], -120, "Fulgurite: -60% z 200")
before = #hits
S.strike(elem, m3, "fire", 115)
eq(hitsBy(elem, m3, before)[1].min, math.floor(-100 * 1.725), "nastepne trafienie +50% i kruszy szklo")
check(m3:getCondition(CONDITION_PARALYZE, CONDITIONID_DEFAULT, S.subIds.fulguriteSlow) == nil, "szklo peka - spowolnienie znika")
before = #hits
S.strike(elem, m3, "fire", 115)
eq(hitsBy(elem, m3, before)[1].min, -115, "premia tylko raz")

-- Cascade: +30% i trzeci zywiol
elem.points[1906] = 10
clock = clock + 1000
local m4, m5 = newMonster(120, 100), newMonster(121, 100)
S.resonate(elem, m4:getId(), m4:getPosition(), "fire")
before = #hits
eq(S.resonate(elem, m4:getId(), m4:getPosition(), "lightning"), "overload", "ogien + blyskawica = Overload")
eq(hitsBy(elem, m4, before)[1].min, -39, "Cascade 10 pkt: Overload 60% * 1.3 / 2")
eq(S.resonanceOf(m4), "earth", "Cascade: Overload zostawia ziemie na celu")
eq(S.resonanceOf(m5), "earth", "... i na sasiedzie")
elem.points[1906] = nil

-- Elemental Ward (aura, rezerwacja 15% many)
check(cast(1902, elem), "Elemental Ward wlaczony")
local reserve = elem.conditions[conditionKey(CONDITION_ATTRIBUTES, CONDITIONID_DEFAULT, 40000 + 1902)]
check(reserve and reserve.params[CONDITION_PARAM_STAT_MAXMANAPOINTSPERCENT] == 85, "Ward rezerwuje 15% many")
elem.health, elem.mana = 500, 500
clock = clock + 1000
S.resonate(elem, m4:getId(), m4:getPosition(), "fire")
S.resonate(elem, m4:getId(), m4:getPosition(), "earth")
eq(elem.health, 506, "Ward: reakcja leczy 0.6% zycia (1 pkt)")
eq(elem.mana, 505, "Ward: reakcja oddaje 0.5% many")
clock = clock + 600
S.resonate(elem, m4:getId(), m4:getPosition(), "fire")
S.resonate(elem, m4:getId(), m4:getPosition(), "lightning")
eq(elem.health, 506, "Ward: najwyzej raz na sekunde")
cast(1902, elem)
check(elem.conditions[conditionKey(CONDITION_ATTRIBUTES, CONDITIONID_DEFAULT, 40000 + 1902)] == nil, "zgaszenie oddaje mane")

-- Prismatic Shield: warstwy z reakcji
elem.health = 1000
check(cast(1908, elem), "Prismatic Shield")
local shield = S.of(elem).barriers.prismatic
check(shield and shield.layers == 1 and shield.per == 44, "1 warstwa po 4.4% zycia")
clock = clock + 1000
S.resonate(elem, m4:getId(), m4:getPosition(), "fire")
S.resonate(elem, m4:getId(), m4:getPosition(), "lightning")
eq(shield.layers, 2, "reakcja dodaje warstwe")
local p1 = S.onTakeDamage(elem, nil, 100, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE)
eq(p1, 12, "dwie warstwy pochlaniaja 88 ze 100")
eq(shield.layers, 0, "obie warstwy pekly")
p1 = S.onTakeDamage(elem, nil, 100, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE)
eq(p1, 100, "bez warstw nic nie pochlania")
clock = clock + 600
S.resonate(elem, m4:getId(), m4:getPosition(), "earth")
S.resonate(elem, m4:getId(), m4:getPosition(), "fire")
eq(shield.layers, 1, "do 12 s reakcja odbudowuje warstwe")
clock = clock + 12000
eq(S.onTakeDamage(elem, nil, 100, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE), 100, "po 12 s tarcza znika")

-- Elemental Avatar: reakcja bez Rezonansu
check(cast(1912, elem), "Elemental Avatar")
local m6 = newMonster(130, 100)
eq(S.resonate(elem, m6:getId(), m6:getPosition(), "fire"), "overload", "Avatar: 1. trafienie = Overload bez Rezonansu")
clock = clock + 600
eq(S.resonate(elem, m6:getId(), m6:getPosition(), "fire"), "magma", "Avatar: potem Magma")
clock = clock + 600
eq(S.resonate(elem, m6:getId(), m6:getPosition(), "fire"), "fulgurite", "Avatar: potem Fulgurite")
near(S.reactionFactor(elem), 1.22, "Avatar 1 pkt: reakcje +22%")
clock = clock + 11000
eq(S.buffActive(elem, "avatar"), false, "Avatar 1 pkt: 11 s")
run(0)
reset(elem)

-- Earthen Wave: 4x3 przed postacia
elem.direction = 1 -- wschod
local w1, w2, w3 = newMonster(104, 101), newMonster(101, 99), newMonster(99, 100)
local w4 = newMonster(105, 100)
before = #hits
cast(1904, elem)
check(#hitsBy(elem, w1, before) == 1 and #hitsBy(elem, w2, before) == 1, "fala trafia przed postacia (4 w przod, 3 w poprzek)")
eq(#hitsBy(elem, w3, before), 0, "za plecami nic")
eq(#hitsBy(elem, w4, before), 0, "5. kratka w przod poza fala")
w1:remove() w2:remove() w3:remove() w4:remove()
for _, m in ipairs({m1, m2, m3, m4, m5, m6}) do m:remove() end

-- ---------------------------------------------------------------- golemy
check(cast(1903, elem), "Flame Golem")
eq(#S.summonsOf(elem, "golem"), 1, "jeden golem")
local golem = Creature(S.summonsOf(elem, "flame")[1].cid)
check(golem and golem.name == "Flame Golem" and golem.master == elem, "golem: nazwa i pan")
eq(golem.maxHealth, 330, "zycie golema 33% zycia gracza")
eq(S.increased(elem, "fire"), 5.5, "Flame Golem: +5.5% obrazen czarow")
minimum = S.range(elem, "fire", 115)
eq(minimum, math.floor(-100 * 1.15 * 1.055), "obrazenia z buffem golema")
cast(1905, elem)
local life = elem.conditions[conditionKey(CONDITION_ATTRIBUTES, CONDITIONID_DEFAULT, S.subIds.stoneLife)]
check(life and life.params[CONDITION_PARAM_STAT_MAXHITPOINTSPERCENT] == 105, "Stone Golem: +5% maks. zycia (5.5 w dol)")
elem.armourPercent = 20
near(S.damageFactor(elem, COMBAT_PHYSICALDAMAGE, ORIGIN_MELEE), (100 - 22.2) / 80, "Stone Golem: armour +11%")
near(S.damageFactor(elem, COMBAT_PHYSICALDAMAGE, ORIGIN_SPELL), 1, "armour nie dziala na czary")
cast(1907, elem)
eq(#S.summonsOf(elem, "golem"), 2, "najwyzej 2 golemy")
eq(#S.summonsOf(elem, "flame"), 0, "najstarszy (Flame) ustapil")
eq(S.increased(elem, "fire"), 0, "smierc Flame Golem zdejmuje jego buff")
local haste = elem.conditions[conditionKey(CONDITION_HASTE, CONDITIONID_DEFAULT, S.subIds.lightningHaste)]
check(haste and haste.params[CONDITION_PARAM_SPEED] == 6 and haste.params[CONDITION_PARAM_TICKS] == -1, "Lightning Golem: +3.3% ruchu")
eq(S.castTime(elem, 1901), math.floor(400 * 100 / 105.5), "Lightning Golem: cast 5.5% szybciej")
elem.points[1911] = 10
cast(1903, elem)
eq(#S.summonsOf(elem, "golem"), 3, "Golemsmith: 3 golemy")
eq(Creature(S.summonsOf(elem, "flame")[1].cid).maxHealth, 660, "Golemsmith 10 pkt: +100% zycia golema")
eq(S.increased(elem, "fire"), 5.5 * 1.5, "Golemsmith 10 pkt: buffy +50%")
cast(1905, elem)
eq(#S.summonsOf(elem, "golem"), 3, "ponowne rzucenie przywoluje golema od nowa (bez dubla)")
eq(#S.summonsOf(elem, "stone"), 1, "jeden Stone Golem")

-- golemy bija skryptem i zostawiaja Rezonans
local target = newMonster(101, 100)
elem.target = target
before = #hits
run(2000)
h = hitsBy(elem, target, before)
check(#h >= 3, "golemy bija cel gracza")
local fromGolem = false
for _, hit in ipairs(h) do
	if hit.source and hit.source.master == elem then fromGolem = true end
end
check(fromGolem, "trafienie golema ma source = golem (TOTEMS.striking)")
check(S.resonanceOf(target) ~= nil or (S.state.resonance[target:getId()] and S.state.resonance[target:getId()].lock > 0),
	"ciosy golemow zostawiaja Rezonans albo wywoluja reakcje")

-- Golem Onslaught
clock = clock + 1000
before = #hits
check(cast(1910, elem, target), "Golem Onslaught")
run(1000)
local onslaughtHits = 0
for _, hit in ipairs(hitsBy(elem, target, before)) do
	-- zwykly cios golema to 40-60%, Onslaught 110% (plus buff Flame Golem i ewentualnie Fulgurite)
	if hit.source and hit.source.master == elem and hit.min <= -110 then onslaughtHits = onslaughtHits + 1 end
end
check(onslaughtHits >= 3, "kazdy z 3 golemow uderza za 110%")
check(S.buffActive(elem, "onslaught"), "Onslaught: buffy x2 przez 6 s")
eq(S.increased(elem, "fire"), 5.5 * 1.5 * 2, "Onslaught: buff Flame Golem podwojony")
life = elem.conditions[conditionKey(CONDITION_ATTRIBUTES, CONDITIONID_DEFAULT, S.subIds.stoneLife)]
eq(life.params[CONDITION_PARAM_STAT_MAXHITPOINTSPERCENT], 100 + math.floor(5.5 * 1.5 * 2), "Onslaught: zycie ze Stone Golem podwojone")
run(6000)
life = elem.conditions[conditionKey(CONDITION_ATTRIBUTES, CONDITIONID_DEFAULT, S.subIds.stoneLife)]
eq(life.params[CONDITION_PARAM_STAT_MAXHITPOINTSPERCENT], 100 + math.floor(5.5 * 1.5), "po 6 s buffy wracaja")
check(cast(1910, newPlayer(28, 150, 150), target) == false, "Onslaught bez golemow sie nie rzuca")

-- paraliz zdejmuje haste golema; wraca dopiero po paralizu
elem:addCondition(Condition(CONDITION_PARALYZE, CONDITIONID_COMBAT))
check(elem.conditions[conditionKey(CONDITION_HASTE, CONDITIONID_DEFAULT, S.subIds.lightningHaste)] == nil, "paraliz zdejmuje haste")
run(1000)
check(elem.conditions[conditionKey(CONDITION_HASTE, CONDITIONID_DEFAULT, S.subIds.lightningHaste)] == nil, "haste nie zdejmuje paralizu w pulsie")
elem:removeCondition(CONDITION_PARALYZE, CONDITIONID_COMBAT)
run(1000)
check(elem.conditions[conditionKey(CONDITION_HASTE, CONDITIONID_DEFAULT, S.subIds.lightningHaste)] ~= nil, "po paralizu haste golema wraca")

-- refresh: golem czaru bez punktow znika
elem.points[1903], elem.points[1905], elem.points[1907] = 1, 1, 0
S.refresh(elem)
eq(#S.summonsOf(elem, "lightning"), 0, "refresh: Lightning Golem bez punktow znika")
eq(#S.summonsOf(elem, "golem"), 2, "pozostale zostaja")
-- forget: przywolania znikaja
local golemIds = {}
for _, entry in ipairs(S.summonsOf(elem)) do golemIds[#golemIds + 1] = entry.cid end
PROFESSION_SPELLS.forget(elem:getId())
check(S.state.players[elem:getId()] == nil, "forget czysci stan")
local leftover = false
for _, cid in ipairs(golemIds) do if Creature(cid) then leftover = true end end
check(not leftover, "forget usuwa golemy")
target:remove()
reset(elem)
elem.points = {}

-- PZ: bez przywolan
pz[key(100, 100)] = true
check(cast(1903, elem) == false, "w strefie ochronnej golema nie przywolasz")
pz[key(100, 100)] = nil

-- ---------------------------------------------------------------- Stormweaver: Static i lancuch
local s1, s2, s3, s4 = newMonster(202, 100), newMonster(204, 100), newMonster(206, 100), newMonster(209, 100)
local random = math.random
math.random = function(n) return n and n or 0.5 end
before = #hits
cast(2001, storm, s1)
math.random = random
h = hitsBy(storm, s1, before)
check(#h == 1 and h[1].type == COMBAT_ENERGYDAMAGE and h[1].min == -110, "Spark 110% blyskawica")
eq(S.staticOf(s1), 1, "Spark: 1 Static (bez szansy)")
math.random = function(n) return n and 1 or 0.5 end
cast(2001, storm, s1)
math.random = random
eq(S.staticOf(s1), 3, "Spark z szansa: +2 Static")
local slow = s1:getCondition(CONDITION_PARALYZE, CONDITIONID_DEFAULT, S.subIds.staticSlow)
check(slow and slow.params[CONDITION_PARAM_SPEED] == -18 and slow.params[CONDITION_PARAM_TICKS] == 6000, "3 Static: -9% ruchu na 6 s")
S.addStatic(storm, s1, 10)
eq(S.staticOf(s1), 5, "najwyzej 5 Static")
clock = clock + 6001
eq(S.staticOf(s1), 0, "Static gasnie po 6 s")

-- lancuch: s1 -> s2 (2) -> s3 (2) -> s4 (3); -10% za skok
before = #hits
cast(2003, storm, s1)
eq(#hitsBy(storm, nil, before), 4, "Chain Lightning 1 pkt: cel + 3 skoki")
eq(hitsBy(storm, s2, before)[1].min, math.floor(-100 * 1.05 * 0.9), "pierwszy skok -10%")
eq(hitsBy(storm, s4, before)[1].min, math.floor(-100 * 1.05 * 0.9 * 0.9 * 0.9), "trzeci skok -10% od poprzedniego")
eq(S.staticOf(s4), 1, "kazdy trafiony dostaje Static")
storm.points[2003] = 10
eq(S.chainJumps(storm), 5, "10 pkt: 5 skokow")
storm.points[2003] = 5
eq(S.chainJumps(storm), 4, "5 pkt: 4 skoki")
storm.points[2003] = nil
-- preferowanie naladowanych i dalszy zasieg z naladowanego
for _, m in ipairs({s1, s2, s3, s4}) do m:remove() end
local c1, near1, far1 = newMonster(202, 100), newMonster(203, 101), newMonster(205, 100)
S.addStatic(storm, c1, 1)
S.addStatic(storm, far1, 1)
eq(S.nearestEnemy(storm, c1:getPosition(), 3, {[c1:getId()] = true}, true), far1, "skok najpierw do naladowanego")
local far2 = newMonster(209, 100)
S.addStatic(storm, far2, 1)
before = #hits
S.chain(storm, c1, 100, 1)
check(#hitsBy(storm, far1, before) == 1 and #hitsBy(storm, near1, before) == 0, "lancuch: naladowany przed blizszym")
c1:remove() near1:remove()
before = #hits
S.chain(storm, far1, 100, 1)
eq(#hitsBy(storm, far2, before), 1, "z naladowanego zasieg 3 + 2 kratki")
for _, m in ipairs({c1, near1, far1, far2}) do m:remove() end
reset(storm)

-- ---------------------------------------------------------------- chmury burzowe
eq(S.cloudCount(storm), 0, "bez aury bez chmur")
storm.outfit = {lookType = 1, lookRuneEffect = 0}
storm.getOutfit = function() return {lookType = storm.outfit.lookType, lookRuneEffect = storm.outfit.lookRuneEffect} end
storm.setOutfit = function(_, o) storm.outfit = o end
storm.getStorageValue = storm.getStorageValue or function() return -1 end
check(cast(2004, storm), "Thunderhead wlaczony")
eq(AURAS.definitions["Thunderhead"].runeEffect, 15, "Thunderhead ma efekt runiczny 15")
eq(AURAS.definitions["Elemental Ward"].runeEffect, 23, "Elemental Ward ma efekt runiczny 23")
reserve = storm.conditions[conditionKey(CONDITION_ATTRIBUTES, CONDITIONID_DEFAULT, 40000 + 2004)]
check(reserve and reserve.params[CONDITION_PARAM_STAT_MAXMANAPOINTSPERCENT] == 80, "Thunderhead rezerwuje 20% many")
eq(S.cloudCount(storm), 1, "1 stala chmura")
-- Summon Lightning Golem (dawniej pasyw Stormcaller): fala kierunkowa
storm.points[2011] = 1
eq(S.cloudCount(storm), 1, "punkt w 2011 nie dodaje juz chmur")
check(cast(2011, storm), "Summon Lightning Golem")
eq(#S.summonsOf(storm, "storm"), 1, "golem blyskawic stoi")
eq(#S.summonsOf(storm, "golem"), 0, "nie liczy sie do golemow Elementalisty")
do
	local golemCreature = Creature(S.summonsOf(storm, "storm")[1].cid)
	local gp = golemCreature:getPosition()
	eq(S.stormGolemDirection(gp, {x = gp.x, y = gp.y - 2}), "north", "fala: gora")
	eq(S.stormGolemDirection(gp, {x = gp.x + 2, y = gp.y + 1}), "east", "fala: prawo")
	eq(S.stormGolemDirection(gp, {x = gp.x - 1, y = gp.y + 1}), "south", "fala: przekatna = os pionowa")
	eq(S.stormGolemDirection(gp, {x = gp.x - 2, y = gp.y}), "west", "fala: lewo")
	local front = newMonster(gp.x + 1, gp.y - 2)
	local behind = newMonster(gp.x, gp.y + 1)
	local hitsBefore, fxBefore = #hits, #effects
	S.stormGolemWave(storm, golemCreature, front)
	eq(#hitsBy(storm, front, hitsBefore), 1, "fala trafia wroga w pasie 3x2 przed golemem")
	eq(#hitsBy(storm, behind, hitsBefore), 0, "fala nie trafia wroga za golemem")
	local sent
	for i = fxBefore + 1, #effects do
		if effects[i][1] == 2839 then sent = effects[i] end
	end
	check(sent and sent[2] == gp.x + 2 and sent[3] == gp.y + 2, "efekt 2839 na kratce golema +2/+2")
	eq(golemCreature.outfit.lookType, 8459, "golem w ataku: outfit 8459")
	run(600)
	eq(golemCreature.outfit.lookType, 8460, "po ataku wraca outfit 8460")
	front:remove(); behind:remove()
	cast(2011, storm)
	eq(#S.summonsOf(storm, "storm"), 1, "ponowne rzucenie: dalej jeden golem")
	S.removeSummon(S.summonsOf(storm, "storm")[1])
	run(1400) -- razem z run(600) wyzej pelne 2 s: rytm chmury Thunderhead dla dalszych testow bez zmian
end
storm.points[2011] = nil
local k1 = newMonster(203, 100)
before = #hits
run(1000)
h = hitsBy(storm, k1, before)
check(#h >= 1 and h[1].min == -55, "chmura razi wroga w 4 kratkach za 55%")
eq(S.staticOf(k1), #h, "uderzenie chmury daje Static")
before = #hits
run(2000)
eq(#hitsBy(storm, k1, before), 1, "chmura uderza co 2 s")
-- Eye of the Storm: najpierw wrogowie obok, mniej obrazen od pociskow i czarow
storm.points[2008] = 5
local adj = newMonster(201, 100)
before = #hits
run(2000)
eq(#hitsBy(storm, adj, before), 1, "Eye of the Storm: chmura bije najpierw tego obok")
eq(#hitsBy(storm, k1, before), 0, "... a nie dalszego")
eq(S.onTakeDamage(storm, nil, 100, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_RANGED), 90, "Eye 5 pkt: -10% od pociskow")
eq(S.onTakeDamage(storm, nil, 100, COMBAT_FIREDAMAGE, 0, COMBAT_NONE, ORIGIN_SPELL), 90, "... i od czarow")
eq(S.onTakeDamage(storm, nil, 100, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE), 100, "wrecz bez zmian")
storm.points[2008] = nil
adj:remove()
-- chmury czasowe
eq(S.addExtraCloud(storm, 10000), 1, "chmura czasowa")
S.addExtraCloud(storm, 10000)
eq(S.addExtraCloud(storm, 10000), 2, "najwyzej 2 chmury czasowe")
eq(S.cloudCount(storm), 3, "1 stala + 2 czasowe")
-- Tempest: wszystkie chmury, czasowe znikaja, stale wracaja po 4 s
storm.mana = 1000
check(cast(2010, storm), "Tempest: celownik")
eq(GROUND_FX.pending.size, 3, "celownik 3x3")
before = #hits
click(203, 100)
eq(storm.mana, 970, "Tempest: 30 many dopiero po kliknieciu")
local cd = storm.conditions[conditionKey(CONDITION_SPELLCOOLDOWN, CONDITIONID_DEFAULT, 12010)]
check(cd and cd.params[CONDITION_PARAM_TICKS] == 10000, "Tempest: cooldown 10 s po kliknieciu")
run(1000)
h = hitsBy(storm, k1, before)
eq(#h, 3, "Tempest: 3 chmury = 3 wybuchy")
eq(h[1].min, -110, "wybuch 110%")
eq(S.cloudCount(storm), 0, "chmury zuzyte")
run(4000)
eq(S.cloudCount(storm), 1, "stala chmura wraca po 4 s")
cast(2004, storm)
-- wejscie do strefy ochronnej gasi aure
cast(2004, storm)
check(AURAS.isActive(storm, "Thunderhead"), "Thunderhead znow wlaczony")
pz[storm.position.x .. ":" .. storm.position.y] = true
check(AURAS.definitions["Thunderhead"].onTick(storm) == false, "tick w PZ gasi aure")
pz[storm.position.x .. ":" .. storm.position.y] = nil
check(not AURAS.isActive(storm, "Thunderhead"), "Thunderhead gasnie w strefie ochronnej")
eq(S.cloudCount(storm), 0, "zgaszony Thunderhead - bez chmur")
check(cast(2010, storm) == false, "Tempest bez chmur sie nie rzuca")
-- Thunderstorm
check(cast(2009, storm), "Thunderstorm")
eq(S.cloudCount(storm), 1, "Thunderstorm: chmura na czas burzy")
near(S.cloudPercent(storm), 55 * 1.11, "Thunderstorm: chmury +11%")
before = #hits
run(2000)
eq(#hitsBy(storm, k1, before), 2, "Thunderstorm: uderzenie co sekunde")
k1:remove()
reset(storm)

-- Storm Shield: bariera i wyladowanie
local e1 = newMonster(201, 101)
check(cast(2005, storm), "Storm Shield")
eq(S.onTakeDamage(storm, nil, 150, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE), 40, "bariera 11% zycia (110)")
before = #hits
run(0)
h = hitsBy(storm, e1, before)
check(#h == 1 and h[1].min == -88, "peknieta bariera wyladowuje sie: 88%")
eq(S.staticOf(e1), 3, "wyladowanie: +3 Static")
-- Lightning Nova zuzywa Static
before = #hits
cast(2007, storm)
eq(hitsBy(storm, e1, before)[1].min, math.floor(-100 * 0.9 * 1.33), "Nova: 90% +11% za kazdy z 3 stosow")
eq(S.staticOf(e1), 0, "Nova zabiera Static")
check(e1:getCondition(CONDITION_PARALYZE, CONDITIONID_DEFAULT, S.subIds.staticSlow) == nil, "... i spowolnienie")
e1:remove()

-- Static Field: chodzenie laduje nastepne trafienie
check(cast(2002, storm), "Static Field")
haste = storm.conditions[conditionKey(CONDITION_HASTE, CONDITIONID_DEFAULT, S.subIds.staticField)]
check(haste and haste.params[CONDITION_PARAM_SPEED] == 22 and haste.params[CONDITION_PARAM_TICKS] == 12000, "Static Field: +11% ruchu na 12 s")
for i = 1, 3 do
	storm.position = Position(200 + i, 100, 7)
	run(500)
end
eq(S.of(storm).walk.charges, 1, "3 kratki = 1 ladunek")
local f1 = newMonster(210, 100)
S.lightningHit(storm, f1, 100)
eq(S.staticOf(f1), 2, "nastepne trafienie: 1 + 1 z ladunku")
S.lightningHit(storm, f1, 100)
eq(S.staticOf(f1), 3, "ladunek zuzyty")
f1:remove()
reset(storm)
storm.position = Position(200, 100, 7)

-- Ball Lightning: kula w przod, na koncu chmura czasowa
storm.direction = 1
local b1 = newMonster(203, 101)
before = #hits
cast(2006, storm)
run(3500)
check(#hitsBy(storm, b1, before) >= 2, "kula razi wrogow obok swojej drogi")
eq(#S.of(storm).extraClouds, 1, "na koncu kula zostaje chmura czasowa")
b1:remove()
reset(storm)

-- Storm Incarnate
check(cast(2012, storm), "Storm Incarnate")
eq(S.cloudCount(storm), 2, "Incarnate: 2 chmury")
local i1 = newMonster(204, 100)
S.addStatic(storm, i1, 1)
eq(S.staticOf(i1), 2, "Incarnate: blyskawice daja 1 Static wiecej")
storm:addCondition(Condition(CONDITION_PARALYZE, CONDITIONID_COMBAT))
before = #hits
run(500)
check(not storm:hasCondition(CONDITION_PARALYZE), "Incarnate: nic nie spowalnia")
check(#hitsBy(storm, i1, before) >= 1, "Incarnate: co 0.5 s piorun")
i1:remove()
reset(storm)

-- ---------------------------------------------------------------- Infernalist: magia krwi
local t1, t2 = newMonster(302, 100), newMonster(303, 100)
before = #hits
check(cast(2101, infer, t1), "Fireball")
eq(infer.health, 970, "Fireball kosztuje 3% zycia")
h = hitsBy(infer, t1, before)
check(#h == 1 and h[1].min == -115 and h[1].type == COMBAT_FIREDAMAGE, "Fireball 115% w cel")
eq(hitsBy(infer, t2, before)[1].min, -44, "odprysk 44% obok")
infer.health = 30
check(cast(2101, infer, t1) == false, "koszt >= zycia: czar sie nie rzuca")
eq(infer.health, 30, "magia krwi nigdy nie zabija")
infer.health = 1000
infer.points[2111] = 10
eq(S.lifePrice(infer, 3), 25, "Hellblood 10 pkt: koszt -15%")
S.refresh(infer)
local hb = infer.conditions[conditionKey(CONDITION_ATTRIBUTES, CONDITIONID_DEFAULT, S.subIds.hellblood)]
check(hb and hb.params[CONDITION_PARAM_STAT_MAXHITPOINTSPERCENT] == 120, "Hellblood 10 pkt: +20% maks. zycia")
infer.points[2111] = nil
S.refresh(infer)
check(infer.conditions[conditionKey(CONDITION_ATTRIBUTES, CONDITIONID_DEFAULT, S.subIds.hellblood)] == nil, "Hellblood bez punktow zdjety")

-- bariera nie zjada zaplaty
check(cast(2105, infer), "Infernal Shield")
eq(infer.health, 920, "Infernal Shield: 8% zycia")
eq(S.of(infer).barriers.infernal.amount, 170, "tarcza 17% zycia")
cast(2101, infer, t1)
eq(infer.health, 890, "zaplata zyciem omija tarcze")
eq(S.of(infer).barriers.infernal.amount, 170, "tarcza nietknieta przez zaplate")
eq(S.onTakeDamage(infer, nil, 200, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE), 30, "tarcza pochlania 170")
reset(infer)

-- impy: krew wola impy
check(cast(2104, infer), "Summon Imp")
eq(infer.health, 940, "Summon Imp: 6% zycia")
cast(2104, infer)
cast(2104, infer)
eq(#S.summonsOf(infer, "imp"), 2, "najwyzej 2 impy")
eq(Creature(S.summonsOf(infer, "imp")[1].cid).maxHealth, 220, "imp ma 22% maks. zycia gracza")
infer.target = t1
before = #hits
cast(2101, infer, t1)
local impHits = 0
for _, hit in ipairs(hitsBy(infer, t1, before)) do
	if hit.source and hit.source.name == "Imp" and hit.min == -33 then impHits = impHits + 1 end
end
eq(impHits, 2, "kazda zaplata: oba impy rzucaja darmowy pocisk 33%")
-- demon: -30% kosztu
infer.health = 1000
check(cast(2110, infer), "Summon Demon")
eq(infer.health, 800, "Summon Demon: 20% zycia")
eq(#S.summonsOf(infer, "demon"), 0, "Summon Demon: najpierw efekt, demona jeszcze nie ma")
run(2500)
eq(#S.summonsOf(infer, "demon"), 1, "Summon Demon: demon wychodzi po 2.5 s")
eq(S.demonPortal.effect, 2929, "Summon Demon: efekt 2929")
eq(S.lifePrice(infer, 3), 21, "przy demonie czary tansze o 30%")
run(30500)
eq(#S.summonsOf(infer, "demon"), 0, "demon znika po 30 s od pojawienia sie")
reset(infer)

-- Demonic Pact: bez kosztu, potem dlug
check(cast(2107, infer), "Demonic Pact")
cast(2101, infer, t1)
cast(2101, infer, t1)
eq(infer.health, 1000, "pakt: czary nie kosztuja zycia")
eq(S.of(infer).debt, 60, "pakt: niezaplacone 60")
eq(S.increased(infer, "fire"), 11, "pakt: +11% obrazen")
run(15500)
eq(infer.health, 1000 - math.floor(60 * 0.96), "po 15 s dlug: 96% niezaplaconych")
check(not S.buffActive(infer, "pact"), "pakt wygasl")
cast(2107, infer)
S.of(infer).debt = 5000
infer.health = 100
S.settlePact(infer)
eq(infer.health, 1, "dlug nigdy nie zabija")
reset(infer)

-- Pact of Embers: jeden pakt naraz
cast(2107, infer)
S.of(infer).debt = 100
check(cast(2108, infer), "Pact of Embers")
eq(infer.health, 1000 - 96, "Pact of Embers konczy Demonic Pact (dlug od razu)")
reserve = infer.conditions[conditionKey(CONDITION_ATTRIBUTES, CONDITIONID_DEFAULT, 40000 + 2108)]
check(reserve and reserve.params[CONDITION_PARAM_STAT_MAXHITPOINTSPERCENT] == 85, "Pact of Embers rezerwuje 15% zycia")
infer.health = 500
local adjFire = newMonster(301, 100)
before = #hits
S.embersTick(infer)
eq(infer.health, 503, "Pact of Embers: 0.3% zycia na sekunde")
eq(hitsBy(infer, adjFire, before)[1].min, -11, "piekielny ogien obok: 11%")
cast(2107, infer)
check(not AURAS.isActive(infer, "Pact of Embers"), "Demonic Pact gasi Pact of Embers")
check(infer.conditions[conditionKey(CONDITION_ATTRIBUTES, CONDITIONID_DEFAULT, 40000 + 2108)] == nil, "rezerwacja zycia zdjeta")
adjFire:remove()
reset(infer)

-- Ember Skin: odpornosc i zwrot
check(cast(2102, infer), "Ember Skin")
eq(infer.health, 960, "Ember Skin: 4% zycia")
eq(S.onTakeDamage(infer, nil, 100, COMBAT_FIREDAMAGE, 0, COMBAT_NONE, ORIGIN_SPELL), 89, "Ember Skin: -11% od ognia")
cast(2101, infer, t1)
eq(infer.health, 930, "Fireball 30")
run(4000)
eq(infer.health, 930 + 4 * math.floor(math.floor(30 * 0.25) / 4), "Ember Skin: 25% zaplaty wraca w 4 ratach")
reset(infer)

-- Flame Wall i Fireball przez sciane
check(cast(2103, infer), "Flame Wall: celownik")
eq(infer.health, 1000, "koszt dopiero po kliknieciu")
local wallEnemy = newMonster(303, 101)
before = #hits
click(303, 100)
eq(infer.health, 950, "Flame Wall: 5% zycia")
eq(hitsBy(infer, wallEnemy, before)[1].min, -22, "sciana pali 22% stojacych w niej")
local cdWall = infer.conditions[conditionKey(CONDITION_SPELLCOOLDOWN, CONDITIONID_DEFAULT, 12103)]
check(cdWall and cdWall.params[CONDITION_PARAM_TICKS] == 8000, "Flame Wall: cooldown 8 s po kliknieciu")
local behind = newMonster(305, 100)
before = #hits
cast(2101, infer, behind)
eq(hitsBy(infer, behind, before)[1].min, math.floor(-100 * 1.15 * 1.22), "Fireball przez sciane: +22%")
local splash5 = newMonster(307, 100)
before = #hits
cast(2101, infer, behind)
eq(#hitsBy(infer, splash5, before), 1, "piekielny Fireball: wybuch 5x5")
before = #hits
run(1000)
eq(#hitsBy(infer, wallEnemy, before), 1, "sciana pali co sekunde")
run(6000)
check(not S.crossesWall(infer, infer:getPosition(), behind:getPosition()), "sciana znika po 6 s")
for _, m in ipairs({wallEnemy, behind, splash5}) do m:remove() end
reset(infer)

-- Meteor: opoznienie i imp z krateru
check(cast(2106, infer), "Meteor: celownik")
local met = newMonster(304, 100)
before = #hits
click(304, 100)
eq(#hitsBy(infer, met, before), 0, "meteor jeszcze leci")
run(1300)
h = hitsBy(infer, met, before)
check(#h == 2 and h[1].type == COMBAT_FIREDAMAGE and h[2].type == COMBAT_PHYSICALDAMAGE and h[1].min == -75,
	"Meteor: 150% pol ogien, pol fizyczne")
eq(#S.summonsOf(infer, "imp"), 1, "z krateru wychodzi imp")
met:remove()
reset(infer)

-- Meteor Shower (dawniej Firestorm): celownik 10x10, 8 meteorow, kazdy 3x3 ogniem
local fs = newMonster(304, 100)
before = #hits
check(cast(2109, infer), "Meteor Shower")
eq(GROUND_FX.pending.size, 10, "Meteor Shower: celownik 10x10")
eq(infer.health, 1000, "Meteor Shower: zycie schodzi dopiero po kliknieciu")
do
	-- kazdy meteor spada na kratke potwora: wszystkie 8 trafia
	local random = math.random
	math.random = function() return 0 end
	click(304, 100)
	eq(infer.health, 880, "Meteor Shower: 12% zycia")
	eq(#hitsBy(infer, fs, before), 0, "meteory jeszcze leca")
	run(3000)
	math.random = random
end
h = hitsBy(infer, fs, before)
eq(#h, 8, "Meteor Shower: 8 meteorow")
check(h[1] and h[1].type == COMBAT_FIREDAMAGE, "Meteor Shower: ogien")
fs:remove()
reset(infer)

-- Archfiend: czary lecza, impy co 3 s ponad limit
check(cast(2112, infer), "Archfiend")
eq(infer.health, 750, "Archfiend: 25% zycia")
cast(2101, infer, t1)
eq(infer.health, 780, "Archfiend: czar leczy o swoj koszt")
run(7000)
local extras = 0
for _, entry in ipairs(S.summonsOf(infer, "imp")) do if entry.extra then extras = extras + 1 end end
check(extras >= 2, "Archfiend: impy co 3 s")
run(5000)
eq(#S.summonsOf(infer, "imp"), 0, "po Archfiend dodatkowe impy znikaja")
reset(infer)
t1:remove() t2:remove()

-- ---------------------------------------------------------------- Confluence (celownik, zywioly po kolei)
local cf = newMonster(104, 104)
elem.mana = 1000
check(cast(1909, elem), "Confluence: celownik")
eq(GROUND_FX.pending.size, 5, "celownik 5x5")
before = #hits
click(104, 104)
eq(elem.mana, 950, "Confluence: 50 many po kliknieciu")
run(4000)
h = hitsBy(elem, cf, before)
check(#h >= 8 and h[1].type == COMBAT_FIREDAMAGE and h[2].type == COMBAT_ENERGYDAMAGE, "Confluence: 8 uderzen, zywioly po kolei")
eq(h[1].min, -22, "Confluence 22% za uderzenie")
cf:remove()
reset(elem)

-- celownik: anulowanie nic nie kosztuje
elem.mana = 1000
cast(1909, elem)
GROUND_FX.pending = nil
eq(elem.mana, 1000, "anulowany celownik nie bierze many")

-- ---------------------------------------------------------------- hak obrazen przez PROFESSION_SPELLS
cast(2005, storm)
local p, pt = PROFESSION_SPELLS.onHealthChange(storm, newMonster(199, 100), 50, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE)
eq(p, 0, "wspolny hak: bariera Storm Shield w onTakeDamage")
reset(storm)

-- ---------------------------------------------------------------- drzewko, blok spells.xml, skrypty
local block = assert(io.open("data/spells/blocks/sorcerer.xml")):read("a")
local xml = assert(io.open("data/spells/spells.xml")):read("a")
local sorcererBlock = xml:match("=== SORCERER BEGIN.-=== SORCERER END") or ""
dofile("data/lib/core/spelltree.lua")
local levels = {1, 1, 6, 12, 12, 18, 24, 24, 30, 36, 36, 42}
local vocations = {"Sorcerer", "Elementalist", "Stormweaver", "Infernalist"}
for id, name in pairs(S.spells) do
	local node = SPELL_TREE.findNode(SPELL_TREE.trees[7], id)
	check(node and node.name == name, name .. ": ta sama nazwa w drzewku (id " .. id .. ")")
	local tag = block:match('(<instant[^>]-name="' .. name .. '"[^>]->.-</instant>)')
	if S.passives[id] then
		check(tag == nil, name .. ": pasyw bez wpisu w bloku")
	else
		check(tag ~= nil, name .. ": wpis w bloku")
		if tag then
			eq(tonumber(tag:match('spellid="(%d+)"')), 10000 + id, name .. ": spellid = 10000 + id")
			check(tag:match('words="' .. name:lower() .. '"') ~= nil, name .. ": slowa = nazwa malymi literami")
			eq(tonumber(tag:match('level="(%d+)"')), levels[id % 100], name .. ": level rzedu")
			check(tag:match('needlearn="0"') ~= nil, name .. ": needlearn=0 (bramka w onSpellCheck)")
			for _, vocation in ipairs(vocations) do
				check(tag:match('<vocation name="' .. vocation .. '"') ~= nil, name .. ": wokacja " .. vocation)
			end
			local script = tag:match('script="([^"]+)"')
			local file = script and io.open("data/spells/scripts/" .. script)
			check(file ~= nil, name .. ": plik skryptu istnieje")
			if file then
				local text = file:read("a")
				file:close()
				check(text:find("SORCERER.onCast(" .. id .. ",", 1, true) ~= nil, name .. ": skrypt wola SORCERER.onCast(" .. id .. ")")
			end
			if S.aimed[id] or S.lifeCost[id] then
				check(tag:match('mana="0"') ~= nil, name .. ": celownik / magia krwi - mana=0 w spells.xml")
			end
			check(sorcererBlock:find('name="' .. name .. '"', 1, true) ~= nil, name .. ": wstawiony do spells.xml")
		end
	end
end

print(string.format("sorcerer_spells: %d sprawdzen, %d bledow", checks, failures))
os.exit(failures == 0 and 0 or 1)
