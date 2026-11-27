-- Test lib/core/spells_shadow.lua na atrapie silnika: liczby z rozpiski (1 i 10 punktow, progi),
-- krytyk w Lua i Sneak Attack, Hidden (Vanish, Nightcloak, Ambush, Contract, Smoke Bomb, Silent
-- Death), pasywy, pulapki i miny Saboteura (limity, wyzwalanie, lancuch, Detonation, Chain Reaction,
-- Tripwire, Shrapnel Charge, Demolition, Field Workshop), Trickster (unik, Guile, iluzje, Blink,
-- Misdirection, Escape Artist, Distortion, Shadow Clone, Grand Illusion, Master of Tricks) oraz
-- spojnosc bloku spells.xml z drzewkiem (nazwy, spellid = 10000 + id, poziomy rzedow, skrypty).
--   cd ~/tfs1098/server && lua5.4 tests/shadow_spells.lua

local clock = 1000000
os.mtime = function() return clock end

-- ---------------------------------------------------------------- stale silnika
COMBAT_NONE, COMBAT_HEALING, COMBAT_PHYSICALDAMAGE, COMBAT_FIREDAMAGE = 0, 1, 2, 3
ORIGIN_NONE, ORIGIN_CONDITION, ORIGIN_SPELL, ORIGIN_MELEE, ORIGIN_RANGED = 0, 1, 2, 3, 4
CONDITION_ATTRIBUTES, CONDITION_INVISIBLE, CONDITION_HASTE, CONDITION_PARALYZE = 1, 2, 3, 4
CONDITION_ROOT, CONDITION_SPELLCOOLDOWN, CONDITION_FIRE = 5, 6, 7
CONDITIONID_DEFAULT, CONDITIONID_COMBAT = 0, 1
CONDITION_PARAM_SUBID, CONDITION_PARAM_TICKS, CONDITION_PARAM_SPEED = 1, 2, 3
CONDITION_PARAM_STAT_MAXMANAPOINTSPERCENT = 4
CONDITION_PARAM_SPECIALSKILL_CRITICALHITCHANCE, CONDITION_PARAM_SPECIALSKILL_CRITICALHITAMOUNT = 5, 6
SPECIALSKILL_CRITICALHITCHANCE, SPECIALSKILL_CRITICALHITAMOUNT = 0, 1
SPECIALSKILL_LIFELEECHCHANCE, SPECIALSKILL_LIFELEECHAMOUNT, SPECIALSKILL_MANALEECHCHANCE, SPECIALSKILL_MANALEECHAMOUNT = 2, 3, 4, 5
TILESTATE_PROTECTIONZONE, CONST_PROP_BLOCKSOLID = 1, 2
MESSAGE_STATUS_SMALL, TALKTYPE_MONSTER_SAY = 1, 2
for i, name in ipairs({"CONST_ME_NONE", "CONST_ME_POFF", "CONST_ME_BLOCKHIT", "CONST_ME_HITAREA", "CONST_ME_DRAWBLOOD",
		"CONST_ME_EXPLOSIONAREA", "CONST_ME_FIREAREA", "CONST_ME_EXPLOSIONHIT", "CONST_ME_TELEPORT", "CONST_ME_MAGIC_BLUE",
		"CONST_ME_MAGIC_GREEN", "CONST_ME_MORTAREA", "CONST_ME_CRITICAL_DAMAGE", "CONST_ME_STUN", "CONST_ME_YELLOW_RINGS",
		"CONST_ME_GROUNDSHAKER", "CONST_ME_PURPLESMOKE", "CONST_ME_BLACKSMOKE", "CONST_ANI_THROWINGKNIFE",
		"CONST_ANI_THROWINGSTAR", "CONST_ANI_EXPLOSION", "CONST_ANI_SMALLSTONE", "CONST_ANI_WHIRLWINDSWORD"}) do
	_G[name] = i - 1
end
TEXT_EFFECTS = {critical = 3169, evaded = 3171}

