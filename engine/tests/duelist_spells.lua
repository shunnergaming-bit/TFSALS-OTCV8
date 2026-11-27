-- Test lib/core/spells_duelist.lua (notes/28-czary-duelist.md) na atrapie silnika: liczby z rozpiski,
-- Slayer (dobicie, overkill, leech, trofea, Massacre, Bloodbound, Death Dealer), Gladiator (blok z czarow,
-- Crowd's Favor, kontry, Riposte, Sand Toss, Dragnet, Shield Toss, Blade Wall, Colosseum, Undefeated),
-- Champion (prowokacja, Valour, Fortitude, Impale, Goading Presence, Heroic Leap, Crowning Blow,
-- Living Legend, Unyielding, Conqueror, Renown), aury z rezerwacja, skrypty czarow i blok spells.xml.
-- Laduje prawdziwe spelltree.lua, profession_spells.lua i auras.lua.
--   cd ~/tfs1098/server && lua5.4 tests/duelist_spells.lua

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

-- ---------------------------------------------------------------- zegar, zdarzenia, losowanie
local clock = 1000000
os.mtime = function() return clock end

local queue, lastEventId = {}, 0
function addEvent(fn, delay, ...)
	lastEventId = lastEventId + 1
	queue[#queue + 1] = {id = lastEventId, at = clock + (delay or 0), fn = fn, args = {...}, n = select("#", ...)}
	return lastEventId
end
function stopEvent(id)
	for i, e in ipairs(queue) do
		if e.id == id then
			table.remove(queue, i)
			return true
		end
	end
	return false
end
local function advance(ms)
	local target = clock + ms
	while true do
		local best
		for i, e in ipairs(queue) do
			if e.at <= target and (not best or e.at < queue[best].at) then
				best = i
			end
		end
		if not best then
			break
		end
		local e = table.remove(queue, best)
		clock = math.max(clock, e.at)
		e.fn(table.unpack(e.args, 1, e.n))
	end
	clock = target
end

local realRandom = math.random
local forced
math.random = function(a, b)
	if forced then
		return forced(a, b)
	end
	if a == nil then
		return realRandom()
	elseif b == nil then
		return realRandom(a)
	end
	return realRandom(a, b)
end
local function always() return 1 end
local function never(a, b) return b or a end

-- ---------------------------------------------------------------- stale silnika
COMBAT_NONE, COMBAT_HEALING, COMBAT_PHYSICALDAMAGE, COMBAT_FIREDAMAGE = 0, 1, 2, 3
ORIGIN_NONE, ORIGIN_CONDITION, ORIGIN_SPELL, ORIGIN_MELEE, ORIGIN_RANGED = 0, 1, 2, 3, 4
CONDITION_ATTRIBUTES, CONDITION_PARALYZE, CONDITION_SPELLCOOLDOWN = 10, 11, 12
CONDITIONID_DEFAULT, CONDITIONID_COMBAT = 0, 1
CONDITION_PARAM_SUBID, CONDITION_PARAM_TICKS, CONDITION_PARAM_STAT_MAXMANAPOINTSPERCENT = 1, 2, 3
MESSAGE_STATUS_SMALL = 1
DIRECTION_NORTH, DIRECTION_EAST, DIRECTION_SOUTH, DIRECTION_WEST = 0, 1, 2, 3
DIRECTION_SOUTHWEST, DIRECTION_SOUTHEAST, DIRECTION_NORTHWEST, DIRECTION_NORTHEAST = 4, 5, 6, 7
TILESTATE_PROTECTIONZONE, TILESTATE_FLOORCHANGE, TILESTATE_TELEPORT = 1, 2, 4
TILESTATE_DEPOT, TILESTATE_MAILBOX, TILESTATE_BED = 8, 16, 32
CONST_PROP_BLOCKSOLID, CONST_PROP_BLOCKPROJECTILE = 1, 2
for i, name in ipairs({"CONST_ME_NONE", "CONST_ME_POFF", "CONST_ME_HITAREA", "CONST_ME_DRAWBLOOD",
		"CONST_ME_EXPLOSIONHIT", "CONST_ME_MORTAREA", "CONST_ME_MAGIC_RED", "CONST_ME_MAGIC_GREEN",
		"CONST_ME_BLOCKHIT", "CONST_ME_YELLOWSMOKE", "CONST_ME_SMALLCLOUDS", "CONST_ME_STUN",
		"CONST_ME_STONES", "CONST_ME_HOLYAREA", "CONST_ME_SOUND_RED", "CONST_ME_GROUNDSHAKER",
		"CONST_ME_HOLYDAMAGE", "CONST_ME_FIREWORK_YELLOW", "CONST_ANI_WHIRLWINDSWORD", "CONST_ANI_REDSTAR",
		"CONST_ANI_SMALLSTONE", "CONST_ANI_SPEAR"}) do
	_G[name] = i - 1
end
TEXT_EFFECTS = {block = 3133, parry = 3143, riposte = 3168, overkill = 3170, dazzled = 3129}

function Condition(kind, id)
	return {kind = kind, id = id or CONDITIONID_COMBAT, params = {},
		setParameter = function(self, k, v) self.params[k] = v end,
		setFormula = function(self, a, b, c, d) self.formula = {a, b, c, d} end}
end

-- ---------------------------------------------------------------- swiat: kratki, pozycje, stwory
local world
local function resetWorld()
	world = {creatures = {}, items = {}, solid = {}, projectile = {}, pz = {}, blind = {}, noTile = {}}
end
resetWorld()
local effects, distances = {}, {}

local function tkey(x, y, z)
	return x .. ":" .. y .. ":" .. (z or 7)
end

local PositionMT = {}
PositionMT.__index = {
	sendMagicEffect = function(self, e) effects[#effects + 1] = {key = tkey(self.x, self.y, self.z), effect = e} end,
	sendDistanceEffect = function(self, to, e) distances[#distances + 1] = e end,
	isSightClear = function(self, to) return not world.blind[tkey(to.x, to.y, to.z)] end,
}
function Position(x, y, z)
	if type(x) == "table" then
		x, y, z = x.x, x.y, x.z
	end
	return setmetatable({x = x, y = y, z = z or 7}, PositionMT)
end

local function creaturesAt(key)
	local count = 0
	for _, c in pairs(world.creatures) do
		if tkey(c.pos.x, c.pos.y, c.pos.z) == key then
			count = count + 1
		end
	end
	return count
end

function Tile(p)
	local key = tkey(p.x, p.y, p.z)
	if world.noTile[key] then
		return nil
	end
	return {
		getGround = function() return true end,
		hasProperty = function(_, prop)
			if prop == CONST_PROP_BLOCKSOLID then
				return world.solid[key] == true or (world.items[key] ~= nil and next(world.items[key]) ~= nil)
			end
			if prop == CONST_PROP_BLOCKPROJECTILE then
				return world.projectile[key] == true
			end
			return false
		end,
		hasFlag = function(_, flag) return flag == TILESTATE_PROTECTIONZONE and world.pz[key] == true end,
		getHouse = function() return nil end,
		getCreatureCount = function() return creaturesAt(key) end,
		getItemById = function(_, id) return world.items[key] and world.items[key][id] end,
	}
end

Game = {}
function Game.createItem(id, count, p)
	local key = tkey(p.x, p.y, p.z)
	world.items[key] = world.items[key] or {}
	local item = {id = id}
	item.remove = function() world.items[key][id] = nil end
	world.items[key][id] = item
	return item
end
function Game.getSpectators(p, multifloor, onlyPlayers, minX, maxX, minY, maxY)
	local result = {}
	for _, c in pairs(world.creatures) do
		if c.pos.z == p.z and math.abs(c.pos.x - p.x) <= (maxX or minX) and math.abs(c.pos.y - p.y) <= (maxY or minY)
				and (not onlyPlayers or c.kind == "player") then
			result[#result + 1] = c
		end
	end
	table.sort(result, function(a, b) return a.cid < b.cid end)
	return result
end

local nextId = 0x40000000
local function baseCreature(kind, x, y, hp)
	nextId = nextId + 1
	local c = {cid = nextId, kind = kind, pos = Position(x, y, 7), health = hp, maxHealth = hp, conditions = {}}
	c.getId = function() return c.cid end
	c.getPosition = function() return Position(c.pos.x, c.pos.y, c.pos.z) end
	c.getHealth = function() return c.health end
	c.getMaxHealth = function() return c.maxHealth end
	c.isPlayer = function() return kind == "player" end
	c.isMonster = function() return kind == "monster" end
	c.getPlayer = function() return kind == "player" and c or nil end
	c.getMaster = function() return c.master end
	c.isRemoved = function() return c.removed == true end
	c.addHealth = function(_, v) c.health = math.max(0, math.min(c.maxHealth, c.health + v)) end
	c.addCondition = function(_, cond) c.conditions[#c.conditions + 1] = cond end
	world.creatures[c.cid] = c
	return c
end

local function newMonster(x, y, hp, opts)
	local m = baseCreature("monster", x, y, hp or 5000)
	opts = opts or {}
	m.getType = function()
		return {isBoss = function() return opts.boss == true end,
			isChallengeable = function() return opts.unchallengeable ~= true end}
	end
	return m
end

local function vocationObject(id)
	return {getId = function() return id end,
		getDemotion = function() return id >= 16 and id <= 18 and vocationObject(3) or nil end}
end

local function newPlayer(vocationId, x, y)
	local p = baseCreature("player", x or 100, y or 100, 1000)
	p.mana, p.maxMana, p.storage, p.messages, p.cancels = 500, 500, {}, {}, {}
	p.direction, p.blockChance, p.baseSpeed, p.speed, p.spent = DIRECTION_EAST, 0, 200, 200, 0
	p.cond = {}
	p.getVocation = function() return vocationObject(vocationId) end
	p.getStorageValue = function(_, key) return p.storage[key] or -1 end
	p.setStorageValue = function(_, key, v) p.storage[key] = v end
	p.getMana = function() return p.mana end
	p.getMaxMana = function() return p.maxMana end
	p.addMana = function(_, v) p.mana = math.max(0, math.min(p.maxMana, p.mana + v)) end
	p.addManaSpent = function(_, v) p.spent = p.spent + v end
	p.sendTextMessage = function(_, _, text) p.messages[#p.messages + 1] = text end
	p.sendCancelMessage = function(_, text) p.cancels[#p.cancels + 1] = text end
	p.getTarget = function() return p.target end
	p.getDirection = function() return p.direction end
	p.getTile = function() return Tile(p.pos) end
	p.getBlockChance = function() return p.blockChance end
	p.getBaseSpeed = function() return p.baseSpeed end
	p.changeSpeed = function(_, delta) p.speed = p.speed + delta end
	p.teleportTo = function(_, to)
		if p.teleportFails then
			return false
		end
		p.pos = Position(to.x, to.y, to.z)
		return true
	end
	p.getGroup = function() return {getAccess = function() return false end} end
	p.addCondition = function(_, cond)
		p.cond[tostring(cond.kind) .. ":" .. tostring(cond.params[CONDITION_PARAM_SUBID] or 0)] = cond
	end
	p.removeCondition = function(_, kind, id, subId)
		p.cond[tostring(kind) .. ":" .. tostring(subId or 0)] = nil
	end
	p.hasCondition = function(_, kind, subId) return p.cond[tostring(kind) .. ":" .. tostring(subId or 0)] ~= nil end
	return p
end

function Creature(id) return world.creatures[id] end
function Player(id) local c = world.creatures[id]; return c and c.kind == "player" and c or nil end

-- doTargetCombat: srednia z przedzialu, wspolny hak obrazen, smierc = onKill i zdjecie z mapy.
local hits = {}
function doTargetCombat(cid, target, combatType, minimum, maximum, effect, origin, blockArmor)
	local attacker = type(cid) == "number" and world.creatures[cid] or cid
	local value = math.floor((math.abs(minimum) + math.abs(maximum)) / 2)
	local primary = PROFESSION_SPELLS.onHealthChange(target, attacker, value, combatType, 0, COMBAT_NONE, origin)
	primary = math.min(primary, target.health)
	target.health = target.health - primary
	hits[#hits + 1] = {target = target, value = value, dealt = primary, origin = origin}
	if target.health <= 0 then
		PROFESSION_SPELLS.onKill(attacker, target)
		target.removed = true
		world.creatures[target.cid] = nil
	end
	return true
end

-- uderzenie potwora w gracza (melee/dystans/czar) przez wspolny hak
local function attack(monster, player, value, origin)
	local p = PROFESSION_SPELLS.onHealthChange(player, monster, value, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, origin or ORIGIN_MELEE)
	player.health = math.max(0, player.health - p)
	return p
end

local challenged = {}
function doChallengeCreature(challenger, target)
	challenged[target:getId()] = challenger:getId()
	return true
end

-- Obrazenia broni: przedzial 1000-1000 -> X% = 10*X obrazen.
SPELL_DAMAGE = {range = function() return 1000, 1000 end}

local castLog = {}
CASTING = {start = function(player, config, variant, cast)
	castLog[#castLog + 1] = config
	return cast(player, variant)
end}

local aim
GROUND_FX = {requestAim = function(player, key, size, callback)
	aim = {player = player, key = key, size = size, callback = callback}
end}

-- ---------------------------------------------------------------- prawdziwe moduly
dofile("data/lib/core/spelltree.lua")
dofile("data/lib/core/profession_spells.lua")
dofile("data/lib/core/auras.lua")
dofile("data/lib/core/spells_duelist.lua")

-- skrypty czarow: kazdy rejestruje aure (jesli ma) i woła DUELIST.cast ze swoim id
local scriptEnv = {}
local scriptFiles = {}
for id, name in pairs(DUELIST.spells) do
	local file = "data/spells/scripts/duelist/" .. name:lower():gsub(" ", "_") .. ".lua"
	scriptFiles[id] = file
	local env = setmetatable({}, {__index = _G})
	local chunk, err = loadfile(file, "t", env)
	check(chunk ~= nil, name .. ": skrypt sie wczytuje (" .. tostring(err) .. ")")
	if chunk then
		chunk()
		check(type(env.onCastSpell) == "function", name .. ": onCastSpell")
		scriptEnv[id] = env
	end
end
for _, name in ipairs({"Blood Leech", "Arena Stance", "Goading Presence"}) do
	check(AURAS.definitions[name] ~= nil, name .. ": aura zarejestrowana w AURAS")
end
do
	local real = DUELIST.cast
	local seen
	DUELIST.cast = function(player, id) seen = id; return true end
	local dummy = {getPlayer = function(self) return self end}
	for id, env in pairs(scriptEnv) do
		seen = nil
		env.onCastSpell(dummy, nil)
		eq(seen, id, DUELIST.spells[id] .. ": skrypt rzuca swoje id")
	end
	DUELIST.cast = real
end

local function setPoints(player, id, points)
	player.storage[SPELL_TREE.storageNodeBase + id] = points
end
local function variantOf(creature)
	return {getNumber = function() return creature and creature:getId() or 0 end}
end
local function fresh()
	resetWorld()
	-- jak /reload: modul wczytany od nowa, bez stanu z poprzedniej proby
	DUELIST.state = nil
	dofile("data/lib/core/spells_duelist.lua")
	queue = {}
	hits, effects, distances, castLog, challenged = {}, {}, {}, {}, {}
	AURAS.active = {}
	forced = nil
	aim = nil
end

-- ---------------------------------------------------------------- rejestracja i liczby z rozpiski
local module = PROFESSION_SPELLS.modules.duelist
check(module ~= nil, "modul zarejestrowany w PROFESSION_SPELLS")
for _, voc in ipairs({3, 16, 17, 18}) do
	check(PROFESSION_SPELLS.byVocation[voc] == module, "wokacja " .. voc .. " -> modul duelist")
end

-- {id, pole, przy 1 pkt, przy 10 pkt} - tabele "1 -> 10" w notes/28-czary-duelist.md
local expected = {
	{701, "damage", 105, 150}, {701, "missing", 2.2, 4}, {702, "leech", 1.2, 3}, {703, "damage", 84, 120},
	{703, "cull", 8.5, 13}, {704, "damage", 115, 160}, {704, "cleave", 55, 100}, {705, "damage", 63, 90},
	{705, "heal", 33, 60}, {706, "wounded", 41.5, 55}, {706, "slow", 13, 40}, {707, "carry", 28, 55},
	{708, "life", 1.2, 3}, {708, "mana", 0.6, 1.5}, {709, "cull", 0.65, 2}, {709, "leech", 0.3, 1.2},
	{710, "damage", 150, 240}, {711, "regain", 2.5, 25}, {712, "duration", 8.5, 13}, {712, "leech", 5.5, 10},
	{801, "damage", 105, 150}, {801, "afterBlock", 33, 60}, {802, "block", 22, 40}, {803, "damage", 42, 60},
	{803, "blind", 2.2, 4}, {804, "damage", 84, 120}, {804, "net", 2.2, 4}, {805, "block", 3, 12},
	{806, "damage", 55, 100}, {807, "damage", 63, 90}, {808, "duration", 2.2, 4}, {809, "damage", 33, 60},
	{810, "duration", 6.5, 11}, {810, "bonus", 11, 20}, {811, "cap", 1, 10}, {811, "heal", 0.15, 0.6},
	{812, "duration", 4.5, 9}, {812, "damage", 55, 100}, {901, "damage", 110, 155}, {901, "taunt", 3.3, 6},
	{902, "heal", 5.5, 10}, {902, "perTaunted", 1.1, 2}, {903, "taunt", 3.3, 6}, {904, "damage", 115, 160},
	{905, "reserve", 25, 16}, {906, "chance", 10, 100}, {907, "damage", 105, 150}, {907, "taunt", 2.2, 4},
	{909, "taunt", 2.2, 4}, {910, "damage", 130, 175}, {910, "perValour", 1.1, 2}, {911, "maxValour", 1, 10},
	{911, "taunt", 5, 50}, {912, "duration", 11, 20},
}
local probe = newPlayer(3)
for _, row in ipairs(expected) do
	near(DUELIST.value(probe, row[1], row[2], 1), row[3], row[1] .. " " .. row[2] .. " przy 1 pkt")
	near(DUELIST.value(probe, row[1], row[2], 10), row[4], row[1] .. " " .. row[2] .. " przy 10 pkt")
end
near(DUELIST.value(probe, 701, "damage"), 105, "czar aktywny bez punktow liczy sie jak z 1")

-- kazdy czar drzewek Duelista jest aktywny, pasywny albo jest sztandarem 908
for _, tree in ipairs(SPELL_TREE.trees[3]) do
	for _, node in ipairs(tree.nodes) do
		local name = DUELIST.spells[node.id] or DUELIST.passives[node.id]
		if node.id == 908 then
			check(name == nil, "908 Banner of Valor zostaje sztandarem (poza modulem)")
		else
			eq(name, node.name, "nazwa " .. node.id .. " zgodna z SPELL_TREE.trees")
		end
	end
end

-- ---------------------------------------------------------------- Slayer
fresh()
local slayer = newPlayer(16)
local m1 = newMonster(101, 100, 5000)
slayer.target = m1
m1.health = 2500 -- brakuje 50% -> 5 krokow po 2.2
check(DUELIST.cast(slayer, 701, variantOf(m1)), "Slash rzucony")
eq(hits[#hits].value, 1160, "Slash: 105% + 5 x 2.2% = 116% z 1000")

-- Culling Strike: zostaloby 11.6% -> bez dobicia; 6.6% -> dobicie, zwrot many i cooldownu
fresh()
slayer = newPlayer(16)
local m2 = newMonster(101, 100, 10000)
m2.health = 2000
DUELIST.cast(slayer, 703, variantOf(m2))
eq(m2.health, 1160, "Culling Strike 84% (840) bez dobicia przy 11.6% reszty")
m2.health = 1500
slayer.mana = 100
slayer.cond[CONDITION_SPELLCOOLDOWN .. ":10703"] = {}
DUELIST.cast(slayer, 703, variantOf(m2))
check(m2.removed, "reszta 6.6% <= 8.5% -> dobity")
advance(0)
eq(slayer.mana, 112, "dobicie oddaje 12 many")
check(slayer.cond[CONDITION_SPELLCOOLDOWN .. ":10703"] == nil, "dobicie zdejmuje cooldown Culling Strike")
local boss = newMonster(101, 100, 10000, {boss = true})
boss.health = 1500
DUELIST.cast(slayer, 703, variantOf(boss))
eq(boss.health, 660, "boss: polowa progu (4.25%) - 6.6% zostaje")
setPoints(slayer, 703, 10)
near(DUELIST.cullThreshold(slayer, m1), 13, "prog dobicia 13% przy 10 pkt")

-- Overkill: nadwyzka 28% na najblizszego wroga w 2 kratkach, potem jeszcze raz, nie trzeci
fresh()
slayer = newPlayer(16)
setPoints(slayer, 707, 1)
local a = newMonster(101, 100, 50)
local b = newMonster(102, 100, 100)
local c = newMonster(103, 100, 5000)
local far = newMonster(110, 100, 5000)
DUELIST.cast(slayer, 701, variantOf(a))
check(a.removed, "Slash zabija cel z 50 zycia")
advance(200)
-- overkill 1050 - 50 = 1000 -> 28% = 280 -> b (100 zycia) ginie z nadwyzka 180 -> 28% = 50 -> c
eq(b.health, 0, "pierwsze przeniesienie zabija drugi cel")
advance(200)
eq(c.health, 4950, "drugie przeniesienie: 28% z 180 = 50")
advance(500)
eq(far.health, 5000, "dalej niz 2 kratki - nic")
fresh()
slayer = newPlayer(16)
a = newMonster(101, 100, 50)
b = newMonster(102, 100, 5000)
DUELIST.cast(slayer, 701, variantOf(a))
advance(500)
eq(b.health, 5000, "bez punktow w Overkill nadwyzka przepada")

-- Blood Leech: aura z rezerwacja 20%, leech z obrazen fizycznych
fresh()
slayer = newPlayer(16)
RUNE_EFFECTS = {storageCurrent = 71000, has = function() return true end}
dofile("data/lib/core/rune_override.lua")
slayer.runeOutfit = {lookRuneEffect = 0}
slayer.getOutfit = function() return {lookRuneEffect = slayer.runeOutfit.lookRuneEffect} end
slayer.setOutfit = function(_, o) slayer.runeOutfit = o end
check(DUELIST.cast(slayer, 702), "Blood Leech wlaczona")
eq(slayer.runeOutfit.lookRuneEffect, 20, "Blood Leech zaklada efekt runiczny 20")
check(AURAS.isActive(slayer, "Blood Leech"), "aura aktywna")
local reserve = slayer.cond[CONDITION_ATTRIBUTES .. ":40702"]
check(reserve and reserve.params[CONDITION_PARAM_STAT_MAXMANAPOINTSPERCENT] == 80, "rezerwacja 20% many (subId 40702)")
slayer.health = 500
local m3 = newMonster(101, 100, 50000)
DUELIST.cast(slayer, 701, variantOf(m3))
eq(slayer.health, 512, "leech 1.2% z 1050 = 12 zycia")
check(DUELIST.state.lastLeech[slayer:getId()] == clock, "znacznik czasu leechu (Bloodbound)")
DUELIST.cast(slayer, 702)
check(not AURAS.isActive(slayer, "Blood Leech"), "drugie rzucenie gasi aure")
eq(slayer.runeOutfit.lookRuneEffect, 0, "zgaszona Blood Leech zdejmuje efekt runiczny")
RUNE_OVERRIDE = nil
check(slayer.cond[CONDITION_ATTRIBUTES .. ":40702"] == nil, "zgaszenie zwalnia rezerwacje")
slayer.health = 500
DUELIST.cast(slayer, 701, variantOf(m3))
eq(slayer.health, 500, "bez aury bez leechu")

-- Endless Hunger i Headhunt przy zabiciu
fresh()
slayer = newPlayer(16)
setPoints(slayer, 708, 1)
setPoints(slayer, 709, 1)
slayer.health, slayer.mana = 100, 100
local small = newMonster(101, 100, 500)
DUELIST.cast(slayer, 701, variantOf(small))
eq(slayer.health, 112, "Endless Hunger: +1.2% maks. zycia")
eq(slayer.mana, 103, "Endless Hunger: +0.6% maks. many")
eq(DUELIST.trophiesOf(slayer), 0, "potwor slabszy od gracza - bez trofeum")
local big = newMonster(101, 100, 2000)
big.health = 1000
DUELIST.cast(slayer, 703, variantOf(big))
check(big.removed, "Culling Strike dobija duzego potwora (reszta 8%)")
eq(slayer.health, 112 + 36, "dobity: Endless Hunger razy 3")
eq(DUELIST.trophiesOf(slayer), 1, "potwor z wiekszym maks. zyciem - trofeum")
near(DUELIST.cullThreshold(slayer, m1), 8.5 + 0.65, "trofeum podnosi prog dobicia")
local physical, all = DUELIST.leechPercents(slayer)
near(all, 0.3, "trofeum daje leech 0.3%")
for _ = 1, 4 do
	DUELIST.addTrophy(slayer)
end
eq(DUELIST.trophiesOf(slayer), 3, "najwyzej 3 trofea")
advance(60001)
eq(DUELIST.trophiesOf(slayer), 0, "trofea znikaja po 60 s")

-- Merciless i Sever
fresh()
slayer = newPlayer(16)
setPoints(slayer, 706, 1)
near(DUELIST.woundedBelow(slayer), 41.5, "Merciless: ranny ponizej 41.5%")
local w = newMonster(101, 100, 5000)
w.health = 3000
DUELIST.cast(slayer, 701, variantOf(w)) -- 3000 - 1130 = 1870 = 37.4% -> ranny
local slow = w.conditions[#w.conditions]
check(slow and slow.kind == CONDITION_PARALYZE and slow.params[CONDITION_PARAM_SUBID] == 20706, "ranny dostaje spowolnienie Merciless")
near(slow and slow.formula[1] or 0, -0.13, "spowolnienie 13%")
local n1 = newMonster(102, 100, 5000)
local n2 = newMonster(102, 101, 5000)
local n3 = newMonster(104, 100, 5000)
DUELIST.cast(slayer, 704, variantOf(w))
eq(n1.health, 5000 - 550, "Sever: sasiad rannego dostaje 55%")
eq(n2.health, 5000 - 550, "Sever: drugi sasiad tez")
eq(n3.health, 5000, "Sever: dalej niz kratka od celu - nic")
local healthy = newMonster(101, 99, 5000)
local n4 = newMonster(102, 98, 5000)
DUELIST.cast(slayer, 704, variantOf(healthy))
eq(n4.health, 5000, "Sever: zdrowy cel - bez przebicia")

-- Vital Drain: 3x3, leczy 33% zadanych, najwyzej 15% maks. zycia
fresh()
slayer = newPlayer(16)
slayer.health = 100
local v1 = newMonster(101, 100, 5000)
local v2 = newMonster(99, 99, 5000)
local v3 = newMonster(102, 100, 5000)
DUELIST.cast(slayer, 705)
eq(castLog[#castLog].time, 400, "Vital Drain ma cast 0.4 s")
eq(v1.health, 5000 - 630, "Vital Drain 63%")
eq(v2.health, 5000 - 630, "Vital Drain na skosie tez")
eq(v3.health, 5000, "Vital Drain tylko 3x3")
eq(slayer.health, 100 + 150, "leczenie 33% z 1260 = 415, ale najwyzej 15% (150)")

-- Massacre: lancuch zabojstw
fresh()
slayer = newPlayer(16)
local c1 = newMonster(101, 100, 100)
local c2 = newMonster(103, 100, 200)
local c3 = newMonster(105, 100, 300)
local c4 = newMonster(107, 100, 400)
local c5 = newMonster(109, 100, 500)
local c6 = newMonster(111, 100, 50000)
DUELIST.cast(slayer, 710, variantOf(c1))
eq(castLog[#castLog].time, 500, "Massacre ma cast 0.5 s")
check(c1.removed, "Massacre zabija pierwszy cel")
advance(260)
check(c2.removed, "skok 1 na najblizszego w 3 kratkach")
advance(260)
check(c3.removed, "skok 2")
advance(260)
check(c4.removed, "skok 3")
advance(1000)
check(not c5.removed and c5.health == 500, "przy 1 pkt tylko 3 skoki")
eq(DUELIST.massacreJumps(slayer), 3, "3 skoki przy 1 pkt")
setPoints(slayer, 710, 5)
eq(DUELIST.massacreJumps(slayer), 4, "+1 skok przy 5 pkt")
setPoints(slayer, 710, 10)
eq(DUELIST.massacreJumps(slayer), 5, "+1 skok przy 10 pkt")
fresh()
slayer = newPlayer(16)
c1 = newMonster(101, 100, 100)
c2 = newMonster(103, 100, 50000)
DUELIST.cast(slayer, 710, variantOf(c1))
advance(300)
eq(c2.health, 50000 - 1500 - 1400, "skok: te same obrazenia (1500) plus caly overkill (1400)")

-- Bloodbound: po leechu otrzymane obrazenia wracaja w 4 ratach
fresh()
slayer = newPlayer(16)
setPoints(slayer, 711, 4) -- 10%
local hitter = newMonster(101, 100, 5000)
attack(hitter, slayer, 100)
eq(slayer.health, 900, "bez leechu w ostatnich 2 s - nic nie wraca")
advance(5000)
eq(slayer.health, 900, "nadal nic")
DUELIST.state.lastLeech[slayer:getId()] = clock
attack(hitter, slayer, 200)
eq(slayer.health, 700, "cios przechodzi w calosci")
advance(1000)
eq(slayer.health, 705, "rata 1: 10% z 200 / 4 = 5")
advance(3000)
eq(slayer.health, 720, "po 4 s wrocilo 20")
advance(2000)
eq(slayer.health, 720, "potem juz nic")

-- Death Dealer: kazde trafienie (tez wrecz) dobija przy podwojnym progu, leech +5.5%
fresh()
slayer = newPlayer(16)
DUELIST.cast(slayer, 712)
check(DUELIST.buffActive(slayer, "deathDealer"), "Death Dealer aktywny")
near(DUELIST.cullThreshold(slayer, m1), 17, "prog x2 = 17%")
local d1 = newMonster(101, 100, 1000)
d1.health = 260
slayer.health = 500
local dealt = PROFESSION_SPELLS.onHealthChange(d1, slayer, 100, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE)
eq(dealt, 260, "cios wrecz zostawilby 16% -> dobicie")
eq(slayer.health, 514, "leech 5.5% z 260 = 14")
advance(8501)
check(not DUELIST.buffActive(slayer, "deathDealer"), "po 8.5 s koniec")

-- ---------------------------------------------------------------- Gladiator: blok
fresh()
local glad = newPlayer(17)
local foe = newMonster(101, 100, 5000)
eq(DUELIST.blockChance(glad, foe, ORIGIN_MELEE), 0, "bez czarow brak dodatkowego bloku")
glad.blockChance = 40
DUELIST.cast(glad, 802)
check(DUELIST.buffActive(glad, "parry"), "Parry aktywne")
near(DUELIST.blockChance(glad, foe, ORIGIN_MELEE), 22 * 100 / 60, "Parry: lacznie 62%, dodatkowy rzut 22/60")
eq(DUELIST.blockChance(glad, foe, ORIGIN_SPELL), 0, "czary bez Arena Stance nie do zablokowania")
eq(DUELIST.blockChance(glad, foe, ORIGIN_CONDITION), 0, "obrazenia z warunkow nie do zablokowania")
glad.blockChance = 75
setPoints(glad, 802, 10)
near(DUELIST.blockChance(glad, foe, ORIGIN_MELEE), 15 * 100 / 25, "Parry podnosi sufit do 90%")
advance(3001)
eq(DUELIST.blockChance(glad, foe, ORIGIN_MELEE), 0, "po 3 s Parry gasnie, silnik juz ma sufit 75%")
setPoints(glad, 811, 10)
eq(DUELIST.blockCap(glad), 85, "Perfect Guard 10 pkt: sufit 85%")
glad.blockChance = 0
DUELIST.cast(glad, 805)
check(AURAS.isActive(glad, "Arena Stance"), "Arena Stance aktywna")
check(glad.cond[CONDITION_ATTRIBUTES .. ":40805"].params[CONDITION_PARAM_STAT_MAXMANAPOINTSPERCENT] == 75, "rezerwacja 25% many")
eq(glad.speed, 180, "Arena Stance: -10% szybkosci (200 -> 180)")
near(DUELIST.blockChance(glad, foe, ORIGIN_MELEE), 3, "Arena Stance +3% bloku")
near(DUELIST.blockChance(glad, foe, ORIGIN_SPELL), 1.5, "czary z polowa szansy")
DUELIST.cast(glad, 805)
eq(glad.speed, 200, "zgaszenie oddaje szybkosc")
check(glad.cond[CONDITION_ATTRIBUTES .. ":40805"] == nil, "zgaszenie zwalnia rezerwacje")

-- blok w haku: Favor, Perfect Guard, Counterattack (raz na sekunde)
fresh()
glad = newPlayer(17)
setPoints(glad, 806, 1)
setPoints(glad, 811, 2) -- leczenie 0.2% za blok
foe = newMonster(101, 100, 5000)
glad.health = 500
forced = always
DUELIST.cast(glad, 802)
eq(attack(foe, glad, 300), 0, "zablokowany cios nie zadaje obrazen")
eq(DUELIST.favorOf(glad), 2, "blok w Parry daje 2 Favor")
eq(glad.health, 502, "Perfect Guard: 0.2% maks. zycia za blok")
advance(0)
eq(foe.health, 5000 - math.floor(550 * 1.06), "Counterattack 55% x (1 + 2 stosy x 3%)")
attack(foe, glad, 300)
advance(0)
eq(foe.health, 5000 - math.floor(550 * 1.06), "druga kontra dopiero po sekundzie")
advance(1000)
attack(foe, glad, 300, ORIGIN_RANGED)
advance(0)
eq(foe.health, 5000 - math.floor(550 * 1.06), "Counterattack tylko po bloku wrecz")
forced = never
advance(3000)
eq(attack(foe, glad, 300), 300, "nieudany rzut - cios przechodzi")
eq(DUELIST.favorOf(glad), 6, "Favor bez zmian, gdy nie ma bloku (2+2+2)")
advance(10001)
eq(DUELIST.favorOf(glad), 0, "Favor znika po 10 s bez bloku")
DUELIST.addFavor(glad, 50)
eq(DUELIST.favorOf(glad), 10, "najwyzej 10 stosow")

-- Riposte: po bloku mocniej, bez many, +1 Favor, okno sie zuzywa
fresh()
glad = newPlayer(17)
foe = newMonster(101, 100, 50000)
DUELIST.cast(glad, 801, variantOf(foe))
eq(hits[#hits].value, 1050, "Riposte bez bloku 105%")
DUELIST.state.lastBlock[glad:getId()] = clock
glad.mana = 100
DUELIST.cast(glad, 801, variantOf(foe))
eq(hits[#hits].value, math.floor(1050 * 1.33), "po bloku +33%")
eq(DUELIST.favorOf(glad), 1, "po bloku +1 Favor")
advance(0)
eq(glad.mana, 110, "po bloku Riposte oddaje 10 many")
DUELIST.cast(glad, 801, variantOf(foe))
eq(hits[#hits].value, math.floor(1050 * 1.03), "okno zuzyte; zostaje premia z 1 stosu Favor (+3%)")

-- Sand Toss: stozek 1+3+5, oslepienie, +20% bloku przeciw oslepionym
fresh()
glad = newPlayer(17)
glad.direction = DIRECTION_EAST
local tiles = DUELIST.coneTiles(glad:getPosition(), 1, 0, 3)
eq(#tiles, 9, "stozek 3 kratki = 9 kratek")
local s1 = newMonster(101, 100, 5000)
local s2 = newMonster(103, 102, 5000)
local s3 = newMonster(103, 103, 5000)
local s4 = newMonster(99, 100, 5000)
DUELIST.cast(glad, 803)
eq(s1.health, 5000 - 420, "Sand Toss 42% przed postacia")
eq(s2.health, 5000 - 420, "Sand Toss na skraju stozka")
eq(s3.health, 5000, "poza stozkiem - nic")
eq(s4.health, 5000, "za plecami - nic")
check(DUELIST.isBlinded(s1), "trafiony oslepiony")
near(DUELIST.blockChance(glad, s1, ORIGIN_MELEE), 20, "+20% bloku przeciw oslepionemu")
advance(2201)
check(not DUELIST.isBlinded(s1), "oslepienie 2.2 s przy 1 pkt")

-- Dragnet: siec - spowolnienie, kazdy cios zlapanego zablokowany
fresh()
glad = newPlayer(17)
local netted = newMonster(104, 100, 5000)
DUELIST.cast(glad, 804, variantOf(netted))
eq(netted.health, 5000 - 840, "Dragnet 84%")
check(DUELIST.isNettedBy(glad, netted), "cel w sieci")
local netSlow = netted.conditions[#netted.conditions]
check(netSlow.params[CONDITION_PARAM_SUBID] == 20804 and netSlow.params[CONDITION_PARAM_TICKS] == 2200, "spowolnienie sieci 2.2 s")
near(netSlow.formula[1], -0.4, "siec: -40% szybkosci")
eq(DUELIST.blockChance(glad, netted, ORIGIN_MELEE), 100, "cios zlapanego zawsze zablokowany")
eq(attack(netted, glad, 500), 0, "hak blokuje cios zlapanego")
advance(2201)
near(DUELIST.blockChance(glad, netted, ORIGIN_MELEE), 1, "po czasie sieci zostaje tylko 1% z Favor za blok")

-- Shield Toss: linia do 5 kratek (do sciany), kazdy dwa razy, 1 s bez bloku
fresh()
glad = newPlayer(17)
glad.direction = DIRECTION_EAST
world.projectile[tkey(104, 100)] = true
local t1 = newMonster(101, 100, 5000)
local t2 = newMonster(103, 100, 5000)
local t3 = newMonster(105, 100, 5000)
eq(#DUELIST.lineTiles(glad:getPosition(), 1, 0, 5), 3, "linia konczy sie przed sciana")
DUELIST.cast(glad, 807)
eq(t1.health, 5000 - 630, "Shield Toss: pierwsze trafienie 63%")
check(DUELIST.buffActive(glad, "noBlock"), "po rzucie brak bloku")
eq(DUELIST.blockChance(glad, t1, ORIGIN_MELEE), 0, "bez bloku nawet z Undefeated itp.")
advance(400)
eq(t1.health, 5000 - 1260, "powrot: drugie trafienie")
eq(t2.health, 5000 - 1260, "drugi wrog w linii tez dwa razy")
eq(t3.health, 5000, "za sciana - nic")
advance(700)
check(not DUELIST.buffActive(glad, "noBlock"), "po 1 s blok wraca")

-- Blade Wall: dystans zawsze zablokowany, -30% ruchu do konca czasu
fresh()
glad = newPlayer(17)
foe = newMonster(103, 100, 5000)
DUELIST.cast(glad, 808)
eq(glad.speed, 140, "Blade Wall -30% szybkosci")
eq(DUELIST.blockChance(glad, foe, ORIGIN_RANGED), 100, "dystans zablokowany")
eq(DUELIST.blockChance(glad, foe, ORIGIN_MELEE), 0, "wrecz zwykla szansa")
advance(3000)
eq(glad.speed, 200, "po 2.2 s szybkosc wraca (ticker)")
eq(DUELIST.blockChance(glad, foe, ORIGIN_RANGED), 0, "po czasie dystans normalnie")

-- Salute the Crowd: zuzywa Favor, wlocznia na stos, oslepia
fresh()
glad = newPlayer(17)
check(not DUELIST.cast(glad, 809), "bez Favor czar sie nie rzuca")
DUELIST.addFavor(glad, 4)
local sa = newMonster(102, 100, 50000)
local sb = newMonster(98, 102, 50000)
local sc = newMonster(105, 100, 50000)
DUELIST.cast(glad, 809)
eq(DUELIST.favorOf(glad), 0, "Favor zuzyty")
eq((50000 - sa.health) + (50000 - sb.health), 4 * 330, "4 wlocznie po 33% w wrogow do 4 kratek")
eq(sc.health, 50000, "5 kratek - poza zasiegiem")

-- Colosseum: pierscien kolumn, Favor co sekunde w srodku, sprzatanie
fresh()
glad = newPlayer(17)
world.solid[tkey(102, 98)] = true
local onRing = newMonster(102, 100, 5000)
DUELIST.cast(glad, 810)
eq(castLog[#castLog].time, 800, "Colosseum ma cast 0.8 s")
local arena = DUELIST.state.colosseum[glad:getId()]
eq(#arena.pillars, 14, "16 kratek pierscienia bez sciany i kratki z potworem")
check(Tile(Position(98, 98, 7)):getItemById(1515) ~= nil, "kolumna stoi na pierscieniu")
check(DUELIST.insideColosseum(glad), "gracz w srodku")
near(DUELIST.counterFactor(glad), 1.11, "w srodku kontry +11%")
advance(1000)
eq(DUELIST.favorOf(glad), 1, "Favor co sekunde w srodku")
glad.pos = Position(105, 100, 7)
check(not DUELIST.insideColosseum(glad), "poza pierscieniem - nie")
advance(6000)
check(DUELIST.state.colosseum[glad:getId()] == nil, "po 6.5 s pierscien znika")
check(Tile(Position(98, 98, 7)):getItemById(1515) == nil, "kolumny sprzatniete")
glad.pos = Position(100, 100, 7)
DUELIST.cast(glad, 810)
DUELIST.forget(glad:getId())
check(Tile(Position(98, 98, 7)):getItemById(1515) == nil, "wylogowanie sprzata kolumny")

-- Undefeated: wszystko wrecz i z dystansu zablokowane, riposta po bloku, maks. Favor
fresh()
glad = newPlayer(17)
foe = newMonster(101, 100, 50000)
DUELIST.cast(glad, 812)
eq(DUELIST.favorOf(glad), 10, "Undefeated daje maks. Favor")
eq(attack(foe, glad, 900, ORIGIN_RANGED), 0, "dystans zablokowany")
advance(0)
eq(foe.health, 50000 - math.floor(550 * 1.3), "riposta 55% x (1 + 10 x 3%)")
eq(attack(foe, glad, 900, ORIGIN_SPELL), 900, "czary przechodza (bez Arena Stance)")

-- ---------------------------------------------------------------- Champion
fresh()
local champ = newPlayer(18)
local e1 = newMonster(101, 100, 50000)
DUELIST.cast(champ, 901, variantOf(e1))
check(DUELIST.isTauntedBy(champ, e1), "Valiant Strike prowokuje")
eq(challenged[e1:getId()], champ:getId(), "silnik dostal doChallengeCreature")
eq(DUELIST.valourOf(champ), 1, "trafienie sprowokowanego: +1 Valour")
eq(hits[#hits].value, 1100, "Valiant Strike 110%")
DUELIST.cast(champ, 901, variantOf(e1))
eq(hits[#hits].dealt, math.floor(1100 * 1.01), "Valour 1: +1% obrazen przeciw sprowokowanym")
advance(3301)
check(not DUELIST.isTauntedBy(champ, e1), "prowokacja 3.3 s")
advance(6000)
eq(DUELIST.valourOf(champ), 0, "Valour zanika 1/s po 6 s")
local pvp = newPlayer(3, 101, 101)
check(not DUELIST.taunt(champ, pvp, 3000), "gracza nie da sie sprowokowac")
local stubborn = newMonster(99, 100, 5000, {unchallengeable = true})
check(not DUELIST.taunt(champ, stubborn, 3000), "potwor bez isChallengeable odporny")

-- Taunt, Fortitude, Valour z zabicia, Conqueror, limit Valour, Renown
fresh()
champ = newPlayer(18)
local r1 = newMonster(102, 100, 5000)
local r2 = newMonster(98, 98, 5000)
local r3 = newMonster(103, 100, 5000)
DUELIST.cast(champ, 903)
check(DUELIST.isTauntedBy(champ, r1) and DUELIST.isTauntedBy(champ, r2), "Taunt: wrogowie w 2 kratkach")
check(not DUELIST.isTauntedBy(champ, r3), "3 kratki przy 1 pkt - nie")
champ.health = 100
DUELIST.cast(champ, 902)
eq(champ.health, 100 + 55 + 22, "Fortitude: 5.5% + 2 x 1.1%")
DUELIST.addValour(champ, 10)
champ.health = 100
DUELIST.heal(champ, 100)
eq(champ.health, 220, "Valour 10: +20% otrzymywanego leczenia")
eq(DUELIST.addValour(champ, 50), 20, "Valour najwyzej 20")
setPoints(champ, 911, 3)
eq(DUELIST.maxValour(champ), 23, "Renown 3 pkt: +3 maks. Valour")
setPoints(champ, 909, 1)
local victim = newMonster(101, 100, 10)
local bystander = newMonster(101, 102, 5000)
DUELIST.taunt(champ, victim, 3000)
local before = DUELIST.valourOf(champ)
DUELIST.cast(champ, 901, variantOf(victim))
check(victim.removed, "sprowokowany zabity")
eq(DUELIST.valourOf(champ), math.min(23, before + 1 + 3 + 2), "zabicie sprowokowanego: +1 trafienie, +3, Conqueror +2")
check(DUELIST.isTauntedBy(champ, bystander), "Conqueror przenosi prowokacje na wrogow w 2 kratkach")

-- Renown: przy maks. Valour prowokacja dluzsza; Valour nie zanika przy sprowokowanym obok
fresh()
champ = newPlayer(18)
setPoints(champ, 911, 10)
DUELIST.addValour(champ, 100)
eq(DUELIST.valourOf(champ), 30, "Renown 10: maks. 30")
eq(DUELIST.tauntDuration(champ, 3000), 4500, "przy maks. Valour prowokacja +50%")
local stay = newMonster(101, 100, 50000)
DUELIST.taunt(champ, stay, 60000)
advance(10000)
eq(DUELIST.valourOf(champ), 30, "Renown: bez zaniku przy sprowokowanym w 3 kratkach")
stay.pos = Position(110, 100, 7)
advance(8000)
check(DUELIST.valourOf(champ) < 30, "sprowokowany daleko - zanik wraca")

-- Impale: linia 3 kratek przez cel, sprowokowani +1 Valour
fresh()
champ = newPlayer(18)
local i1 = newMonster(101, 101, 50000)
local i2 = newMonster(102, 102, 50000)
local i3 = newMonster(103, 103, 50000)
local i4 = newMonster(104, 104, 50000)
DUELIST.taunt(champ, i2, 5000)
DUELIST.cast(champ, 904, variantOf(i1))
eq(i1.health, 50000 - 1150, "Impale 115% w cel")
eq(i3.health, 50000 - 1150, "i w trzecia kratke linii (po skosie)")
eq(i4.health, 50000, "czwarta kratka - nic")
eq(DUELIST.valourOf(champ), 2, "sprowokowany w linii: +1 za trafienie, +1 z Impale")

-- Goading Presence: rezerwacja z punktow, co 3 s prowokacja w 1/2/3 kratkach
fresh()
champ = newPlayer(18)
local g1 = newMonster(101, 100, 5000)
local g2 = newMonster(103, 100, 5000)
DUELIST.cast(champ, 905)
check(champ.cond[CONDITION_ATTRIBUTES .. ":40905"].params[CONDITION_PARAM_STAT_MAXMANAPOINTSPERCENT] == 75, "1 pkt: rezerwacja 25%")
check(DUELIST.isTauntedBy(champ, g1), "pierwszy tick od razu prowokuje sasiada")
check(not DUELIST.isTauntedBy(champ, g2), "zasieg 1 kratka przy 1 pkt")
setPoints(champ, 905, 10)
PROFESSION_SPELLS.refresh(champ)
check(champ.cond[CONDITION_ATTRIBUTES .. ":40905"].params[CONDITION_PARAM_STAT_MAXMANAPOINTSPERCENT] == 84, "10 pkt: refresh zmienia rezerwacje na 16%")
advance(3000)
check(DUELIST.isTauntedBy(champ, g2), "10 pkt: zasieg 3 kratki")
setPoints(champ, 905, 0)
PROFESSION_SPELLS.refresh(champ)
check(not AURAS.isActive(champ, "Goading Presence"), "bez punktow aura gasnie (wspolny refresh)")
check(champ.cond[CONDITION_ATTRIBUTES .. ":40905"] == nil, "i zwalnia rezerwacje")

-- Heroic Leap: celownik, skok, ladowanie 3x3, mana i cooldown przy skoku
fresh()
champ = newPlayer(18)
local l1 = newMonster(104, 101, 50000)
local l2 = newMonster(106, 100, 50000)
champ.mana = 30
check(not DUELIST.cast(champ, 907), "za malo many - bez celownika")
champ.mana = 100
check(DUELIST.cast(champ, 907) and aim ~= nil, "celownik wyslany")
eq(aim.key, "Heroic Leap", "celownik dla Heroic Leap")
aim.callback(champ, Position(106, 100, 7))
check(champ.pos.x == 100, "kratka 6 dalej - za daleko")
aim.callback(champ, Position(104, 101, 7))
check(champ.pos.x == 100, "kratka z potworem - nie")
world.pz[tkey(105, 100)] = true
aim.callback(champ, Position(105, 100, 7))
check(champ.pos.x == 100, "strefa ochronna - nie")
world.pz[tkey(105, 100)] = nil
champ.teleportFails = true
aim.callback(champ, Position(105, 100, 7))
check(champ.pos.x == 100 and champ.mana == 100, "nieudany teleport - bez skoku i bez kosztu")
eq(l1.health, 50000, "nieudany teleport - bez obrazen")
champ.teleportFails = nil
aim.callback(champ, Position(105, 100, 7))
check(champ.pos.x == 105 and champ.pos.y == 100, "skok na kratke")
eq(champ.mana, 65, "35 many przy skoku")
local leapCd = champ.cond[CONDITION_SPELLCOOLDOWN .. ":10907"]
check(leapCd and leapCd.params[CONDITION_PARAM_TICKS] == 10000, "cooldown 10 s przy skoku")
check(leapCd and leapCd.id == CONDITIONID_DEFAULT, "cooldown z CONDITIONID_DEFAULT (jak silnik)")
eq(l1.health, 50000 - 1050, "ladowanie 105% wokol")
eq(l2.health, 50000 - math.floor(1050 * 1.01), "drugi wrog obok ladowania (juz z Valour 1 z pierwszego)")
check(DUELIST.isTauntedBy(champ, l1) and DUELIST.isTauntedBy(champ, l2), "ladowanie prowokuje")

-- Crowning Blow: cel + sprowokowani w 3 kratkach, premia z Valour, zabicie +2 Valour
fresh()
champ = newPlayer(18)
local k1 = newMonster(101, 100, 50000)
local k2 = newMonster(103, 102, 50000)
local k3 = newMonster(102, 98, 50000)
local k4 = newMonster(102, 99, 100)
DUELIST.taunt(champ, k2, 10000)
DUELIST.taunt(champ, k4, 10000)
DUELIST.addValour(champ, 10, true)
DUELIST.cast(champ, 910, variantOf(k1))
eq(castLog[#castLog].time, 500, "Crowning Blow ma cast 0.5 s")
eq(k1.health, 50000 - (1300 + 110), "cel: 130% + 10 x 1.1%")
eq(k2.health, 50000 - math.floor((1300 + 110) * 1.10), "sprowokowany: to samo + 10% z Valour")
eq(k3.health, 50000, "niesprowokowany obok - nic")
check(k4.removed, "sprowokowany zabity")
eq(DUELIST.valourOf(champ), 10 + 2 + 3 + 2, "Valour: +1 za kazde z 2 trafien, +3 za zabicie, +2 z Crowning Blow")

-- Living Legend: maks. Valour bez zaniku, podwojne premie, prowokacja co sekunde, Leap bez cooldownu
fresh()
champ = newPlayer(18)
local ll = newMonster(103, 100, 50000)
champ.cond[CONDITION_SPELLCOOLDOWN .. ":10907"] = {}
DUELIST.cast(champ, 912)
eq(DUELIST.valourOf(champ), 20, "Living Legend: maks. Valour")
check(champ.cond[CONDITION_SPELLCOOLDOWN .. ":10907"] == nil, "zdejmuje cooldown Heroic Leap")
near(DUELIST.valourBonus(champ, 1), 0.4, "premia z Valour podwojona (20 x 1% x 2)")
check(DUELIST.isTauntedBy(champ, ll), "prowokuje w 3 kratkach od razu")
advance(9000)
eq(DUELIST.valourOf(champ), 20, "bez zaniku przez caly czas")
check(DUELIST.isTauntedBy(champ, ll), "prowokacja odswiezana co sekunde")
champ.mana = 100
DUELIST.cast(champ, 907)
aim.callback(champ, Position(102, 100, 7))
check(champ.cond[CONDITION_SPELLCOOLDOWN .. ":10907"] == nil, "Heroic Leap bez cooldownu w Living Legend")
advance(3000)
check(not DUELIST.buffActive(champ, "livingLegend"), "po 11 s koniec")

-- Unyielding: 2 sprowokowanych obok -> paraliz zdejmowany, szansa na Valour
fresh()
champ = newPlayer(18)
setPoints(champ, 906, 10)
local u1 = newMonster(101, 100, 50000)
local u2 = newMonster(99, 100, 50000)
DUELIST.taunt(champ, u1, 10000)
check(not DUELIST.unyieldingActive(champ), "jeden sprowokowany obok - nie")
DUELIST.taunt(champ, u2, 10000)
check(DUELIST.unyieldingActive(champ), "dwoch sprowokowanych obok - tak")
champ.cond[CONDITION_PARALYZE .. ":0"] = {}
advance(1000)
check(champ.cond[CONDITION_PARALYZE .. ":0"] == nil, "ticker zdejmuje paraliz")
local v0 = DUELIST.valourOf(champ)
DUELIST.cast(champ, 901, variantOf(u1))
eq(DUELIST.valourOf(champ), v0 + 2, "Unyielding 10 pkt: trafienie +1 i +1 (100%)")

-- forget czysci stan gracza i jego prowokacje
DUELIST.forget(champ:getId())
eq(DUELIST.valourOf(champ), 0, "forget: Valour")
check(not DUELIST.isTauntedBy(champ, u1), "forget: prowokacje")

-- ---------------------------------------------------------------- blok spells.xml
local block = assert(io.open("data/spells/blocks/duelist.xml")):read("a")
local rowLevel = {}
for _, tree in ipairs(SPELL_TREE.trees[3]) do
	for _, node in ipairs(tree.nodes) do
		rowLevel[node.id] = SPELL_TREE.rowLevels[node.row + 1]
	end
end
local count = 0
for id, name in pairs(DUELIST.spells) do
	local tag = block:match('(<instant[^>]-name="' .. name .. '"[^>]->)')
	check(tag ~= nil, name .. ": wpis w bloku")
	if tag then
		count = count + 1
		eq(tonumber(tag:match('spellid="(%d+)"')), 10000 + id, name .. ": spellid")
		check(tag:match('words="' .. name:lower() .. '"') ~= nil, name .. ": slowa = nazwa malymi literami")
		eq(tonumber(tag:match('level="(%d+)"')), rowLevel[id], name .. ": level = lvl rzedu")
		check(tag:match('needlearn="0"') ~= nil, name .. ": needlearn 0")
		eq(tag:match('script="([^"]+)"'), scriptFiles[id]:gsub("^data/spells/scripts/", ""), name .. ": skrypt")
		local body = block:match('name="' .. name .. '".-</instant>')
		local vocations = {}
		for voc in body:gmatch('<vocation name="([^"]+)"') do
			vocations[#vocations + 1] = voc
		end
		eq(table.concat(vocations, ","), "Duelist,Slayer,Gladiator,Champion", name .. ": wokacje")
		if DUELIST.refundMana[id] then
			eq(tonumber(tag:match('mana="(%d+)"')), DUELIST.refundMana[id], name .. ": zwrot many = koszt z bloku")
		end
		if DUELIST.auras[name] or id == 907 then
			eq(tag:match('mana="(%d+)"'), "0", name .. ": mana 0 (rezerwacja albo koszt przy skoku)")
		end
	end
end
eq(count, 25, "25 czarow aktywnych w bloku")
for id, name in pairs(DUELIST.passives) do
	check(not block:find('name="' .. name .. '"', 1, true), name .. ": pasyw bez wpisu")
end
check(not block:find('name="Banner of Valor"', 1, true), "Banner of Valor nie ma wpisu w bloku")

-- caly spells.xml: blok wstawiony, bez dubli nazw i spellid drzewek
local xml = assert(io.open("data/spells/spells.xml")):read("a")
for id, name in pairs(DUELIST.spells) do
	check(xml:find('spellid="' .. (10000 + id) .. '" name="' .. name .. '"', 1, true) ~= nil, name .. ": wstawiony do spells.xml")
end
local counts = {}
for tag in xml:gmatch("<instant[^>]->") do
	if not tag:find('enabled="0"', 1, true) then
		local name = tag:match('name="([^"]+)"')
		local words = tag:match('words="([^"]+)"')
		for _, value in ipairs({name, words}) do
			if value then
				counts[value:lower()] = (counts[value:lower()] or 0) + 1
			end
		end
	end
end
for _, name in pairs(DUELIST.spells) do
	eq(counts[name:lower()], 2, name .. ": nazwa i slowa tylko raz w calym spells.xml")
end

print(string.format("duelist_spells: %d sprawdzen, %d bledow", checks, failures))
os.exit(failures == 0 and 0 or 1)
