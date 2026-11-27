-- Test skryptow czarow Maraudera (data/spells/scripts/marauder/*.lua) i nowych mechanik
-- lib/core/spells_marauder.lua na pelniejszej atrapie silnika: kazdy skrypt rzucony na atrapie
-- (bez bledow Lua, z efektem), pasywy, totemy, tick gracza, haki zadawanych obrazen.
-- Uzywa prawdziwych lib/core/profession_spells.lua i lib/core/totems.lua.
--   cd ~/tfs1098/server && lua5.4 tests/marauder_scripts.lua

local checks, failures = 0, 0
local function check(cond, label)
	checks = checks + 1
	if not cond then
		failures = failures + 1
		print("FAIL: " .. label)
	end
end

local clock = 1000000
os.mtime = function() return clock end
math.randomseed(7)

-- Stale silnika: jawne tam, gdzie liczy sie wartosc; efekty i pociski dowolne liczby.
COMBAT_NONE, COMBAT_HEALING, COMBAT_PHYSICALDAMAGE, COMBAT_FIREDAMAGE = 0, 1, 2, 3
COMBAT_ENERGYDAMAGE, COMBAT_EARTHDAMAGE, COMBAT_ICEDAMAGE, COMBAT_HOLYDAMAGE = 4, 5, 6, 7
ORIGIN_NONE, ORIGIN_CONDITION, ORIGIN_SPELL, ORIGIN_MELEE, ORIGIN_RANGED = 0, 1, 2, 3, 4
CONDITION_ATTRIBUTES, CONDITION_FIRE, CONDITION_BLEEDING, CONDITION_PARALYZE = 10, 11, 12, 13
CONDITION_HASTE, CONDITION_SPELLCOOLDOWN, CONDITIONID_DEFAULT = 14, 15, 0
CONDITION_PARAM_SUBID, CONDITION_PARAM_TICKS, CONDITION_PARAM_STAT_MAXMANAPOINTSPERCENT = 1, 2, 3
CONDITION_PARAM_SKILL_FIST, CONDITION_PARAM_OWNER, CONDITION_PARAM_DELAYED = 4, 5, 6
CONDITION_PARAM_STAT_MAXHITPOINTSPERCENT, CONDITION_PARAM_SPEED = 7, 8
COMBAT_PARAM_TYPE, COMBAT_PARAM_EFFECT, COMBAT_PARAM_BLOCKARMOR, CALLBACK_PARAM_LEVELMAGICVALUE = 1, 2, 3, 4
MESSAGE_STATUS_SMALL, MESSAGE_EVENT_ADVANCE = 1, 2
DIRECTION_NORTH, DIRECTION_EAST, DIRECTION_SOUTH, DIRECTION_WEST = 0, 1, 2, 3
RETURNVALUE_NOERROR, RETURNVALUE_YOUAREEXHAUSTED = 0, 1
CONST_PROP_BLOCKPROJECTILE, WEAPON_SHIELD, CONST_SLOT_LEFT, CONST_SLOT_RIGHT = 1, 5, 6, 5
TILESTATE_PROTECTIONZONE = 1
CONDITION_OUTFIT = 14 -- Colossus zmienia wyglad warunkiem outfitu
setmetatable(_G, {__index = function(_, key)
	if type(key) == "string" and (key:match("^CONST_ME_") or key:match("^CONST_ANI_")) then
		return 1
	end
end})

local function newCondition(kind, id)
	return {kind = kind, id = id, params = {}, damages = {},
		setParameter = function(self, k, v) self.params[k] = v end,
		setFormula = function(self, a, b, c, d) self.formula = {a, b, c, d} end,
		setOutfit = function(self, outfit) self.outfit = outfit end, -- Colossus: wyglad na czas czaru
		addDamage = function(self, rounds, time, value) self.damages[#self.damages + 1] = {rounds, time, value} end}
end
Condition = newCondition

-- Pozycje, kratki, stwory ---------------------------------------------------
local creatures = {}
local positionMeta = {}
positionMeta.__index = {
	sendMagicEffect = function() end,
	sendDistanceEffect = function() end,
	isSightClear = function() return true end,
}
function Position(x, y, z)
	return setmetatable({x = x, y = y, z = z or 7}, positionMeta)
end

local nextId = 0x40000000
local function newCreature(kind, x, y)
	nextId = nextId + 1
	local c = {cid = nextId, kind = kind, position = Position(x, y), health = 1000, maxHealth = 1000,
		conditions = {}, messages = {}, removed = false}
	c.getId = function() return c.cid end
	c.getName = function() return c.name or kind end
	c.getPosition = function() return Position(c.position.x, c.position.y, c.position.z) end
	c.isPlayer = function() return kind == "player" end
	c.isMonster = function() return kind == "monster" end
	c.getPlayer = function() return kind == "player" and c or nil end
	c.getMaster = function() return c.master end
	c.setMaster = function(_, m) c.master = m end
	c.isRemoved = function() return c.removed end
	c.getHealth = function() return c.health end
	c.getMaxHealth = function() return c.maxHealth end
	c.setMaxHealth = function(_, v) c.maxHealth = v end
	c.addHealth = function(_, v) c.health = math.max(0, math.min(c.maxHealth, c.health + v)) end
	c.rename = function(_, n) c.name = n end
	c.setOutfit = function(_, o) c.outfit = o end
	c.remove = function() creatures[c.cid] = nil; c.removed = true end
	c.addCondition = function(_, cond)
		local key = cond.kind == CONDITION_ATTRIBUTES and cond.params[CONDITION_PARAM_SUBID] or cond.kind
		c.conditions[key] = cond
	end
	c.removeCondition = function(_, kind2, _, subId)
		if kind2 == CONDITION_ATTRIBUTES then c.conditions[subId] = nil else c.conditions[kind2] = nil end
	end
	c.hasCondition = function(_, kind2, subId)
		if kind2 == CONDITION_SPELLCOOLDOWN then return c.cooldowns and c.cooldowns[subId] ~= nil end
		return c.conditions[kind2] ~= nil
	end
	c.sendTextMessage = function(_, _, text) c.messages[#c.messages + 1] = text end
	c.sendCancelMessage = function(_, text) c.messages[#c.messages + 1] = tostring(text) end
	c.teleportTo = function(_, pos) c.position = Position(pos.x, pos.y, pos.z) end
	creatures[c.cid] = c
	return c
end

local function newPlayer(vocationId, x, y)
	local p = newCreature("player", x or 100, y or 100)
	p.vocation, p.mana, p.maxMana, p.direction = vocationId, 1000, 1000, DIRECTION_EAST
	p.armour, p.armourPercent, p.cooldowns = 1000, 20, {}
	p.getVocation = function() return {getId = function() return p.vocation end} end
	p.getDirection = function() return p.direction end
	p.getMana = function() return p.mana end
	p.getMaxMana = function() return p.maxMana end
	p.addMana = function(_, v) p.mana = p.mana + v end
	p.addManaSpent = function() end
	p.getArmorValue = function() return p.armour, p.armourPercent end
	p.getAttackSpeedValue = function() return 2000 end
	p.getSlotItem = function(_, slot)
		if slot == CONST_SLOT_LEFT and p.shield then
			return {getType = function() return {getWeaponType = function() return WEAPON_SHIELD end} end}
		end
		return nil
	end
	local add = p.addCondition
	p.getOutfit = function() return {lookType = 128, lookRuneEffect = 14, lookAura = 0} end
	p.addCondition = function(self, cond)
		if cond.kind == CONDITION_SPELLCOOLDOWN then p.cooldowns[cond.params[CONDITION_PARAM_SUBID]] = cond return end
		add(self, cond)
	end
	return p
end

function Creature(id) return type(id) == "table" and id or creatures[id] end
function Player(id)
	local c = type(id) == "table" and id or creatures[id]
	return c and c.kind == "player" and c or nil
end

local function creaturesAt(position)
	local list = {}
	for _, c in pairs(creatures) do
		if not c.removed and c.position.x == position.x and c.position.y == position.y and c.position.z == position.z then
			list[#list + 1] = c
		end
	end
	return list
end

function Tile(position)
	return {
		getCreatures = function() return creaturesAt(position) end,
		hasProperty = function() return false end,
		hasFlag = function() return false end,
		getGround = function() return true end,
		queryAdd = function() return #creaturesAt(position) == 0 and RETURNVALUE_NOERROR or 2 end,
	}
end

Game = {
	getSpectators = function(center, _, _, rx, _, ry)
		local list = {}
		for _, c in pairs(creatures) do
			if not c.removed and c.position.z == center.z and math.abs(c.position.x - center.x) <= rx
					and math.abs(c.position.y - center.y) <= (ry or rx) then
				list[#list + 1] = c
			end
		end
		return list
	end,
	createMonster = function(name, position)
		local m = newCreature("monster", position.x, position.y)
		m.name = name
		return m
	end,
}

local events = {}
function addEvent(fn, delay, ...)
	events[#events + 1] = {fn = fn, at = clock + (delay or 0), args = {...}}
	return #events
end
local function runEvents(untilMs)
	local limit = clock + (untilMs or 0)
	for _ = 1, 500 do
		table.sort(events, function(a, b) return a.at < b.at end)
		local e = events[1]
		if not e or e.at > limit then break end
		table.remove(events, 1)
		clock = math.max(clock, e.at)
		e.fn(table.unpack(e.args))
	end
	clock = math.max(clock, limit)
end

-- Trafienia przechodza przez wspolny hak, jak w silniku (onHealthChange na ofierze).
local hits = {}
function doTargetCombat(cid, target, combatType, minimum, maximum, effect, origin)
	local attacker = Creature(cid)
	local value = math.floor(-(minimum + maximum) / 2)
	local p = PROFESSION_SPELLS.onHealthChange(target, attacker, value, combatType, 0, COMBAT_NONE, origin)
	hits[#hits + 1] = {attacker = cid, target = target, type = combatType, value = p, origin = origin,
		totem = TOTEMS.striking}
	target.health = target.health - p
	return true
end

-- Combat z callbackiem po nazwie (jak setCallback w silniku).
function Combat()
	local combat = {params = {}}
	function combat:setParameter(k, v) self.params[k] = v end
	function combat:setCallback(_, name) self.callback = _G[name] end
	function combat:execute(caster, variant)
		local target = Creature(variant:getNumber())
		if not target then return false end
		local minimum, maximum = self.callback(caster)
		doTargetCombat(caster:getId(), target, self.params[COMBAT_PARAM_TYPE], minimum, maximum, 0, ORIGIN_SPELL)
		return true
	end
	return combat
end

function Variant(value)
	return {
		getNumber = function() return type(value) == "number" and value or 0 end,
		getPosition = function() return type(value) == "table" and value or Position(0, 0, 0) end,
	}
end

CASTING = {casts = 0}
function CASTING.start(player, config, variant, fn)
	CASTING.casts = CASTING.casts + 1
	return fn(player, variant)
end

local aimAt
GROUND_FX = {}
function GROUND_FX.requestAim(player, key, size, callback)
	callback(player, aimAt or Position(player.position.x + 2, player.position.y, player.position.z))
end

function Spell(name)
	local id
	for treeId, spellName in pairs(MARAUDER.spells) do
		if spellName == name then id = treeId end
	end
	return id and {id = function() return 10000 + id end} or nil
end

local trees_points = {}
SPELL_TREE = {maxPoints = 10}
function SPELL_TREE.treesFor(player) return {player} end
function SPELL_TREE.findNode(trees, id) return {id = id} end
function SPELL_TREE.points(player, node) return trees_points[node.id] or 0 end

SPELL_DAMAGE = {values = function() return -100, -200 end}

-- Whirlwind zaklada efekt runiczny 62 na czas wirowania
RUNE_OVERRIDE = {calls = {}}
function RUNE_OVERRIDE.set(player, key, id) RUNE_OVERRIDE.calls[#RUNE_OVERRIDE.calls + 1] = {"set", key, id} end
function RUNE_OVERRIDE.clear(player, key) RUNE_OVERRIDE.calls[#RUNE_OVERRIDE.calls + 1] = {"clear", key} end

AURAS = {active = {}, defs = {}}
function AURAS.register(config) AURAS.defs[config.name] = config end
function AURAS.isActive(player, name) return AURAS.active[player:getId() .. name] == true end
function AURAS.toggle(player, name)
	local key = player:getId() .. name
	local def = AURAS.defs[name]
	if AURAS.active[key] then
		AURAS.active[key] = nil
		if def.onStop then def.onStop(player) end
	else
		AURAS.active[key] = true
		if def.onStart then def.onStart(player) end
	end
	return true
end
function AURAS.disable(player, name) AURAS.active[player:getId() .. name] = nil end

dofile("data/lib/core/profession_spells.lua")
dofile("data/lib/core/totems.lua")
dofile("data/lib/core/spells_marauder.lua")

-- ---------------------------------------------------------------- rejestracja
check(PROFESSION_SPELLS.modules.marauder ~= nil, "Marauder zarejestrowany we wspolnej bazie")
check(TOTEMS.kinds.searing and TOTEMS.kinds.warchief, "rodzaje totemow Chieftaina")

-- ---------------------------------------------------------------- kazdy skrypt na atrapie
local function reset()
	for id, c in pairs(creatures) do creatures[id] = nil end
	events, hits = {}, {}
	for k in pairs(trees_points) do trees_points[k] = nil end
	AURAS.active = {}
	for _, field in pairs(MARAUDER.state) do
		for k in pairs(field) do field[k] = nil end
	end
	TOTEMS.byOwner = {}
	PROFESSION_SPELLS.debuffs = {}
end

local scripts = {}
for id, name in pairs(MARAUDER.spells) do
	if not MARAUDER.passives[id] then
		scripts[#scripts + 1] = {id = id, name = name, file = "data/spells/scripts/marauder/" .. name:lower():gsub(" ", "_") .. ".lua"}
	end
end
table.sort(scripts, function(a, b) return a.id < b.id end)
check(#scripts == 26, "26 czarow aktywnych (jest " .. #scripts .. ")")

for _, s in ipairs(scripts) do
	reset()
	local player = newPlayer(1)
	local monster = newCreature("monster", 101, 100)
	local other = newCreature("monster", 102, 100)
	MARAUDER.setRage(player, 25)
	trees_points[s.id] = 5
	onCastSpell = nil
	local ok, err = pcall(dofile, s.file)
	check(ok, s.name .. ": skrypt sie wczytuje " .. tostring(err))
	if ok then
		local cast
		ok, cast = pcall(onCastSpell, player, Variant(monster:getId()))
		check(ok, s.name .. ": onCastSpell bez bledu " .. tostring(cast))
		if s.name == "Colossus" then
			local look = player.conditions[CONDITION_OUTFIT]
			check(look and look.outfit.lookType == MARAUDER.colossus.lookType and look.outfit.lookRuneEffect == 14
				and look.params[CONDITION_PARAM_SUBID] == MARAUDER.subIds.colossusLook and look.params[CONDITION_PARAM_TICKS] > 0,
				"Colossus: wyglad 1593 na czas czaru, efekt runiczny zostaje")
		end
		check(not ok or cast == true, s.name .. ": rzut sie udal")
		ok, err = pcall(runEvents, 25000)
		check(ok, s.name .. ": zdarzenia po rzucie bez bledu " .. tostring(err))
	end
end

-- ---------------------------------------------------------------- konkretne efekty
reset()
local jugg = newPlayer(10)
local mob = newCreature("monster", 101, 100)
dofile("data/spells/scripts/marauder/shield_bash.lua")
jugg.shield = true
onCastSpell(jugg, Variant(mob:getId()))
check(mob.conditions[CONDITION_PARALYZE] ~= nil, "Shield Bash: spowolnienie")
check(PROFESSION_SPELLS.debuffOf(mob, "weaken", "daze") ~= nil, "Shield Bash: ogluszony zadaje mniej")
check(MARAUDER.enduranceOf(jugg) == 1, "Shield Bash z tarcza: ladunek Endurance")
local p = PROFESSION_SPELLS.onHealthChange(jugg, mob, 100, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE)
check(p < 70, "ogluszony potwor bije o 30% slabiej (i ladunek) - jest " .. p)

reset()
jugg = newPlayer(10)
mob = newCreature("monster", 104, 100)
local behind = newCreature("monster", 105, 100)
dofile("data/spells/scripts/marauder/unstoppable_charge.lua")
MARAUDER.addEndurance(jugg, 3, true)
onCastSpell(jugg, Variant(mob:getId()))
check(jugg.position.x == 103 and jugg.position.y == 100, "Unstoppable Charge: doskok obok celu (jest " .. jugg.position.x .. ")")
check(MARAUDER.enduranceOf(jugg) == 1, "Unstoppable Charge: zuzywa ladunki i daje jeden")
local mobHit, sideHit = 0, 0
for _, h in ipairs(hits) do
	if h.target == mob then mobHit = h.value end
	if h.target == behind then sideHit = h.value end
end
check(mobHit > sideHit and sideHit > 0, "Unstoppable Charge: cel i wrog obok")

reset()
jugg = newPlayer(10)
trees_points[109], trees_points[111] = 10, 1
check(MARAUDER.maxEndurance(jugg) == 6, "Iron Will 10 pkt (+2) i Indomitable (+1): 6 ladunkow")
trees_points[109] = 5
check(MARAUDER.maxEndurance(jugg) == 5, "Iron Will 5 pkt: +1")
MARAUDER.addEndurance(jugg, 5, true)
jugg.health = 500
runEvents(1000)
check(jugg.health > 500, "Indomitable: ladunki lecza co sekunde")
trees_points[105] = 10
PROFESSION_SPELLS.refresh(jugg)
check(jugg.conditions[10105] and jugg.conditions[10105].params[CONDITION_PARAM_STAT_MAXHITPOINTSPERCENT] == 110, "Stone Hide: +10% zycia")
trees_points[105] = 0
PROFESSION_SPELLS.refresh(jugg)
check(jugg.conditions[10105] == nil, "Stone Hide bez punktow zdjety")
trees_points[108] = 10
local _, _, _, _ = nil
local big = MARAUDER.onTakeDamage(jugg, mob, 900, COMBAT_HOLYDAMAGE, 0, COMBAT_NONE, ORIGIN_SPELL)
check(big == 330, "Unbreakable 10 pkt: cios najwyzej 33% zycia (jest " .. big .. ")")

reset()
local chief = newPlayer(12)
mob = newCreature("monster", 103, 100)
aimAt = Position(102, 100, 7)
dofile("data/spells/scripts/marauder/searing_totem.lua")
onCastSpell(chief, Variant(0))
check(TOTEMS.count(chief, "chieftain") == 1, "Searing Totem postawiony")
check(chief.mana == 1000 - MARAUDER.aimed[204].mana, "mana zeszla po wskazaniu kratki")
check(chief.cooldowns[10204] ~= nil, "cooldown nalozony recznie")
hits = {}
runEvents(1000)
check(#hits >= 1 and hits[1].totem ~= nil and hits[1].type == COMBAT_FIREDAMAGE, "totem strzela ogniem w wroga")
aimAt = Position(102, 101, 7)
onCastSpell(chief, Variant(0))
check(TOTEMS.count(chief, "chieftain") == 1, "bez Ancestral Bond: nowy totem zastepuje stary")
trees_points[208] = 1
aimAt = Position(102, 102, 7)
chief.cooldowns = {}
onCastSpell(chief, Variant(0))
check(TOTEMS.count(chief, "chieftain") == 2, "Ancestral Bond: 2 totemy")
check(MARAUDER.outgoingFactor(chief, mob, COMBAT_PHYSICALDAMAGE, ORIGIN_MELEE) < 1, "Ancestral Bond: -10% przy 2 totemach")
dofile("data/spells/scripts/marauder/ancestral_ward.lua")
onCastSpell(chief, Variant(0))
local totemEntry = TOTEMS.list(chief, "chieftain")[1]
local totem = TOTEMS.creature(totemEntry)
local before = totem.health
local taken = MARAUDER.onTakeDamage(chief, mob, 100, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_SPELL)
check(taken == 78 and totem.health < before, "Ancestral Ward: 22% obrazen na totem (jest " .. taken .. ")")

reset()
chief = newPlayer(12)
mob = newCreature("monster", 101, 100)
dofile("data/spells/scripts/marauder/infernal_cry.lua")
onCastSpell(chief, Variant(0))
check(PROFESSION_SPELLS.debuffOf(mob, "expose", "ash") ~= nil, "Infernal Cry: popiol na wrogu")
check(MARAUDER.state.sureIgnite[chief:getId()] == true, "Infernal Cry: nastepny cios podpali")
local fireHit = PROFESSION_SPELLS.onHealthChange(mob, nil, 100, COMBAT_FIREDAMAGE, 0, COMBAT_NONE, ORIGIN_SPELL)
local iceHit = PROFESSION_SPELLS.onHealthChange(mob, nil, 100, COMBAT_ICEDAMAGE, 0, COMBAT_NONE, ORIGIN_SPELL)
check(fireHit == 111 and iceHit == 100, "popiol: +11% tylko od ognia, od kazdego (jest " .. fireHit .. ")")
dofile("data/spells/scripts/marauder/flame_strike.lua")
onCastSpell(chief, Variant(mob:getId()))
check(mob.conditions[CONDITION_FIRE] ~= nil, "Flame Strike po Infernal Cry podpala zawsze")

reset()
chief = newPlayer(12)
mob = newCreature("monster", 101, 100)
dofile("data/spells/scripts/marauder/living_volcano.lua")
onCastSpell(chief, Variant(0))
local _, convertedType = MARAUDER.onDealDamage(chief, mob, 100, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE, chief)
check(convertedType == COMBAT_FIREDAMAGE, "Living Volcano: fizyczne -> ogien")
hits = {}
runEvents(2100)
check(#hits >= 1, "Living Volcano: erupcje wokol postaci")
local burn = MARAUDER.onTakeDamage(chief, nil, 50, COMBAT_FIREDAMAGE, 0, COMBAT_NONE, ORIGIN_CONDITION)
check(burn == 0, "Living Volcano: nie da sie podpalic")

reset()
chief = newPlayer(12)
mob = newCreature("monster", 101, 100)
dofile("data/spells/scripts/marauder/blazing_fury.lua")
onCastSpell(chief, Variant(0))
for _ = 1, 5 do MARAUDER.onDealDamage(chief, mob, 10, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE, chief) end
hits = {}
runEvents(0)
check(#hits >= 1 and mob.conditions[CONDITION_FIRE] ~= nil, "Blazing Fury: 5 zarow wybucha i podpala")

reset()
chief = newPlayer(12)
chief.direction = DIRECTION_EAST
mob = newCreature("monster", 103, 100)
dofile("data/spells/scripts/marauder/volcanic_fissure.lua")
onCastSpell(chief, Variant(0))
check(MARAUDER.state.fissures[chief:getId()] and #MARAUDER.state.fissures[chief:getId()].tiles == 6, "Volcanic Fissure: 6 kratek")
hits = {}
MARAUDER.onDealDamage(chief, mob, 10, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE, chief)
runEvents(0)
check(#hits >= 1, "Volcanic Fissure: trafienie wroga na szczelinie = erupcja")
hits = {}
runEvents(1000)
check(#hits >= 1, "Volcanic Fissure: ziemia plonie")

reset()
local bers = newPlayer(11)
mob = newCreature("monster", 101, 100)
trees_points[301] = 1
MARAUDER.onDealDamage(bers, mob, 10, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE, bers)
check(MARAUDER.rageOf(bers) == 1, "Berserker: +1 Rage za trafienie wrecz")
trees_points[311] = 10
bers.health = 500
local f = MARAUDER.outgoingFactor(bers, mob, COMBAT_PHYSICALDAMAGE, ORIGIN_SPELL)
check(math.abs(f - 1.25) < 1e-9, "Red Mist 10 pkt: +25% przy 50% zycia (jest " .. f .. ")")
bers.health = 1000
trees_points[306] = 10
mob.conditions[CONDITION_BLEEDING] = newCondition(CONDITION_BLEEDING)
f = MARAUDER.outgoingFactor(bers, mob, COMBAT_PHYSICALDAMAGE, ORIGIN_SPELL)
check(math.abs(f - 1.3) < 1e-9, "Bloodlust 10 pkt: +30% na krwawiacych (jest " .. f .. ")")
trees_points[308] = 10
check(MARAUDER.maxRage(bers) == 50, "Unbound Fury 10 pkt: +20 Rage")

dofile("data/spells/scripts/marauder/rampage.lua")
onCastSpell(bers, Variant(0))
MARAUDER.onKill(bers, mob)
MARAUDER.onKill(bers, mob)
check(MARAUDER.buff(bers, "rampage").stacks == 2, "Rampage: stos za zabicie")
MARAUDER.setRage(bers, 10)
clock = clock + 10000
check(MARAUDER.rageOf(bers) == 10, "Rampage: Rage nie zanika")

reset()
bers = newPlayer(11)
dofile("data/spells/scripts/marauder/berserk.lua")
MARAUDER.setRage(bers, 10)
check(onCastSpell(bers, Variant(0)) == false, "Berserk wymaga 20 Rage")
MARAUDER.setRage(bers, 20)
check(onCastSpell(bers, Variant(0)) == true, "Berserk z 20 Rage")
local reduced = MARAUDER.onTakeDamage(bers, nil, 100, COMBAT_FIREDAMAGE, 0, COMBAT_NONE, ORIGIN_SPELL)
check(reduced == 89, "Berserk 1 pkt: -11% obrazen (jest " .. reduced .. ")")
runEvents(10000)
check(MARAUDER.buff(bers, "berserk") == nil and MARAUDER.rageOf(bers) == 0, "Berserk wypala Rage i sie konczy")

reset()
bers = newPlayer(11)
dofile("data/spells/scripts/marauder/blood_frenzy.lua")
MARAUDER.setRage(bers, 25)
bers.health = 100
check(onCastSpell(bers, Variant(0)) == true, "Blood Frenzy")
check(bers.health == 100 + 2 * 25 and MARAUDER.rageOf(bers) == 0, "Blood Frenzy: 2x10 Rage = 2x2.5% zycia (jest " .. bers.health .. ")")
check(bers.conditions[10309] ~= nil, "Blood Frenzy: szybkosc ataku")

reset()
bers = newPlayer(11)
mob = newCreature("monster", 101, 100)
dofile("data/spells/scripts/marauder/frenzy.lua")
for _ = 1, 5 do onCastSpell(bers, Variant(mob:getId())) end
check(MARAUDER.state.frenzy[bers:getId()].stacks == 3, "Frenzy: najwyzej 3 stosy przy 1 pkt")
trees_points[303] = 10
onCastSpell(bers, Variant(mob:getId()))
onCastSpell(bers, Variant(mob:getId()))
check(MARAUDER.state.frenzy[bers:getId()].stacks == 5, "Frenzy 10 pkt: 5 stosow")

reset()
bers = newPlayer(11)
local m1, m2 = newCreature("monster", 101, 100), newCreature("monster", 100, 101)
dofile("data/spells/scripts/marauder/battle_cry.lua")
onCastSpell(bers, Variant(0))
check(MARAUDER.rageOf(bers) == 8, "Battle Cry: 4 Rage za wroga")
check(PROFESSION_SPELLS.debuffOf(m1, "expose", "intimidate") ~= nil, "Battle Cry: zastraszenie")

print(string.format("marauder_scripts: %d sprawdzen, %d bledow", checks, failures))
os.exit(failures == 0 and 0 or 1)