-- ---------------------------------------------------------------- zegar i addEvent
local events, nextEvent = {}, 0
function addEvent(fn, delay, ...)
	nextEvent = nextEvent + 1
	events[#events + 1] = {id = nextEvent, at = clock + delay, fn = fn, args = table.pack(...)}
	return nextEvent
end
function stopEvent(id)
	for i = #events, 1, -1 do
		if events[i].id == id then
			table.remove(events, i)
		end
	end
end
local function advance(ms)
	local target = clock + ms
	while true do
		local best
		for i, e in ipairs(events) do
			if e.at <= target and (not best or e.at < events[best].at) then
				best = i
			end
		end
		if not best then
			break
		end
		local e = table.remove(events, best)
		clock = math.max(clock, e.at)
		e.fn(table.unpack(e.args, 1, e.args.n))
	end
	clock = target
end

-- losowosc pod kontrola: math.random() = roll, math.random(n) = 1, math.random(a, b) = a
local roll = 0.99
math.random = function(a, b)
	if a == nil then
		return roll
	end
	if b == nil then
		return 1
	end
	return a
end

-- ---------------------------------------------------------------- mapa i stwory
local effects, distanceEffects, says = {}, {}, {}
local pzTiles, blockedTiles = {}, {}
local function key(x, y, z)
	return x .. ":" .. y .. ":" .. z
end

local PositionMeta = {}
PositionMeta.__index = PositionMeta
function Position(x, y, z)
	if type(x) == "table" then
		x, y, z = x.x, x.y, x.z
	end
	return setmetatable({x = x, y = y, z = z}, PositionMeta)
end
function PositionMeta:sendMagicEffect(e)
	effects[#effects + 1] = {e = e, x = self.x, y = self.y}
end
function PositionMeta:sendDistanceEffect(to, e)
	distanceEffects[#distanceEffects + 1] = e
end
-- Sciany do testow linii wzroku: kazda para (od, do), w ktorej cel lezy na kratce z tej tabeli,
-- jest zaslonieta ("x:y" -> true).
local walls = {}
function PositionMeta:isSightClear(to)
	return not (to and walls[to.x .. ":" .. to.y])
end

local creatures, nextCid = {}, 100
local deathEvents = {}
local registeredEvents = {}

local function conditionKey(kind, id, subId)
	return kind .. ":" .. (id or 1) .. ":" .. (subId or 0)
end

function Condition(kind, id)
	local c = {kind = kind, id = id or CONDITIONID_COMBAT, params = {}}
	function c:setParameter(k, v) self.params[k] = v end
	function c:getEndTime() return self.endTime end
	function c:getTicks() return self.params[CONDITION_PARAM_TICKS] end
	return c
end

local function newCreature(kind, x, y, z)
	nextCid = nextCid + 1
	local c = {cid = nextCid, kind = kind, x = x, y = y, z = z or 7, health = 1000, maxHealth = 1000,
		conditions = {}, events = {}, messages = {}, outfit = {lookType = 128}}
	function c:getId() return self.cid end
	function c:getPosition() return Position(self.x, self.y, self.z) end
	function c:getTile() return Tile(Position(self.x, self.y, self.z)) end
	function c:isPlayer() return self.kind == "player" end
	function c:isMonster() return self.kind == "monster" end
	function c:isRemoved() return creatures[self.cid] == nil end
	function c:getPlayer() return self.kind == "player" and self or nil end
	function c:getHealth() return self.health end
	function c:getMaxHealth() return self.maxHealth end
	function c:setMaxHealth(v) self.maxHealth = v; self.health = math.min(self.health, v) end
	function c:addHealth(v) self.health = math.max(0, math.min(self.maxHealth, self.health + v)) end
	function c:getName() return self.name or "Rat" end
	function c:getTarget() return self.target and creatures[self.target] or nil end
	function c:setTarget(t) self.target = t and t:getId() or nil; return true end
	function c:selectTarget(t) self.target = t:getId(); return true end
	function c:removeTarget(t) if self.target == t:getId() then self.target = nil end end
	function c:searchTarget() self.searched = true; return true end
	function c:getMaster() return self.master and creatures[self.master] or nil end
	function c:setMaster(m) self.master = m and m:getId() or nil; return true end
	function c:getType() local s = self; return {isBoss = function() return s.boss == true end} end
	function c:registerEvent(name) self.events[name] = true end
	function c:getOutfit() return self.outfit end
	function c:setOutfit(o) self.outfit = o end
	function c:rename(name) self.name = name end
	function c:teleportTo(p) self.x, self.y, self.z = p.x, p.y, p.z; return true end
	function c:move() self.moved = (self.moved or 0) + 1 end
	function c:getDirection() return self.direction or 2 end
	function c:remove() creatures[self.cid] = nil end
	function c:addCondition(cond)
		local k = conditionKey(cond.kind, cond.id, cond.params[CONDITION_PARAM_SUBID])
		local ticks = cond.params[CONDITION_PARAM_TICKS] or 0
		cond.endTime = ticks > 0 and clock + ticks or math.huge
		local old = self.conditions[k]
		if old and old.endTime > cond.endTime then
			return true -- silnik nie skraca warunku (Condition::updateCondition)
		end
		self.conditions[k] = cond
		return true
	end
	function c:removeCondition(kind, id, subId)
		self.conditions[conditionKey(kind, id or CONDITIONID_COMBAT, subId)] = nil
	end
	function c:getCondition(kind, id, subId)
		local cond = self.conditions[conditionKey(kind, id, subId)]
		if cond and cond.endTime < clock then
			self.conditions[conditionKey(kind, id, subId)] = nil
			return nil
		end
		return cond
	end
	creatures[c.cid] = c
	return c
end

local function newPlayer(x, y, vocation)
	local p = newCreature("player", x, y)
	p.vocation = vocation or 22
	p.points = {}
	p.mana, p.maxMana = 500, 500
	p.special = {[0] = 0, [1] = 0, [2] = 0, [3] = 0, [4] = 0, [5] = 0}
	p.baseSpeed = 220
	function p:getVocation() local s = self; return {getId = function() return s.vocation end} end
	function p:getMana() return self.mana end
	function p:getMaxMana() return self.maxMana end
	function p:addMana(v) self.mana = math.max(0, math.min(self.maxMana, self.mana + v)) end
	function p:addManaSpent() end
	function p:getSpecialSkill(i)
		local value = self.special[i]
		for _, cond in pairs(self.conditions) do
			if i == 0 and cond.params[CONDITION_PARAM_SPECIALSKILL_CRITICALHITCHANCE] then
				value = value + cond.params[CONDITION_PARAM_SPECIALSKILL_CRITICALHITCHANCE]
			elseif i == 1 and cond.params[CONDITION_PARAM_SPECIALSKILL_CRITICALHITAMOUNT] then
				value = value + cond.params[CONDITION_PARAM_SPECIALSKILL_CRITICALHITAMOUNT]
			end
		end
		return value
	end
	function p:getBaseSpeed() return self.baseSpeed end
	function p:sendTextMessage(_, text) self.messages[#self.messages + 1] = text end
	function p:sendCancelMessage(text) self.messages[#self.messages + 1] = text end
	function p:say(text) says[#says + 1] = text end
	function p:getParty() return nil end
	return p
end

local function newMonster(x, y, health)
	local m = newCreature("monster", x, y)
	m.health, m.maxHealth = health or 1000, health or 1000
	return m
end

function Creature(id)
	if type(id) == "table" then
		return id
	end
	return creatures[id]
end
function Player(id)
	local c = creatures[id]
	return c and c.kind == "player" and c or nil
end
function Variant(id)
	return {getNumber = function() return id end}
end

Game = {}
function Game.getSpectators(p, multi, onlyPlayers, minX, maxX, minY, maxY)
	-- jak Map::getSpectators: zasieg 0 = caly widok klienta
	if maxX == 0 then maxX = 11 end
	if maxY == 0 then maxY = 11 end
	local result = {}
	for _, c in pairs(creatures) do
		if c.z == p.z and math.abs(c.x - p.x) <= maxX and math.abs(c.y - p.y) <= (maxY or maxX)
				and (not onlyPlayers or c.kind == "player") then
			result[#result + 1] = c
		end
	end
	table.sort(result, function(a, b) return a.cid < b.cid end)
	return result
end
local function occupied(x, y, z)
	for _, c in pairs(creatures) do
		if c.x == x and c.y == y and c.z == z then
			return true
		end
	end
	return false
end
function Game.createMonster(name, p, extended)
	local x, y = p.x, p.y
	if occupied(x, y, p.z) then
		if not extended then
			return nil
		end
		local found = false
		for r = 1, 2 do
			for dx = -r, r do
				for dy = -r, r do
					if not found and not occupied(p.x + dx, p.y + dy, p.z) then
						x, y, found = p.x + dx, p.y + dy, true
					end
				end
			end
		end
		if not found then
			return nil
		end
	end
	local m = newMonster(x, y, 100)
	m.typeName = name
	return m
end

function Tile(p)
	local k = key(p.x, p.y, p.z)
	return {
		getGround = function() return not blockedTiles[k] end,
		hasFlag = function(_, flag) return flag == TILESTATE_PROTECTIONZONE and pzTiles[k] == true end,
		hasProperty = function() return blockedTiles[k] == true end,
		getCreatureCount = function() return occupied(p.x, p.y, p.z) and 1 or 0 end,
		getCreatures = function()
			local list = {}
			for _, c in pairs(creatures) do
				if c.x == p.x and c.y == p.y and c.z == p.z then
					list[#list + 1] = c
				end
			end
			table.sort(list, function(a, b) return a.cid < b.cid end)
			return list
		end,
		getHouse = function() return nil end,
	}
end

-- doTargetCombat: jak silnik - wspolny hak obrazen (wartosci dodatnie), odjecie zycia, smierc
local hits = {}
function doTargetCombat(cid, target, combatType, minimum, maximum, effectId, origin, blockArmor, blockShield, ignore)
	local attacker = creatures[cid]
	local value = -math.floor((minimum + maximum) / 2)
	hits[#hits + 1] = {target = target.cid, value = value, origin = origin, type = combatType, ignore = ignore,
		blockArmor = blockArmor}
	local primary = PROFESSION_SPELLS.onHealthChange(target, attacker, value, combatType, 0, COMBAT_NONE, origin)
	target.health = target.health - primary
	if target.health <= 0 then
		target.health = 0
		for name in pairs(target.events) do
			if deathEvents[name] then
				deathEvents[name](target)
			end
		end
		creatures[target.cid] = nil
		if attacker then
			PROFESSION_SPELLS.onKill(attacker, target)
		end
	end
	return true
end

-- ---------------------------------------------------------------- wspolne moduly
SPELL_TREE = {maxPoints = 10}
function SPELL_TREE.treesFor(player) return {player} end
function SPELL_TREE.findNode(trees, id) return {id = id} end
function SPELL_TREE.points(player, node) return player.points and player.points[node.id] or 0 end

SPELL_DAMAGE = {values = function() return -100, -100 end}

local aims = {}
GROUND_FX = {replaced = 0, cleared = 0}
function GROUND_FX.newOwner() GROUND_FX.counter = (GROUND_FX.counter or 0) + 1; return GROUND_FX.counter end
function GROUND_FX.viewers(p) return Game.getSpectators(p, false, true, 17, 17, 12, 12) end
function GROUND_FX.replace() GROUND_FX.replaced = GROUND_FX.replaced + 1 end
function GROUND_FX.clear() GROUND_FX.cleared = GROUND_FX.cleared + 1 end
function GROUND_FX.effect() end
function GROUND_FX.requestAim(player, keyName, size, callback)
	aims[player.cid] = {key = keyName, size = size, callback = callback}
end
local function click(player, x, y)
	local aim = aims[player.cid]
	aims[player.cid] = nil
	assert(aim, "brak celownika")
	aim.callback(player, Position(x, y, 7))
end

CASTING = {}
function CASTING.start(player, config, variant, cast)
	CASTING.last = config
	return cast(player, variant) ~= false
end

PARTICLES = {}
dofile("data/lib/core/auras.lua")
dofile("data/lib/core/profession_spells.lua")
dofile("data/lib/core/totems.lua")
dofile("data/lib/core/spells_shadow.lua")

-- haki smierci z data/scripts/creaturescripts/shadow_spells.lua (CreatureEvent atrapa)
function CreatureEvent(name)
	local e = {name = name}
	function e:register() deathEvents[self.name] = self.onDeath end
	return e
end
dofile("data/scripts/creaturescripts/shadow_spells.lua")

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
local function lastHit()
	return hits[#hits]
end
local function reset()
	for cid in pairs(creatures) do
		creatures[cid] = nil
	end
	for _, k in ipairs({"hidden", "lastCombat", "sneakUntil", "silent", "contract", "smoke", "critWindow",
			"devices", "sprung", "chains", "illusions", "guile", "buffs", "feint", "redirect", "escapeAt",
			"concussed", "clone"}) do
		SHADOW.state[k] = {}
	end
	SHADOW.state.loopRunning = false
	events, hits, effects, says = {}, {}, {}, {}
	AURAS.active = {}
	TOTEMS.byOwner = {}
	roll = 0.99
	clock = clock + 100000
end
local function cast(player, id, target)
	return SHADOW.cast(player, Variant(target and target.cid or 0), id)
end

-- ---------------------------------------------------------------- liczby z rozpiski
local function at(id, k, p) return SHADOW.valueAt(id, k, p) end
local expected = {
	{1301, "damage", 120, 165}, {1301, "critChance", 24, 60}, {1302, "delay", 4.0, 2.2}, {1302, "speed", 6, 24},
	{1303, "damage", 62, 80}, {1304, "damage", 210, 300}, {1304, "critDamage", 22, 40},
	{1305, "duration", 3.3, 6}, {1305, "cooldown", 33, 24}, {1306, "life", 5.5, 10}, {1306, "vanish", 5.5, 10},
	{1307, "critChance", 1, 10}, {1307, "penetration", 3, 30}, {1308, "duration", 5.5, 10}, {1308, "reduction", 5.5, 10},
	{1309, "damage", 150, 195}, {1309, "critChance", 12, 30}, {1309, "hide", 1.2, 3}, {1310, "damage", 66, 120},
	{1311, "critDamage", 4, 40}, {1311, "cooldown", 0.15, 0.6}, {1312, "duration", 5.5, 10}, {1312, "damage", 11, 20},
	{1401, "damage", 105, 150}, {1402, "clamp", 1.6, 3.4}, {1402, "damage", 55, 100}, {1403, "damage", 115, 160},
	{1404, "line", 85, 130}, {1404, "anchor", 66, 120}, {1405, "damage", 125, 170}, {1406, "bonus", 3.3, 6},
	{1407, "damage", 150, 240}, {1408, "damage", 55, 100}, {1408, "concussion", 1.6, 2.5}, {1409, "perLink", 3, 12},
	{1410, "damage", 66, 120}, {1411, "rebuild", 4.5, 2.7}, {1411, "reduction", 5.5, 10}, {1411, "blast", 66, 120},
	{1412, "damage", 330, 600},
	{1501, "damage", 110, 155}, {1501, "redirect", 1.1, 2}, {1502, "duration", 6.5, 11}, {1502, "life", 11, 20},
	{1503, "cooldown", 11.5, 7}, {1504, "damage", 100, 145}, {1504, "perGuile", 22, 40}, {1505, "evasion", 11, 20},
	{1506, "redirect", 2.2, 4}, {1506, "evasion", 11, 20}, {1507, "duration", 11, 20}, {1507, "echo", 33, 60},
	{1508, "evasion", 11, 20}, {1508, "duration", 10, 100}, {1509, "chance", 11, 20}, {1510, "damage", 110, 200},
	{1511, "evasion", 1, 10}, {1511, "speed", 1, 10}, {1512, "duration", 11, 20}, {1512, "evasion", 11, 20},
}
for _, e in ipairs(expected) do
	near(at(e[1], e[2], 1), e[3], e[1] .. " " .. e[2] .. " przy 1 pkt")
	near(at(e[1], e[2], 10), e[4], e[1] .. " " .. e[2] .. " przy 10 pkt")
end
local steps = {{1310, 1, 2, 3}, {1410, 3, 4, 6}, {1502, 1, 2, 3}, {1503, 3, 4, 5}, {1510, 3, 4, 6}, {1401, 1, 1, 2}}
for _, s in ipairs(steps) do
	eq(SHADOW.stepAt(s[1], 1), s[2], s[1] .. " prog przy 1 pkt")
	eq(SHADOW.stepAt(s[1], 5), s[3], s[1] .. " prog przy 5 pkt")
	eq(SHADOW.stepAt(s[1], 10), s[4], s[1] .. " prog przy 10 pkt")
end
eq(SHADOW.stepAt(1410, 7), 5, "Explosive Arsenal: 5 min przy 7 pkt")
local count = 0
for id in pairs(SHADOW.spells) do
	count = count + 1
	check(SHADOW.values[id] ~= nil, id .. ": liczby w SHADOW.values")
	check(SHADOW.passives[id] or SHADOW.handlers[id] ~= nil, id .. ": aktywny czar ma handler")
end
eq(count, 36, "36 czarow Shadowa")
check(PROFESSION_SPELLS.modules.shadow ~= nil and PROFESSION_SPELLS.byVocation[24] ~= nil, "modul zarejestrowany dla Shadowa i podklas")

-- ---------------------------------------------------------------- krytyk, Backstab, Sneak Attack
reset()
local assassin = newPlayer(100, 100, 22)
local rat = newMonster(101, 100)
roll = 0.30 -- 30 > 24% premii Backstab: bez krytyka
check(cast(assassin, 1301, rat), "Backstab sie rzuca")
eq(lastHit().value, 120, "Backstab 1 pkt: 120% obrazen broni")
eq(lastHit().origin, ORIGIN_CONDITION, "trafienie z krytykiem z Lua idzie jako ORIGIN_CONDITION (bez drugiego rzutu silnika)")
roll = 0.20 -- 20 < 24: krytyk (+50% bazowo)
cast(assassin, 1301, rat)
eq(lastHit().value, 180, "Backstab z krytykiem: 120% * 1.5")
rat.target = assassin.cid
roll = 0.20
cast(assassin, 1301, rat)
eq(lastHit().value, 120, "Backstab: bez premii do krytyka, gdy cel atakuje gracza")
rat.target = nil
assassin.special[SPECIALSKILL_CRITICALHITAMOUNT] = 2000 -- +20% z przedmiotow
roll = 0.0
cast(assassin, 1301, rat)
eq(lastHit().value, 204, "krytyk liczy tez obrazenia krytyczne z przedmiotow (120 * 1.7)")
assassin.special[SPECIALSKILL_CRITICALHITAMOUNT] = 0

-- leech z przedmiotow dla ORIGIN_CONDITION
assassin.health = 500
assassin.special[SPECIALSKILL_LIFELEECHCHANCE], assassin.special[SPECIALSKILL_LIFELEECHAMOUNT] = 10000, 1000
roll = 0.99
cast(assassin, 1301, rat)
eq(assassin.health, 512, "leech 10% z 120 obrazen oddany recznie")
assassin.special[SPECIALSKILL_LIFELEECHCHANCE], assassin.special[SPECIALSKILL_LIFELEECHAMOUNT] = 0, 0

-- ---------------------------------------------------------------- Vanish i Hidden
reset()
assassin = newPlayer(100, 100, 22)
assassin.points[1305] = 1
rat = newMonster(102, 100)
rat.target = assassin.cid
check(cast(assassin, 1305), "Vanish sie rzuca")
check(SHADOW.isHidden(assassin), "Vanish: Hidden")
eq(rat.target, nil, "Vanish: potwor gubi gracza jako cel")
check(rat.searched, "Vanish: potwor szuka innego celu")
local cd = assassin:getCondition(CONDITION_SPELLCOOLDOWN, CONDITIONID_DEFAULT, 11305)
check(cd and cd.endTime - clock == 33000, "Vanish: cooldown 33 s przy 1 pkt")
doTargetCombat(rat.cid, assassin, COMBAT_PHYSICALDAMAGE, -10, -10, 0, ORIGIN_MELEE)
check(SHADOW.isHidden(assassin), "Vanish: trafienie w pierwszych 1.5 s nie ujawnia")
advance(1600)
doTargetCombat(rat.cid, assassin, COMBAT_PHYSICALDAMAGE, -10, -10, 0, ORIGIN_MELEE)
check(not SHADOW.isHidden(assassin), "Vanish: trafienie po 1.5 s ujawnia")
SHADOW.hide(assassin, 3300, {})
advance(3400)
check(not SHADOW.isHidden(assassin), "Hidden konczy sie z czasem")

-- Sneak Attack: pierwszy atak z Hidden zawsze krytyczny i +50%
reset()
assassin = newPlayer(100, 100, 22)
rat = newMonster(101, 100)
SHADOW.hide(assassin, 5000, {})
roll = 0.99
cast(assassin, 1301, rat)
eq(lastHit().value, 240, "Sneak Attack: 120% * (1 + 50% + 50%)")
check(not SHADOW.isHidden(assassin), "Sneak Attack ujawnia")
-- zwykly atak z Hidden tez jest Sneak Attackiem (hak obrazen)
SHADOW.hide(assassin, 5000, {})
doTargetCombat(assassin.cid, rat, COMBAT_PHYSICALDAMAGE, -100, -100, 0, ORIGIN_RANGED)
eq(lastHit().value, 100, "atak bronia: atrapa zapisuje wartosc przed hakiem")
check(not SHADOW.isHidden(assassin), "atak bronia ujawnia")

-- Ambush
reset()
assassin = newPlayer(100, 100, 22)
rat = newMonster(101, 100, 5000)
check(not cast(assassin, 1304, rat), "Ambush bez Hidden sie nie rzuca")
SHADOW.hide(assassin, 5000, {})
check(cast(assassin, 1304, rat), "Ambush z Hidden")
eq(lastHit().value, 466, "Ambush: 210% * (1 + 50% + 50% + 22%)")
check(not SHADOW.isHidden(assassin), "Ambush bez zabicia ujawnia")
local weak = newMonster(101, 101, 50)
SHADOW.hide(assassin, 5000, {})
cast(assassin, 1304, weak)
check(SHADOW.isHidden(assassin), "Ambush, ktory zabija, zostawia w Hidden")

-- Twin Fangs
reset()
assassin = newPlayer(100, 100, 22)
rat = newMonster(101, 100, 5000)
roll = 0.0
assassin.special[SPECIALSKILL_CRITICALHITCHANCE] = 10000
cast(assassin, 1303, rat)
eq(#hits, 2, "Twin Fangs: dwa ciosy")
check(SHADOW.sneakReady(assassin), "Twin Fangs: dwa krytyki = nastepny atak Sneak Attack")
advance(4100)
check(not SHADOW.sneakReady(assassin), "Twin Fangs: okno 4 s")
assassin.special[SPECIALSKILL_CRITICALHITCHANCE] = 0

-- Cut Throat: krytyk chowa
reset()
assassin = newPlayer(100, 100, 22)
rat = newMonster(101, 100, 5000)
roll = 0.05
cast(assassin, 1309, rat)
check(SHADOW.isHidden(assassin), "Cut Throat: krytyk daje Hidden")
eq(hits[1].value, 225, "Cut Throat 1 pkt: 150% * 1.5")

-- Contract
reset()
assassin = newPlayer(100, 100, 22)
assassin.health, assassin.mana = 500, 100
rat = newMonster(103, 100, 50)
cast(assassin, 1306, rat)
check(rat.events.ShadowContractDeath, "Contract: hak smierci na celu")
local other = newPlayer(104, 100, 1)
SHADOW.state.loopRunning = true -- bez tickow w tle
doTargetCombat(other.cid, rat, COMBAT_PHYSICALDAMAGE, -100, -100, 0, ORIGIN_MELEE)
check(SHADOW.isHidden(assassin), "Contract: smierc celu (cudza reka) daje Hidden")
eq(assassin.health, 555, "Contract: +5.5% zycia")
eq(assassin.mana, 127, "Contract: +5.5% many")
-- cios Assassina z Hidden, ktory zabija cel Contract: Hidden z Contract zostaje
rat = newMonster(103, 100, 50)
cast(assassin, 1306, rat)
SHADOW.hide(assassin, 5000, {})
roll = 0.99
cast(assassin, 1301, rat)
check(SHADOW.isHidden(assassin), "Contract: zabicie celu wlasnym ciosem z Hidden zostawia Hidden z Contract")

-- Smoke Bomb
reset()
assassin = newPlayer(100, 100, 22)
rat = newMonster(101, 100)
cast(assassin, 1308)
check(SHADOW.isHidden(assassin) and SHADOW.inSmoke(assassin), "Smoke Bomb: Hidden w chmurze")
advance(1600)
doTargetCombat(rat.cid, assassin, COMBAT_PHYSICALDAMAGE, -100, -100, 0, ORIGIN_MELEE)
eq(assassin.health, 1000 - 95, "Smoke Bomb: 5.5% mniej obrazen w chmurze")
check(not SHADOW.isHidden(assassin), "Smoke Bomb: trafienie ujawnia")
advance(1750)
check(SHADOW.isHidden(assassin), "Smoke Bomb: ponowne Hidden 1.5 s po walce")
advance(10000)
check(not SHADOW.inSmoke(assassin), "Smoke Bomb: chmura znika")

-- Nightcloak (aura)
reset()
assassin = newPlayer(100, 100, 22)
assassin.points[1302] = 1
SHADOW.state.lastCombat[assassin.cid] = clock
cast(assassin, 1302)
check(AURAS.isActive(assassin, "Nightcloak"), "Nightcloak wlaczony")
check(assassin.conditions[conditionKey(CONDITION_ATTRIBUTES, CONDITIONID_DEFAULT, 41302)] ~= nil, "Nightcloak: rezerwacja many (40000 + id)")
advance(3500)
check(not SHADOW.isHidden(assassin), "Nightcloak: jeszcze nie (4 s przy 1 pkt)")
advance(1000)
check(SHADOW.isHidden(assassin), "Nightcloak: Hidden po 4 s spokoju")
local haste = assassin.conditions[conditionKey(CONDITION_HASTE, CONDITIONID_DEFAULT, SHADOW.hidden.speedSubId)]
check(haste and haste.params[CONDITION_PARAM_SPEED] == 13, "Nightcloak: +6% szybkosci w Hidden")
cast(assassin, 1302)
check(not AURAS.isActive(assassin, "Nightcloak"), "Nightcloak wylaczony tymi samymi slowami")
check(assassin.conditions[conditionKey(CONDITION_ATTRIBUTES, CONDITIONID_DEFAULT, 41302)] == nil, "Nightcloak: rezerwacja oddana")
-- audyt 09-02: relog w Hidden - silnik oddaje zapisany warunek, pamiec modulu jest juz pusta
reset()
assassin = newPlayer(100, 100, 22)
SHADOW.hide(assassin, 600000, {source = "nightcloak"})
local hiddenKey = conditionKey(CONDITION_INVISIBLE, CONDITIONID_COMBAT, SHADOW.hidden.subId)
check(assassin.conditions[hiddenKey] ~= nil, "Hidden: warunek niewidzialnosci zalozony")
SHADOW.refresh(assassin)
check(assassin.conditions[hiddenKey] ~= nil and SHADOW.isHidden(assassin), "refresh nie zdejmuje ukrycia, o ktorym modul wie")
SHADOW.forget(assassin.cid)
check(assassin.conditions[hiddenKey] ~= nil, "relog: warunek wraca z zapisu postaci (stan przed poprawka)")
SHADOW.refresh(assassin)
check(assassin.conditions[hiddenKey] == nil, "relog: refresh zdejmuje niewidzialnosc bez wpisu w module")
check(not SHADOW.isHidden(assassin), "relog: postac nie jest Hidden")

-- Silent Death
reset()
assassin = newPlayer(100, 100, 22)
rat = newMonster(101, 100, 5000)
cast(assassin, 1312)
check(SHADOW.isHidden(assassin), "Silent Death: Hidden")
doTargetCombat(rat.cid, assassin, COMBAT_PHYSICALDAMAGE, -10, -10, 0, ORIGIN_MELEE)
check(SHADOW.isHidden(assassin), "Silent Death: trafienie nie ujawnia")
cast(assassin, 1301, rat)
eq(lastHit().value, 266, "Silent Death: Sneak Attack i +11% (120 * 1.11 * 2 = 266.4)")
check(SHADOW.isHidden(assassin), "Silent Death: atak nie ujawnia")
local victim = newMonster(101, 101, 10)
local before = SHADOW.state.silent[assassin.cid].expires
cast(assassin, 1301, victim)
eq(SHADOW.state.silent[assassin.cid].expires - before, 1000, "Silent Death: zabicie przedluza o 1 s")

-- pasywy i Opportunist
reset()
assassin = newPlayer(100, 100, 22)
assassin.points[1307], assassin.points[1311] = 10, 10
SHADOW.refresh(assassin)
eq(assassin:getSpecialSkill(SPECIALSKILL_CRITICALHITCHANCE), 1000, "Deadly Precision 10 pkt: +10% krytyka (setne procenta)")
eq(assassin:getSpecialSkill(SPECIALSKILL_CRITICALHITAMOUNT), 4000, "Opportunist 10 pkt: +40% obrazen krytycznych")
SHADOW.cooldown(assassin, 1305, 20000)
rat = newMonster(101, 100, 50000)
roll = 0.0
cast(assassin, 1301, rat)
check(lastHit().ignore == true, "Deadly Precision: krytyk z przebiciem omija pancerz i odpornosci")
local cdLeft = assassin:getCondition(CONDITION_SPELLCOOLDOWN, CONDITIONID_DEFAULT, 11305).endTime - clock
eq(cdLeft, 19400, "Opportunist: krytyk skraca cooldown Vanish o 0.6 s")
cast(assassin, 1301, rat)
cast(assassin, 1301, rat)
cdLeft = assassin:getCondition(CONDITION_SPELLCOOLDOWN, CONDITIONID_DEFAULT, 11305).endTime - clock
eq(cdLeft, 18800, "Opportunist: najwyzej 2 razy na sekunde")
assassin.points[1307], assassin.points[1311] = 0, 0
SHADOW.refresh(assassin)
eq(assassin:getSpecialSkill(SPECIALSKILL_CRITICALHITCHANCE), 0, "pasyw bez punktow zdjety")

-- Death Blossom: kolejne kwitnienie po krytyku
reset()
assassin = newPlayer(100, 100, 22)
local r1, r2 = newMonster(101, 100, 50000), newMonster(99, 100, 50000)
roll = 0.99
cast(assassin, 1310)
eq(#hits, 2, "Death Blossom: tnie wszystkich wokol")
advance(1000)
eq(#hits, 2, "Death Blossom: bez krytyka nie kwitnie drugi raz")
roll = 0.0
assassin.special[SPECIALSKILL_CRITICALHITCHANCE] = 10000
hits = {}
cast(assassin, 1310)
advance(1000)
eq(#hits, 4, "Death Blossom 1 pkt: po krytyku jedno kwitnienie wiecej")
assassin.special[SPECIALSKILL_CRITICALHITCHANCE] = 0

-- ---------------------------------------------------------------- Saboteur
reset()
local saboteur = newPlayer(100, 100, 23)
check(cast(saboteur, 1401), "Blade Trap: celownik")
eq(saboteur.mana, 500, "Blade Trap: mana dopiero po kliknieciu")
click(saboteur, 103, 100)
eq(saboteur.mana, 488, "Blade Trap: 12 many po kliknieciu")
eq(#SHADOW.state.devices[saboteur.cid], 1, "Blade Trap postawiona")
check(GROUND_FX.replaced > 0, "pulapka widoczna (GROUND_FX)")
rat = newMonster(103, 100, 5000)
local rat2 = newMonster(104, 101, 5000)
advance(300)
eq(#hits, 0, "pulapka uzbraja sie po 0.5 s")
advance(300)
eq(#hits, 2, "Blade Trap: ostrza 3x3 (dwa potwory)")
eq(hits[1].value, 105, "Blade Trap 1 pkt: 105%")
advance(600)
eq(#hits, 4, "Blade Trap: uzbraja sie ponownie raz")
advance(600)
eq(#hits, 4, "Blade Trap: potem zuzyta")
eq(SHADOW.state.devices[saboteur.cid], nil, "zuzyta pulapka znika")
eq(#SHADOW.state.sprung[saboteur.cid], 1, "zuzyta pulapka zapamietana dla Field Workshop")
-- potwor gdzies na ekranie nie odpala pulapki (zasieg 0 w getSpectators = caly widok)
reset()
saboteur = newPlayer(100, 100, 23)
cast(saboteur, 1401)
click(saboteur, 103, 100)
rat = newMonster(108, 104, 5000)
advance(1000)
eq(#hits, 0, "pulapke odpala tylko wrog na jej kratce")
-- aim poza zasiegiem
cast(saboteur, 1401)
click(saboteur, 107, 100)
eq(#SHADOW.state.devices[saboteur.cid], 1, "Blade Trap: dalej niz 5 kratek - nie")

-- limit pulapek: 4, nowa zastepuje najstarsza
reset()
saboteur = newPlayer(100, 100, 23)
for i = 1, 5 do
	cast(saboteur, 1401)
	click(saboteur, 100 + i, 105)
end
eq(SHADOW.countDevices(saboteur.cid, "trap"), 4, "limit 4 pulapek")
eq(SHADOW.state.devices[saboteur.cid][1].pos.x, 102, "najstarsza pulapka zastapiona")

-- Bear Trap: unieruchomienie, bossy krocej
reset()
saboteur = newPlayer(100, 100, 23)
cast(saboteur, 1402)
saboteur.x = 95
rat = newMonster(100, 100, 5000)
advance(600)
local root = rat.conditions[conditionKey(CONDITION_ROOT, CONDITIONID_COMBAT, 0)]
check(root and root.params[CONDITION_PARAM_TICKS] == 1600, "Bear Trap 1 pkt: 1.6 s unieruchomienia")
eq(lastHit().value, 55, "Bear Trap: 55% obrazen")
cast(saboteur, 1402)
local boss = newMonster(95, 100, 5000)
boss.boss = true
saboteur.x = 90
advance(600)
root = boss.conditions[conditionKey(CONDITION_ROOT, CONDITIONID_COMBAT, 0)]
check(root and root.params[CONDITION_PARAM_TICKS] == 800, "Bear Trap: boss o polowe krocej")

-- Remote Mine: lont 4 s, lancuch
reset()
saboteur = newPlayer(100, 100, 23)
cast(saboteur, 1405)
click(saboteur, 104, 100)
cast(saboteur, 1405)
click(saboteur, 105, 101)
rat = newMonster(106, 100, 50000)
advance(3900)
eq(#hits, 0, "mina czeka 4 s")
advance(200)
check(#hits >= 1, "mina wybucha po 4 s")
eq(hits[1].value, 125, "Remote Mine 1 pkt: 125%")

-- Detonation: miny czekaja i wybuchaja razem
reset()
saboteur = newPlayer(100, 100, 23)
saboteur.points[1406] = 1
for _, x in ipairs({102, 106, 110}) do
	cast(saboteur, 1405)
	click(saboteur, x, 100)
	saboteur.x = x
end
saboteur.x = 104
advance(5000)
eq(SHADOW.countDevices(saboteur.cid, "mine"), 3, "z Detonation miny czekaja na rozkaz")
rat = newMonster(106, 101, 50000)
check(cast(saboteur, 1406), "Detonation")
eq(SHADOW.state.devices[saboteur.cid], nil, "Detonation odpala wszystkie ladunki w 8 kratkach")
eq(hits[1].value, 133, "Detonation 1 pkt: 125% * (1 + 2 * 3.3%)")
check(not cast(saboteur, 1406), "Detonation bez ladunkow sie nie rzuca")

-- lancuch i Chain Reaction
reset()
saboteur = newPlayer(100, 100, 23)
saboteur.points[1409] = 10
for _, x in ipairs({101, 104, 107, 110}) do
	SHADOW.placeDevice(saboteur, "fire", {pos = Position(x, 103, 7), armed = true, free = true})
end
rat = newMonster(101, 103, 50000)
local r3 = newMonster(110, 104, 50000)
advance(300)
check(#hits >= 1, "Fire Trap wybucha pod wrogiem")
eq(hits[1].type, COMBAT_FIREDAMAGE, "Fire Trap: ogien")
advance(1500)
eq(SHADOW.state.devices[saboteur.cid] and #SHADOW.state.devices[saboteur.cid] or 0, 1, "lancuch (zasieg 3) odpalil ladunki i zostawil swieza mine")
eq(SHADOW.state.devices[saboteur.cid][1].kind, "mine", "Chain Reaction: lancuch z 4 ogniw zostawia mine")
eq(lastHit().value, 156, "4. ogniwo z Chain Reaction 10 pkt: 115% * (1 + 3 * 12%)")

-- Tripwire
reset()
saboteur = newPlayer(100, 100, 23)
cast(saboteur, 1404)
click(saboteur, 104, 100)
local wire = SHADOW.state.devices[saboteur.cid][1]
eq(#wire.tiles, 5, "Tripwire: linia 5 kratek")
saboteur.x, saboteur.y = 90, 90
rat = newMonster(103, 100, 50000)
advance(600)
eq(hits[1].value, 85, "Tripwire: linia 85%")
eq(#hits, 2, "Tripwire: linia i wybuch kotwicy obok (3x3)")
eq(hits[2].value, 66, "Tripwire: kotwica 66%")

-- Shrapnel Charge
reset()
saboteur = newPlayer(100, 100, 23)
saboteur.direction = 1
cast(saboteur, 1407)
local charge = SHADOW.state.devices[saboteur.cid][1]
eq(#charge.tiles, 17, "Shrapnel Charge: stozek 1+3+3+5+5 kratek")
rat = newMonster(105, 102, 50000)
advance(600)
eq(hits[1].value, 150, "Shrapnel Charge 1 pkt: 150%")

-- Concussion Mine
reset()
saboteur = newPlayer(100, 100, 23)
cast(saboteur, 1408)
click(saboteur, 103, 100)
rat = newMonster(103, 101, 50000)
rat.target = saboteur.cid
advance(4100)
check(SHADOW.state.concussed[rat.cid] ~= nil, "Concussion Mine: oszolomienie")
advance(300)
eq(rat.target, nil, "oszolomiony potwor gubi cel")
advance(2000)
eq(SHADOW.state.concussed[rat.cid], nil, "oszolomienie mija (1.6 s)")

-- Explosive Arsenal
reset()
saboteur = newPlayer(100, 100, 23)
cast(saboteur, 1410)
click(saboteur, 104, 100)
eq(#SHADOW.state.devices[saboteur.cid], 3, "Explosive Arsenal 1 pkt: 3 miny")
eq(SHADOW.countDevices(saboteur.cid, "mine"), 0, "miny z Arsenal poza limitem")

-- Demolition
reset()
saboteur = newPlayer(100, 100, 23)
SHADOW.placeDevice(saboteur, "mine", {pos = Position(110, 100, 7)})
cast(saboteur, 1412)
click(saboteur, 104, 100)
rat = newMonster(106, 102, 50000)
advance(1100)
check(#says >= 1, "Demolition: odliczanie")
eq(#hits, 0, "Demolition: jeszcze nie")
advance(2100)
eq(hits[1].value, 330, "Demolition 1 pkt: 330% w 7x7")
eq(SHADOW.state.devices[saboteur.cid], nil, "Demolition odpala inne ladunki w 8 kratkach")
eq(saboteur.mana, 420, "Demolition: 80 many")

-- Field Workshop (totem)
reset()
saboteur = newPlayer(100, 100, 23)
cast(saboteur, 1401)
click(saboteur, 103, 100)
rat = newMonster(103, 100, 50000)
advance(1800)
eq(SHADOW.state.devices[saboteur.cid], nil, "pulapka zuzyta")
creatures[rat.cid] = nil
check(cast(saboteur, 1411), "Field Workshop: celownik")
click(saboteur, 102, 101)
eq(TOTEMS.count(saboteur, "workshop"), 1, "Field Workshop postawiony (TOTEMS)")
eq(SHADOW.limitOf(saboteur, "trap"), 5, "Field Workshop: +1 pulapka")
eq(SHADOW.limitOf(saboteur, "mine"), 4, "Field Workshop: +1 mina")
advance(5000)
eq(SHADOW.state.devices[saboteur.cid] and SHADOW.state.devices[saboteur.cid][1].kind, "blade", "Field Workshop odbudowal Blade Trap")
check(SHADOW.state.devices[saboteur.cid][1].armedAt <= clock, "odbudowana pulapka od razu uzbrojona")
saboteur.health = 1000
rat = newMonster(101, 100, 50000)
doTargetCombat(rat.cid, saboteur, COMBAT_PHYSICALDAMAGE, -100, -100, 0, ORIGIN_MELEE)
eq(saboteur.health, 1000 - 95, "Field Workshop: 5.5% mniej obrazen w 3 kratkach")
local nearby = newMonster(102, 102, 50000)
hits = {}
advance(16000)
eq(TOTEMS.count(saboteur, "workshop"), 0, "Field Workshop znika po 20 s")
local blastHit = false
for _, h in ipairs(hits) do
	blastHit = blastHit or (h.target == nearby.cid and h.value == 66)
end
check(blastHit, "Field Workshop wybucha 3x3 (66%) na koniec")

-- ---------------------------------------------------------------- Trickster
reset()
local trick = newPlayer(100, 100, 24)
rat = newMonster(101, 100, 50000)
eq(SHADOW.evasion(trick), 0, "bez unikow 0%")
cast(trick, 1505)
eq(SHADOW.evasion(trick), 11, "Blur 1 pkt: 11% uniku")
roll = 0.05
doTargetCombat(rat.cid, trick, COMBAT_PHYSICALDAMAGE, -100, -100, 0, ORIGIN_MELEE)
eq(trick.health, 1000, "unik: trafienie nie wchodzi")
eq(SHADOW.guileOf(trick), 1, "unik: +1 Guile")
eq(#SHADOW.listIllusions(trick, "blur"), 1, "Blur: unik zostawia powidok")
roll = 0.99
doTargetCombat(rat.cid, trick, COMBAT_PHYSICALDAMAGE, -100, -100, 0, ORIGIN_CONDITION)
eq(trick.health, 900, "tyki (ORIGIN_CONDITION) nie sa unikane")
SHADOW.setBuff(trick, "master", 10000)
SHADOW.setBuff(trick, "misdirection", 3000, 20)
trick.points[1511] = 10
eq(SHADOW.evasion(trick), 50, "limit uniku 50%")
SHADOW.state.buffs[trick.cid] = nil
trick.points[1511] = 0

-- Guile: limit, zanik, Cheap Shot
reset()
trick = newPlayer(100, 100, 24)
rat = newMonster(101, 100, 50000)
SHADOW.addGuile(trick, 9)
eq(SHADOW.guileOf(trick), 5, "Guile do 5")
trick.points[1511] = 1
SHADOW.addGuile(trick, 9)
eq(SHADOW.guileOf(trick), 7, "Untouchable: +2 Guile")
check(trick.conditions[conditionKey(CONDITION_HASTE, CONDITIONID_DEFAULT, SHADOW.guile.speedSubId)] ~= nil, "Untouchable: szybciej przy 5+ Guile")
advance(8000)
eq(SHADOW.guileOf(trick), 7, "Guile trzyma sie 8 s")
advance(3000)
eq(SHADOW.guileOf(trick), 3, "potem traci 1 na sekunde (pierwszy zaraz po 8 s)")
check(trick.conditions[conditionKey(CONDITION_HASTE, CONDITIONID_DEFAULT, SHADOW.guile.speedSubId)] == nil, "Untouchable: szybkosc znika ponizej 5 Guile")
cast(trick, 1504, rat)
eq(lastHit().value, 166, "Cheap Shot 1 pkt: 100% + 3 * 22%")
eq(SHADOW.guileOf(trick), 0, "Cheap Shot zuzywa Guile")
SHADOW.addGuile(trick, 2)
cast(trick, 1512)
cast(trick, 1504, rat)
eq(SHADOW.guileOf(trick), 2, "Master of Tricks: Guile sie nie zuzywa")
check(#SHADOW.listIllusions(trick, "trick") >= 1, "Master of Tricks: czar zostawia iluzje")

-- Mirror Image, limit, Distortion, smierc iluzji
reset()
trick = newPlayer(100, 100, 24)
trick.points[1502] = 10
cast(trick, 1502)
eq(#SHADOW.listIllusions(trick, "mirror"), 3, "Mirror Image 10 pkt: 3 iluzje")
local first = SHADOW.listIllusions(trick, "mirror")[1]
eq(creatures[first.cid].maxHealth, 200, "Mirror Image 10 pkt: 20% zycia")
trick.name = "Kot"
cast(trick, 1502)
eq(creatures[SHADOW.listIllusions(trick, "mirror")[3].cid].name, "Kot", "iluzja nosi nazwe gracza")
first = SHADOW.listIllusions(trick, "mirror")[1]
cast(trick, 1502)
eq(#SHADOW.listIllusions(trick, "mirror"), 3, "limit 3 iluzji: nowe zastepuja stare")
check(creatures[first.cid] == nil, "najstarsza iluzja zastapiona")
local victimIllusion = creatures[SHADOW.listIllusions(trick, "mirror")[1].cid]
rat = newMonster(110, 110, 50000)
doTargetCombat(rat.cid, victimIllusion, COMBAT_PHYSICALDAMAGE, -5000, -5000, 0, ORIGIN_MELEE)
eq(SHADOW.guileOf(trick), 1, "iluzja zniszczona przez wroga: +1 Guile")
trick.points[1508] = 1
cast(trick, 1508)
check(AURAS.isActive(trick, "Distortion"), "Distortion wlaczona")
eq(SHADOW.evasion(trick), 11, "Distortion: unik, gdy iluzja w 3 kratkach")
local _, entry = SHADOW.afterimage(trick, "afterimage")
eq(entry.expires - clock, 3300, "Distortion 1 pkt: iluzje zyja 10% dluzej")
advance(12000)
eq(#SHADOW.listIllusions(trick, "mirror"), 0, "iluzje znikaja z czasem")
eq(SHADOW.evasion(trick), 0, "Distortion: bez iluzji obok bez uniku")

-- Feint: powidok przyciaga cel
reset()
trick = newPlayer(100, 100, 24)
rat = newMonster(101, 100, 50000)
rat.target = trick.cid
cast(trick, 1501, rat)
eq(lastHit().value, 110, "Feint 1 pkt: 110%")
local image = SHADOW.listIllusions(trick, "feint")[1]
check(image and rat.target == image.cid, "Feint: cel atakuje powidok")
rat.target = trick.cid
advance(300)
eq(rat.target, image.cid, "Feint: przekierowanie trzyma sie przez czas czaru")

-- Blink
reset()
trick = newPlayer(100, 100, 24)
cast(trick, 1503)
click(trick, 104, 100)
eq(trick.x, 100, "Blink 1 pkt: 4 kratki to za daleko")
cast(trick, 1503)
click(trick, 103, 100)
eq(trick.x, 103, "Blink: przeniesienie")
eq(#SHADOW.listIllusions(trick, "afterimage"), 1, "Blink: powidok na starym miejscu")
cd = trick:getCondition(CONDITION_SPELLCOOLDOWN, CONDITIONID_DEFAULT, 11503)
check(cd and cd.endTime - clock == 11500, "Blink 1 pkt: cooldown 11.5 s")
eq(trick.mana, 480, "Blink: 20 many")
pzTiles[key(105, 100, 7)] = true
cast(trick, 1503)
click(trick, 105, 100)
eq(trick.x, 103, "Blink: nie do strefy ochronnej")

-- Misdirection i Escape Artist
reset()
trick = newPlayer(100, 100, 24)
trick.points[1509] = 10
cast(trick, 1502)
local illusion = creatures[SHADOW.listIllusions(trick, "mirror")[1].cid]
illusion.x, illusion.y = 104, 100
rat = newMonster(100, 101, 50000)
rat.target = trick.cid
cast(trick, 1506)
click(trick, 104, 100)
eq(trick.x, 104, "Misdirection: gracz na miejscu iluzji")
eq(illusion.x, 100, "Misdirection: iluzja na miejscu gracza")
eq(rat.target, illusion.cid, "Misdirection: wrogowie bija iluzje")
eq(SHADOW.evasion(trick), 11, "Misdirection 1 pkt: +11% uniku na 3 s")
advance(5000)
roll = 0.15 -- 15 < 20% Escape Artist, ale >= 0% uniku
local paralyze = Condition(CONDITION_PARALYZE)
paralyze.params[CONDITION_PARAM_TICKS] = 5000
trick:addCondition(paralyze)
doTargetCombat(rat.cid, trick, COMBAT_PHYSICALDAMAGE, -10, -10, 0, ORIGIN_MELEE)
advance(10)
eq(trick.x, 100, "Escape Artist: zamiana z iluzja po trafieniu")
eq(trick:getCondition(CONDITION_PARALYZE), nil, "Escape Artist: zamiana zdejmuje paraliz")
doTargetCombat(rat.cid, trick, COMBAT_PHYSICALDAMAGE, -10, -10, 0, ORIGIN_MELEE)
advance(10)
eq(trick.x, 100, "Escape Artist: najwyzej co 3 s")

-- Shadow Clone
reset()
trick = newPlayer(100, 100, 24)
rat = newMonster(102, 100, 50000)
cast(trick, 1507)
eq(#SHADOW.listIllusions(trick, "clone"), 1, "Shadow Clone przywolany")
eq(CASTING.last.time, 500, "Shadow Clone: 0.5 s rzucania")
roll = 0.99
cast(trick, 1501, rat)
advance(400)
eq(lastHit().value, 36, "Shadow Clone 1 pkt: powtarza 33% ciosu (110 -> 36)")
trick.target = rat.cid
function trick:getTarget() return creatures[self.target] end
hits = {}
advance(2100)
check(#hits >= 1 and hits[1].value == 33, "Shadow Clone bije cel gracza (33% obrazen broni)")

-- Grand Illusion
reset()
trick = newPlayer(100, 100, 24)
local e1, e2, e3, e4 = newMonster(102, 100, 50000), newMonster(98, 100, 50000), newMonster(100, 103, 50000), newMonster(104, 104, 50000)
SHADOW.addGuile(trick, 1)
cast(trick, 1510)
eq(#hits, 4, "Grand Illusion 1 pkt + 1 Guile: 4 kopie na 4 wrogow")
eq(hits[1].value, 110, "Grand Illusion 1 pkt: 110%")
eq(SHADOW.guileOf(trick), 0, "Grand Illusion zuzywa Guile")
check(trick.x ~= 100 or trick.y ~= 100, "Grand Illusion: gracz pojawia sie w miejscu kopii")
eq(#SHADOW.listIllusions(trick, "grand"), 3, "kopie zostaja jako iluzje (jedna to gracz)")
reset()
trick = newPlayer(100, 100, 24)
check(not cast(trick, 1510), "Grand Illusion bez wrogow sie nie rzuca")
-- audyt 09-03: wrog za sciana nie jest celem, a gracz nie przechodzi na druga strone
reset()
trick = newPlayer(100, 100, 24)
newMonster(103, 100, 50000)
for x = 102, 104 do
	for y = 99, 101 do
		walls[x .. ":" .. y] = true
	end
end
check(not cast(trick, 1510), "Grand Illusion: sam wrog za sciana to brak celow")
eq(#hits, 0, "Grand Illusion: wrog za sciana nie dostaje obrazen")
check(trick.x == 100 and trick.y == 100, "Grand Illusion: gracz zostaje po swojej stronie sciany")
local near = newMonster(100, 98, 50000)
SHADOW.addGuile(trick, 1)
check(cast(trick, 1510), "Grand Illusion: wrog w linii wzroku wystarcza do rzucenia")
eq(#hits, 1, "Grand Illusion: trafiony tylko wrog w linii wzroku")
eq(hits[1].target, near.cid, "Grand Illusion: trafiony jest ten widoczny")
check(not walls[trick.x .. ":" .. trick.y], "Grand Illusion: gracz nie laduje za sciana")
-- wrog widoczny, ale wszystkie kratki przy nim zasloniete: cios jest, przeniesienia nie ma
-- (jedyny widoczny kandydat to kratka wroga - silnik stawia kopie obok, czyli za zaslona)
reset()
walls = {}
trick = newPlayer(100, 100, 24)
newMonster(103, 100, 50000)
for x = 102, 104 do
	for y = 99, 101 do
		if not (x == 103 and y == 100) then
			walls[x .. ":" .. y] = true
		end
	end
end
check(cast(trick, 1510), "Grand Illusion: widoczny wrog w zaslonietym otoczeniu jest celem")
eq(#hits, 1, "Grand Illusion: cios bez kopii")
check(trick.x == 100 and trick.y == 100, "Grand Illusion: bez widocznej kopii gracz zostaje w miejscu")
eq(#SHADOW.listIllusions(trick, "grand"), 1, "Grand Illusion: kopia postawiona przez silnik obok wroga zostaje iluzja")
walls = {}

-- forget: stan i iluzje znikaja
reset()
trick = newPlayer(100, 100, 24)
cast(trick, 1502)
SHADOW.addGuile(trick, 3)
SHADOW.placeDevice(trick, "mine", {pos = Position(103, 100, 7)})
PROFESSION_SPELLS.forget(trick.cid)
eq(SHADOW.state.illusions[trick.cid], nil, "forget: iluzje")
eq(SHADOW.state.devices[trick.cid], nil, "forget: urzadzenia")
eq(SHADOW.guileOf(trick), 0, "forget: Guile")

-- ---------------------------------------------------------------- blok spells.xml i drzewko
local block = assert(io.open("data/spells/blocks/shadow.xml")):read("a")
local spellsXml = assert(io.open("data/spells/spells.xml")):read("a")
dofile("data/lib/core/spelltree.lua")
local rowOf = {}
for i, entry in ipairs(SPELL_TREE.layout) do
	rowOf[i] = entry[2]
end
local active = 0
for id, name in pairs(SHADOW.spells) do
	local node = SPELL_TREE.findNode(SPELL_TREE.trees[5], id)
	check(node and node.name == name, name .. ": ta sama nazwa w drzewku (id " .. id .. ")")
	local tag = block:match('(<instant[^>]-name="' .. name .. '"[^>]->)')
	if SHADOW.passives[id] then
		check(tag == nil, name .. ": pasyw bez wpisu w spells.xml")
	else
		active = active + 1
		check(tag ~= nil, name .. ": wpis w bloku")
		if tag then
			eq(tonumber(tag:match('spellid="(%d+)"')), 10000 + id, name .. ": spellid = 10000 + id")
			check(tag:match('words="' .. name:lower() .. '"') ~= nil, name .. ": slowa = nazwa malymi literami")
			check(tag:match('needlearn="0"') ~= nil, name .. ": needlearn=0 (bramka w onSpellCheck)")
			eq(tonumber(tag:match('level="(%d+)"')), SPELL_TREE.rowLevels[rowOf[id % 100] + 1], name .. ": poziom rzedu")
			local script = tag:match('script="([^"]+)"')
			check(script and io.open("data/spells/scripts/" .. script) ~= nil, name .. ": plik skryptu istnieje")
			if SHADOW.aimed[id] then
				check(tag:match('mana="0"') ~= nil, name .. ": czar z celownikiem ma mana=0 w spells.xml")
			end
			local entryXml = block:match('name="' .. name .. '".-</instant>')
			for _, vocation in ipairs({"Shadow", "Assassin", "Saboteur", "Trickster"}) do
				check(entryXml:find('<vocation name="' .. vocation .. '" />', 1, true) ~= nil, name .. ": wokacja " .. vocation)
			end
		end
	end
end
eq(active, 31, "31 czarow aktywnych w bloku")
local inserted = spellsXml:match("<!%-%- === SHADOW BEGIN.-=== %-%->(.-)<!%-%- === SHADOW END === %-%->")
check(inserted ~= nil and inserted:find('spellid="11301"', 1, true) ~= nil, "blok SHADOW wstawiony do spells.xml")

print(string.format("shadow_spells: %d/%d OK", checks - failures, checks))
if failures > 0 then
	os.exit(1)
end
