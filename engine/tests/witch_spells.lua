-- Test lib/core/spells_witch.lua na atrapie silnika (swiat stworow, kratki, zdarzenia w czasie;
-- prawdziwe profession_spells.lua i totems.lua):
--   spojnosc z drzewkiem, blokiem spells.xml i skryptami; liczby; zwloki; slugi (limity, ciosy,
--   Restless Dead, Charnel House, Lord of the Dead, pelzacze z Desecrate); Bone Armor; dusze
--   (zabicia, bossy, Soul Harvest, Eternal Lich, rezerwacja Deathly Chill); Frost, zamrozenie,
--   rozbicie, Permafrost; hexy z Doom, Black Grimoire, Frailty, Hex, Vulnerability, Despair;
--   Decay; Malediction, Bond of Agony, Profane Bloom, Void Sphere, Void Gaze; Soul Ward,
--   Phylactery, Wailing Soul, Frozen Soul, Death Coil, Glacial Tomb; celownik (mana i cooldown).
--   cd ~/tfs1098/server && lua5.4 tests/witch_spells.lua

local clock = 1000000
os.mtime = function() return clock end

COMBAT_NONE, COMBAT_HEALING, COMBAT_PHYSICALDAMAGE, COMBAT_FIREDAMAGE = 0, 1, 2, 3
COMBAT_ENERGYDAMAGE, COMBAT_EARTHDAMAGE, COMBAT_ICEDAMAGE, COMBAT_HOLYDAMAGE, COMBAT_DEATHDAMAGE = 4, 5, 6, 7, 8
ORIGIN_NONE, ORIGIN_CONDITION, ORIGIN_SPELL, ORIGIN_MELEE, ORIGIN_RANGED = 0, 1, 2, 3, 4
CONDITION_ATTRIBUTES, CONDITION_PARALYZE, CONDITION_CURSED, CONDITION_ROOT, CONDITION_SPELLCOOLDOWN = 10, 11, 12, 13, 14
CONDITIONID_DEFAULT, CONDITIONID_COMBAT = 0, 1
CONDITION_PARAM_SUBID, CONDITION_PARAM_TICKS, CONDITION_PARAM_STAT_MAXMANAPOINTSPERCENT = 1, 2, 3
CONDITION_PARAM_OWNER, CONDITION_PARAM_DELAYED, CONDITION_PARAM_SPEED = 5, 6, 7
MESSAGE_STATUS_SMALL = 1
CONST_PROP_BLOCKSOLID, CONST_PROP_BLOCKPROJECTILE, TILESTATE_PROTECTIONZONE = 1, 2, 4
RETURNVALUE_NOERROR, RETURNVALUE_NOTPOSSIBLE = 0, 1
DIRECTION_NORTH, DIRECTION_EAST, DIRECTION_SOUTH, DIRECTION_WEST = 0, 1, 2, 3
for i, name in ipairs({"NONE", "POFF", "BLOCKHIT", "MORTAREA", "EXPLOSIONAREA", "PURPLEENERGY", "SOUND_PURPLE",
		"ICEATTACK", "ICETORNADO", "GIANTICE", "MAGIC_BLUE", "GROUNDSHAKER", "HITAREA", "DRAWBLOOD", "ICEAREA",
		"SOUND_RED", "PURPLESMOKE", "MAGIC_GREEN"}) do
	_G["CONST_ME_" .. name] = i
end
CONST_ANI_DEATH, CONST_ANI_ICE, CONST_ANI_SUDDENDEATH, CONST_ANI_SPEAR, CONST_ANI_WHIRLWINDCLUB = 1, 2, 3, 4, 5

-- ---------------------------------------------------------------- swiat
local effects, shots, combats, messages = {}, {}, {}, {}
local PositionMeta = {}
PositionMeta.__index = PositionMeta
function PositionMeta:sendMagicEffect(e) effects[#effects + 1] = {x = self.x, y = self.y, e = e} end
function PositionMeta:sendDistanceEffect(to, e) shots[#shots + 1] = e end
function PositionMeta:isSightClear() return true end
Position = setmetatable({}, {__call = function(_, x, y, z) return setmetatable({x = x, y = y, z = z}, PositionMeta) end})
Position.directionOffset = {[0] = {x = 0, y = -1}, [1] = {x = 1, y = 0}, [2] = {x = 0, y = 1}, [3] = {x = -1, y = 0}}

local pzTiles, wallTiles = {}, {}
local function key(x, y) return x .. ":" .. y end
function Tile(pos)
	return {pos = Position(pos.x, pos.y, pos.z),
		getGround = function() return true end,
		hasProperty = function(_, p) return wallTiles[key(pos.x, pos.y)] == true end,
		hasFlag = function(_, f) return pzTiles[key(pos.x, pos.y)] == true end}
end

local world, nextId = {}, 100
function Creature(id)
	if type(id) == "table" then return id end
	local c = world[id]
	if c and not c.removed then return c end
	return nil
end
function Player(id)
	local c = Creature(id)
	return c and c.player and c or nil
end

local function base(c)
	c.conditions, c.events = {}, {}
	c.getId = function() return c.id end
	c.getName = function() return c.name end
	c.getPosition = function() return Position(c.pos.x, c.pos.y, c.pos.z) end
	c.getHealth = function() return c.health end
	c.getMaxHealth = function() return c.maxHealth end
	c.setMaxHealth = function(_, v) c.maxHealth = v end
	c.addHealth = function(_, v) c.health = math.max(0, math.min(c.maxHealth, c.health + v)) end
	c.isRemoved = function() return c.removed == true end
	c.getMaster = function() return c.master end
	c.setMaster = function(_, m) c.master = m end
	c.registerEvent = function(_, name) c.events[name] = true end
	c.addCondition = function(_, cond) c.conditions[cond.kind .. ":" .. tostring(cond.params[CONDITION_PARAM_SUBID])] = cond end
	c.removeCondition = function(_, kind, id, subId) c.conditions[kind .. ":" .. tostring(subId)] = nil end
	c.getTarget = function() return c.target end
	c.setTarget = function(_, t) c.target = t end
	c.setFollowCreature = function() end
	c.getOutfit = function() return c.outfit end
	c.setOutfit = function(_, o) c.outfit = o end
	c.getBaseSpeed = function() return c.baseSpeed or 200 end
	c.remove = function() c.removed = true; world[c.id] = nil end
	c.getTile = function() return Tile(c.pos) end
	c.move = function(_, tile)
		if not tile or wallTiles[key(tile.pos.x, tile.pos.y)] or c.conditions[CONDITION_ROOT .. ":31801"] then
			return RETURNVALUE_NOTPOSSIBLE
		end
		c.pos = {x = tile.pos.x, y = tile.pos.y, z = tile.pos.z}
		c.moves = (c.moves or 0) + 1
		return RETURNVALUE_NOERROR
	end
	world[c.id] = c
	return c
end

local function newMonster(name, x, y, health, boss)
	nextId = nextId + 1
	local m = base({id = nextId, name = name, pos = {x = x, y = y, z = 7}, health = health or 1000,
		maxHealth = health or 1000, outfit = {lookType = 35}, boss = boss})
	m.isMonster = function() return true end
	m.isPlayer = function() return false end
	m.getPlayer = function() return nil end
	m.getType = function() return {isBoss = function() return m.boss == true end} end
	m.selectTarget = function(_, t) m.target = t; return true end
	m.rename = function(_, n) m.name = n end
	return m
end

local function newPlayer(id, vocation, branch, x, y)
	local p = base({id = id, name = "P" .. id, pos = {x = x or 100, y = y or 100, z = 7}, health = 1000,
		maxHealth = 1000, player = true})
	p.vocation, p.branch, p.points, p.mana, p.manaSpent = vocation, branch, {}, 500, 0
	p.isMonster = function() return false end
	p.isPlayer = function() return true end
	p.getPlayer = function() return p end
	p.getVocation = function() return {getId = function() return p.vocation end} end
	p.getMana = function() return p.mana end
	p.addMana = function(_, v) p.mana = p.mana + v end
	p.addManaSpent = function(_, v) p.manaSpent = p.manaSpent + v end
	p.getDirection = function() return DIRECTION_EAST end
	p.sendTextMessage = function(_, _, text) messages[#messages + 1] = text end
	p.sendCancelMessage = function(_, text) messages[#messages + 1] = text end
	return p
end

Game = {}
function Game.getSpectators(pos, multifloor, onlyPlayers, rx1, rx2, ry1, ry2)
	local rx, ry = math.max(rx1 or 0, rx2 or 0), math.max(ry1 or 0, ry2 or 0)
	if rx == 0 and ry == 0 then
		rx, ry = 15, 11 -- jak w silniku: zasieg 0 = caly widok
	end
	local list = {}
	for _, c in pairs(world) do
		if not c.removed and c.pos.z == pos.z and math.abs(c.pos.x - pos.x) <= rx and math.abs(c.pos.y - pos.y) <= ry
				and (not onlyPlayers or c.player) then
			list[#list + 1] = c
		end
	end
	table.sort(list, function(a, b) return a.id < b.id end)
	return list
end
local createFails = false
function Game.createMonster(name, pos)
	if createFails then return nil end
	return newMonster(name, pos.x, pos.y, 100)
end

local events = {}
function addEvent(fn, ms, ...)
	events[#events + 1] = {at = clock + ms, fn = fn, args = {...}}
	return #events
end
function stopEvent() end
local function runUntil(target)
	while true do
		local best, index
		for i, e in ipairs(events) do
			if e.at <= target and (not best or e.at < best.at) then best, index = e, i end
		end
		if not best then break end
		table.remove(events, index)
		if best.at > clock then clock = best.at end
		best.fn(table.unpack(best.args))
	end
	clock = math.max(clock, target)
end
local function advance(ms) runUntil(clock + ms) end

local dying = {}
function doTargetCombat(cid, target, combatType, minimum, maximum, effect, origin)
	local attacker = Creature(cid)
	local value = math.floor(-(minimum + maximum) / 2)
	local p = PROFESSION_SPELLS.onHealthChange(target, attacker, value, combatType, 0, COMBAT_NONE, origin)
	combats[#combats + 1] = {attacker = cid, target = target.id, type = combatType, raw = value, value = p, origin = origin}
	target.health = target.health - p
	if target.health <= 0 and not dying[target.id] then
		dying[target.id] = true
		if target.events.WitchDeath then WITCH.onCreatureDeath(target) end
		target.removed = true
		world[target.id] = nil
	end
	return true
end

function Condition(kind, id)
	return {kind = kind, id = id, params = {}, damages = {},
		setParameter = function(self, k, v) self.params[k] = v end,
		addDamage = function(self, rounds, time, value) self.damages[#self.damages + 1] = {rounds, time, value} end}
end
function Variant(v)
	return {getNumber = function() return type(v) == "number" and v or 0 end,
		getPosition = function() return type(v) == "table" and v or nil end}
end

local roll = 1
math.random = function(a, b) if b then return a end return roll end

-- drzewko: punkty z p.points, wybrane drzewko z p.branch
SPELL_TREE = {maxPoints = 10}
function SPELL_TREE.treesFor(player) return {player} end
function SPELL_TREE.findNode(trees, id) return {id = id} end
function SPELL_TREE.points(player, node) return player.points[node.id] or 0 end
function SPELL_TREE.chosen(player) return player.branch and {key = player.branch} or nil end

SPELL_DAMAGE = {values = function() return -100, -200 end} -- srednio 150

AURAS = {active = {}, defs = {}}
function AURAS.register(def) AURAS.defs[def.name] = def end
function AURAS.isActive(player, name) return AURAS.active[player:getId() .. name] == true end
function AURAS.toggle(player, name) AURAS.active[player:getId() .. name] = not AURAS.active[player:getId() .. name] or nil; return true end
function AURAS.disable(player, name) AURAS.active[player:getId() .. name] = nil end

local aims = {}
GROUND_FX = {requestAim = function(player, key, size, cb) aims[#aims + 1] = {player = player, key = key, size = size, cb = cb} end}
local casts = {}
CASTING = {start = function(player, config, variant, fn)
	casts[#casts + 1] = config
	casts.last = fn(player, variant)
	return true
end}

dofile("data/lib/core/profession_spells.lua")
dofile("data/lib/core/totems.lua")
dofile("data/lib/core/dark_totem.lua")
dofile("data/lib/core/spells_witch.lua")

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
local function reset()
	for id, c in pairs(world) do c.removed = true end
	world, events, combats, messages, effects, aims, casts, dying = {}, {}, {}, {}, {}, {}, {}, {}
	AURAS.active = {}
	for k, v in pairs(WITCH.state) do
		if type(v) == "table" then WITCH.state[k] = {} end
	end
	WITCH.state.lastPrune = clock
	TOTEMS.byOwner = {}
	roll = 1
end
local function combatsOn(target)
	local list = {}
	for _, c in ipairs(combats) do if c.target == target.id then list[#list + 1] = c end end
	return list
end

-- ---------------------------------------------------------------- drzewko, blok spells.xml, skrypty
dofile("data/lib/core/spelltree.lua")
local witchTrees = SPELL_TREE.trees[6]
SPELL_TREE.treesFor = function(player) return {player} end
SPELL_TREE.findNode = function(trees, id) return {id = id} end
SPELL_TREE.points = function(player, node) return player.points[node.id] or 0 end
SPELL_TREE.chosen = function(player) return player.branch and {key = player.branch} or nil end
SPELL_TREE.maxPoints = 10

local rowLevels = {1, 1, 6, 12, 12, 18, 24, 24, 30, 36, 36, 42}
local block = assert(io.open("data/spells/blocks/witch.xml")):read("a")
local spellsXml = assert(io.open("data/spells/spells.xml")):read("a")
local inSpellsXml = spellsXml:match("WITCH BEGIN.-WITCH END") or ""
local total = 0
for _, tree in ipairs(witchTrees) do
	for i, name in ipairs(tree.spells) do
		local id = tree.idBase + i
		total = total + 1
		local active, passive = WITCH.spells[id], WITCH.passives[id]
		check((active ~= nil) ~= (passive ~= nil), name .. ": albo aktywny, albo pasyw")
		eq(active or passive, name, "nazwa jak w drzewku (id " .. id .. ")")
		check(WITCH.values[id] ~= nil, name .. ": liczby w WITCH.values")
		if active then
			check(WITCH.casts[id] ~= nil and WITCH.actions[id] ~= nil, name .. ": sposob rzucania i dzialanie")
			local tag = block:match('(<instant[^>]-name="' .. name .. '"[^>]->)')
			check(tag ~= nil, name .. ": wpis w bloku witch.xml")
			if tag then
				eq(tonumber(tag:match('spellid="(%d+)"')), 10000 + id, name .. ": spellid = 10000 + id")
				eq(tag:match('words="([^"]+)"'), name:lower(), name .. ": slowa = nazwa malymi literami")
				eq(tonumber(tag:match('level="(%d+)"')), rowLevels[i], name .. ": level rzedu")
				check(tag:match('needlearn="0"') ~= nil, name .. ": needlearn=0 (bramka w onSpellCheck)")
				local script = tag:match('script="([^"]+)"')
				local file = script and io.open("data/spells/scripts/" .. script)
				check(file ~= nil, name .. ": plik skryptu " .. tostring(script))
				if file then
					local text = file:read("a")
					check(text:find("SPELL_ID = " .. id, 1, true) ~= nil, name .. ": skrypt ma SPELL_ID " .. id)
					file:close()
				end
				local cfg = WITCH.casts[id]
				if cfg.mode == "aim" then
					eq(tonumber(tag:match('mana="(%d+)"')), 0, name .. ": celownik - mana 0 w spells.xml")
				else
					eq(tonumber(tag:match('mana="(%d+)"')), cfg.mana, name .. ": mana jak WITCH.casts")
					eq(tonumber(tag:match('cooldown="(%d+)"')), cfg.cooldown, name .. ": cooldown jak WITCH.casts")
				end
				if cfg.mode == "target" then
					check(tag:match('needtarget="1"') ~= nil, name .. ": needtarget")
					eq(tonumber(tag:match('range="(%d+)"')), cfg.range, name .. ": zasieg")
				end
			end
			local full = block:match('<instant[^>]-name="' .. name .. '".-</instant>') or ""
			for _, voc in ipairs({"Witch", "Necromancer", "Occultist", "Lich"}) do
				check(full:find('<vocation name="' .. voc .. '" />', 1, true) ~= nil, name .. ": wokacja " .. voc)
			end
			if inSpellsXml ~= "" and inSpellsXml:find("<instant", 1, true) then
				check(inSpellsXml:find('name="' .. name .. '"', 1, true) ~= nil, name .. ": blok wstawiony do spells.xml")
			end
		else
			check(not block:find('name="' .. name .. '"', 1, true), name .. ": pasyw bez wpisu w spells.xml")
			check(WITCH.casts[id] == nil, name .. ": pasyw bez kosztow")
		end
	end
end
eq(total, 36, "36 czarow w drzewkach Witch")
check(PROFESSION_SPELLS.modules.witch ~= nil and PROFESSION_SPELLS.byVocation[26] ~= nil, "modul zarejestrowany dla wokacji")

-- ---------------------------------------------------------------- liczby z rozpiski (1 i 10 pkt)
local function v(id, k, points) return WITCH.values[id][k][1] + WITCH.values[id][k][2] * points end
near(v(1601, "hit", 1), 33, "Raise Skeleton 1 pkt 33%"); near(v(1601, "hit", 10), 60, "Raise Skeleton 10 pkt 60%")
near(v(1602, "layer", 1), 5.5, "Bone Armor 5.5%"); near(v(1603, "life", 10), 9, "Corpse Explosion 9% zycia")
eq(math.floor(v(1609, "count", 1)), 5, "Army of the Dead 1 pkt: 5"); eq(math.floor(v(1609, "count", 10)), 10, "Army 10 pkt: 10")
near(v(1805, "recharge", 1), 190, "Phylactery 190 s"); near(v(1805, "recharge", 10), 100, "Phylactery 100 s")
near(v(1712, "damage", 10), 100, "Void Gaze 100%"); near(v(1711, "duration", 10), 4, "Black Grimoire +4 s")
eq(WITCH.steps(1, 2), 2, "kroki: 2 przy 1 pkt"); eq(WITCH.steps(5, 2), 3, "3 przy 5"); eq(WITCH.steps(10, 2), 4, "4 przy 10")

-- ---------------------------------------------------------------- zwloki i smierc potworow
reset()
local necro = newPlayer(1, 25, "necromancer")
local rat = newMonster("Rat", 103, 100, 50)
WITCH.watch(rat)
check(rat.events.WitchDeath == true, "watch rejestruje WitchDeath")
rat.health = 0
WITCH.onCreatureDeath(rat)
local corpses = WITCH.corpsesNear(necro:getPosition(), 7)
eq(#corpses, 1, "smierc przy Necromancerze zostawia zwloki")
eq(corpses[1].maxHealth, 50, "zwloki pamietaja maks. zycie")
eq(corpses[1].look.lookType, 35, "i wyglad")
local far = newMonster("Rat", 110, 100, 50)
WITCH.onCreatureDeath(far)
eq(#WITCH.corpsesNear(necro:getPosition(), 20), 1, "8 kratek dalej - bez zwlok")
WITCH.addBonePile(Position(101, 100, 7))
eq(#WITCH.corpsesNear(necro:getPosition(), 4, false), 1, "zombie pomija kupki kosci")
eq(WITCH.corpsesNear(necro:getPosition(), 4)[1].bones, true, "najblizsza jest kupka kosci")
clock = clock + 30001
eq(#WITCH.corpsesNear(necro:getPosition(), 7), 0, "zwloki znikaja po 30 s")

-- ---------------------------------------------------------------- slugi
reset()
necro = newPlayer(1, 25, "necromancer")
WITCH.addCorpse(Position(102, 100, 7), {lookType = 35}, 400)
check(WITCH.cast(necro, 1601, Variant(1)), "Raise Skeleton rzucony")
eq(WITCH.minionCount(necro, "skeleton"), 2, "ze zwlok 2 szkielety przy 1 pkt")
eq(#WITCH.corpsesNear(necro:getPosition(), 7), 0, "zwloki zuzyte")
eq(casts[1].time, 600, "czas rzucania 0.6 s")
WITCH.cast(necro, 1601, Variant(1))
eq(WITCH.minionCount(necro, "skeleton"), 3, "bez zwlok 1 szkielet z ziemi")
necro.points[1601] = 10
WITCH.addCorpse(Position(102, 100, 7), nil, 0, true)
WITCH.cast(necro, 1601, Variant(1))
eq(WITCH.minionCount(necro, "skeleton"), 4, "limit 4 szkieletow (najstarsze zastapione)")
local skeleton = Creature(WITCH.minions(necro)[1].cid)
eq(skeleton.maxHealth, 200, "szkielet ma 20% maks. zycia")
eq(skeleton.master, necro, "sluga gracza")
necro.points[1611] = 5
eq(WITCH.minionLimit(necro, "skeleton"), 5, "Charnel House 5 pkt: +1 do limitu")
-- cios szkieletu: 60% (10 pkt) z 150 = 90, Restless Dead 0
local enemy = newMonster("Orc", 101, 101, 5000)
skeleton.pos = {x = 101, y = 100, z = 7}
local entry = WITCH.minions(necro)[1]
entry.next = 0
WITCH.minionAct(necro, skeleton, entry)
local hit = combatsOn(enemy)[1]
check(hit ~= nil and hit.attacker == necro.id, "szkielet bije od wlasciciela (jak totem)")
eq(hit and hit.raw, 90, "cios 60% obrazen broni")
eq(skeleton.target, enemy, "sluga dostaje cel")
necro.points[1606] = 10
entry.next = 0
WITCH.minionAct(necro, skeleton, entry)
eq(combatsOn(enemy)[2].raw, 117, "Restless Dead 10 pkt: 60% * 1.3 = 78% z 150")
WITCH.minionAct(necro, skeleton, entry)
eq(#combatsOn(enemy), 2, "nastepny cios dopiero po 1.5 s")
-- zabity sluga: Restless Dead (szansa 100% przy 10 pkt) podnosi go raz jeszcze, bez kolejnego wstania
necro.points[1611] = 0
skeleton.health = 0
local before = WITCH.minionCount(necro, "skeleton", true)
WITCH.minionTick(necro.id)
eq(WITCH.minionCount(necro, "skeleton", true), before, "zabity szkielet wstaje raz jeszcze (Restless Dead)")
local risen = WITCH.minions(necro)[#WITCH.minions(necro)]
check(risen.noRise and risen.extra, "wstaly nie wstanie drugi raz i jest poza limitem")
eq(risen.expires - clock, 6000, "wstaly zyje 6 s")
Creature(risen.cid).health = 0
WITCH.minionTick(necro.id)
eq(WITCH.minionCount(necro, "skeleton", true), before - 1, "wstaly zabity znika na dobre")
-- Charnel House: wygasly sluga zostawia kupke kosci
necro.points[1611] = 1
local e2 = WITCH.minions(necro)[1]
clock = e2.expires + 1
WITCH.minionTick(necro.id)
check(e2.gone, "sluga wygasa po czasie")
check(#WITCH.corpsesNear(Position(e2.pos.x, e2.pos.y, 7), 0) >= 1, "Charnel House: kupka kosci po wygasnieciu")
-- twardy limit 15 (slugi "extra" poza limitem typu)
reset()
necro = newPlayer(1, 25, "necromancer")
for i = 1, 20 do
	WITCH.spawnMinion(necro, "skeleton", necro:getPosition(), {percent = 30, extra = true})
end
eq(WITCH.minionCount(necro, nil, true), 15, "najwyzej 15 slug naraz")
-- Lord of the Dead: slugi nie wygasaja, smierc slugi dokleja warstwe Bone Armor (do 6)
necro.points[1612] = 1
WITCH.cast(necro, 1612, Variant(1))
check(WITCH.buffActive(necro, "lord"), "Lord of the Dead aktywny")
eq(WITCH.minionBonus(necro), 1.11, "Lord: +11% obrazen slug")
clock = clock + 10000
WITCH.minionTick(necro.id)
eq(WITCH.minionCount(necro, nil, true), 15, "w Lord of the Dead slugi nie wygasaja")
for i = 1, 8 do
	Creature(WITCH.minions(necro)[i].cid).health = 0
end
WITCH.minionTick(necro.id)
eq(WITCH.layerCount(necro), 6, "8 smierci slug = 6 warstw (limit Lorda)")
-- wrog ginacy przy Lordzie wstaje od razu jako szkielet, bez zwlok
local orc = newMonster("Orc", 102, 100, 100)
local count = WITCH.minionCount(necro, nil, true)
WITCH.onCreatureDeath(orc)
eq(WITCH.minionCount(necro, nil, true), count + 1, "Lord: zabity wrog wstaje jako szkielet")
eq(#WITCH.corpsesNear(necro:getPosition(), 7), 0, "i nie zostawia zwlok")
-- zombie: kopia wygladu, zycie z potwora (limit 150% gracza), kupka kosci sie nie nadaje
reset()
necro = newPlayer(1, 25, "necromancer")
WITCH.addBonePile(Position(101, 100, 7))
check(not WITCH.actions[1604](necro), "zombie nie wstaje z kupki kosci")
WITCH.addCorpse(Position(102, 100, 7), {lookType = 77}, 20000)
check(WITCH.actions[1604](necro), "zombie ze zwlok")
local zombie = Creature(WITCH.minions(necro)[1].cid)
eq(zombie.outfit.lookType, 77, "zombie wyglada jak potwor")
eq(zombie.maxHealth, 1500, "zycie najwyzej 150% gracza")
WITCH.addCorpse(Position(102, 100, 7), {lookType = 78}, 1000)
WITCH.actions[1604](necro)
eq(WITCH.minionCount(necro, "zombie"), 1, "jeden zombie naraz przy 1 pkt")
eq(Creature(WITCH.minions(necro)[1].cid).maxHealth, 220, "22% z 1000")
-- mag strzela z dystansu
local mageCorpse = WITCH.addCorpse(Position(101, 100, 7), nil, 0, true)
check(WITCH.actions[1607](necro), "mag ze zwlok")
local mageEntry = WITCH.minions(necro)[2]
local mage = Creature(mageEntry.cid)
mage.pos = {x = 100, y = 100, z = 7}
local target = newMonster("Orc", 104, 100, 5000)
mageEntry.next = 0
WITCH.minionAct(necro, mage, mageEntry)
eq(combatsOn(target)[1] and combatsOn(target)[1].type, COMBAT_DEATHDAMAGE, "mag bije smiercia z 4 kratek")
eq(combatsOn(target)[1].raw, 66, "pocisk 44% z 150")

-- ---------------------------------------------------------------- Desecrate (totem) i pelzacze
reset()
necro = newPlayer(1, 25, "necromancer")
check(WITCH.cast(necro, 1610, Variant(1)), "Desecrate prosi o celownik")
eq(aims[1].key, "Desecrate", "celownik czaru Desecrate")
aims[1].cb(necro, Position(103, 100, 7))
eq(necro.mana, 450, "mana placona po kliknieciu (50)")
check(necro.conditions[CONDITION_SPELLCOOLDOWN .. ":11610"] ~= nil, "cooldown 16 s nakladany recznie")
eq(necro.conditions[CONDITION_SPELLCOOLDOWN .. ":11610"].params[CONDITION_PARAM_TICKS], 16000, "16 s")
eq(TOTEMS.count(necro, "desecrate"), 1, "nagrobek stoi")
local foe = newMonster("Orc", 106, 100, 5000)
advance(1500)
eq(WITCH.minionCount(necro, "crawler", true), 1, "po 1.5 s wypelza pelzacz")
local crawlerEntry = WITCH.minions(necro)[1]
local crawler = Creature(crawlerEntry.cid)
crawler.pos = {x = 105, y = 100, z = 7}
WITCH.minionAct(necro, crawler, crawlerEntry)
check(crawlerEntry.gone, "pelzacz wybucha przy wrogu")
eq(combatsOn(foe)[1].raw, 82, "wybuch 55% z 150 (w dol)")
advance(9000)
eq(TOTEMS.count(necro, "desecrate"), 0, "nagrobek znika po 9 s")
check(#WITCH.corpsesNear(Position(103, 100, 7), 1) >= 3, "zostawia 3 kupki kosci")

-- ---------------------------------------------------------------- Corpse Explosion, Bone Spear, Army
reset()
necro = newPlayer(1, 25, "necromancer")
WITCH.cast(necro, 1603, Variant(1))
aims[1].cb(necro, Position(104, 100, 7))
eq(necro.mana, 500, "bez zwlok: mana zwrocona")
check(necro.conditions[CONDITION_SPELLCOOLDOWN .. ":11603"] == nil, "bez zwlok: bez cooldownu")
WITCH.addCorpse(Position(104, 100, 7), nil, 2000)
local victim = newMonster("Orc", 105, 101, 5000)
WITCH.cast(necro, 1603, Variant(1))
aims[2].cb(necro, Position(104, 100, 7))
-- 85% z 150 = 127.5 i 4.5% z 2000 = 90 -> -85-90 / -170-90 = srednio 217
eq(combatsOn(victim)[1].raw, 217, "wybuch: bron + 4.5% zycia zmarlego")
eq(necro.mana, 480, "mana 20")
WITCH.addCorpse(Position(104, 100, 7), nil, 1000000)
WITCH.actions[1603](necro, Position(104, 100, 7))
eq(combatsOn(victim)[2].raw, 127 + 450, "czesc z zycia najwyzej 300% obrazen broni")
-- Bone Spear: linia w strone celu
local s1, s2 = newMonster("Orc", 102, 100, 5000), newMonster("Orc", 104, 100, 5000)
necro.target = s2
WITCH.actions[1605](necro)
check(#combatsOn(s1) == 1 and #combatsOn(s2) == 1, "wlocznia trafia kazdego w linii")
eq(#combatsOn(victim), 2, "wlocznia nie trafia poza linia")
eq(#WITCH.corpsesNear(Position(102, 100, 7), 0), 1, "pierwszy trafiony gubi kupke kosci")
eq(#WITCH.corpsesNear(Position(104, 100, 7), 0), 0, "drugi nie (1 pkt)")
-- Army of the Dead: zwloki i kupki kosci w 5 kratkach naraz
reset()
necro = newPlayer(1, 25, "necromancer")
for i = 1, 7 do WITCH.addBonePile(Position(100 + i % 4, 100 + math.floor(i / 4), 7)) end
check(WITCH.actions[1609](necro), "Army of the Dead")
eq(WITCH.minionCount(necro, "skeleton", true), 5, "1 pkt: 5 szkieletow")
eq(WITCH.minionCount(necro, "skeleton"), 0, "poza limitem typu")
-- Bone Prison
local jailed = newMonster("Orc", 102, 100, 5000)
local pilesBefore = #WITCH.corpsesNear(jailed:getPosition(), 1)
check(WITCH.actions[1608](necro, jailed), "Bone Prison")
eq(jailed.conditions[CONDITION_ROOT .. ":11608"].params[CONDITION_PARAM_TICKS], 2200, "klatka 2.2 s")
advance(2200)
eq(#WITCH.corpsesNear(jailed:getPosition(), 1) - pilesBefore, 1, "po klatce 1 kupka kosci")
check(not WITCH.actions[1608](necro, newPlayer(9, 1, nil, 101, 100)), "klatka tylko na potwory")

-- ---------------------------------------------------------------- Bone Armor
reset()
necro = newPlayer(1, 25, "necromancer")
WITCH.boneArmorTick(necro)
eq(WITCH.layerCount(necro), 0, "bez zwlok bez warstwy")
for i = 1, 4 do WITCH.addCorpse(Position(101, 100, 7), nil, 10) end
for i = 1, 4 do WITCH.boneArmorTick(necro) end
eq(WITCH.layerCount(necro), 3, "najwyzej 3 warstwy z aury")
eq(#WITCH.corpsesNear(necro:getPosition(), 4), 1, "pelna zbroja nie zjada zwlok")
-- warstwa 55 (5.5% z 1000); cios 120 zdejmuje dwie warstwy i 10 z trzeciej
local p, pt, s = WITCH.onTakeDamage(necro, nil, 100, COMBAT_PHYSICALDAMAGE, 20, COMBAT_FIREDAMAGE, ORIGIN_MELEE)
eq(p + s, 0, "120 pochloniete przez warstwy")
eq(WITCH.layerCount(necro), 1, "zostala jedna warstwa")
p, pt, s = WITCH.onTakeDamage(necro, nil, 100, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE)
eq(p, 55, "ostatnia warstwa (45 z 55) pochlania czesc")
eq(WITCH.layerCount(necro), 0, "zbroja peka")

-- ---------------------------------------------------------------- dusze
reset()
local lich = newPlayer(2, 27, "lich")
local wolf = newMonster("Wolf", 103, 100, 10)
PROFESSION_SPELLS.onHealthChange(wolf, lich, 5, COMBAT_ICEDAMAGE, 0, COMBAT_NONE, ORIGIN_SPELL)
check(wolf.events.WitchDeath, "trafienie rejestruje smierc")
WITCH.onCreatureDeath(wolf)
eq(WITCH.soulsOf(lich), 1, "zabity w 5 s od trafienia: +1 dusza")
local wolf2 = newMonster("Wolf", 103, 100, 10)
PROFESSION_SPELLS.onHealthChange(wolf2, lich, 5, COMBAT_ICEDAMAGE, 0, COMBAT_NONE, ORIGIN_SPELL)
clock = clock + 5001
WITCH.onCreatureDeath(wolf2)
eq(WITCH.soulsOf(lich), 1, "po 5 s bez duszy")
local boss = newMonster("Boss", 103, 100, 10, true)
PROFESSION_SPELLS.onHealthChange(boss, lich, 5, COMBAT_ICEDAMAGE, 0, COMBAT_NONE, ORIGIN_SPELL)
WITCH.onCreatureDeath(boss)
eq(WITCH.soulsOf(lich), 4, "boss: +3 dusze")
eq(WITCH.addSouls(lich, 20), 10, "najwyzej 10 dusz")
AURAS.active["2Deathly Chill"] = true
eq(WITCH.spendable(lich), 8, "Deathly Chill wiaze 2 dusze")
eq(WITCH.spendSouls(lich, 10), 8, "wydac mozna tylko niezwiazane")
eq(WITCH.soulsOf(lich), 2, "zwiazane zostaja")
AURAS.active = {}
WITCH.state.souls[2] = 0
check(not WITCH.actions[1808](lich), "Deathly Chill bez 2 dusz sie nie wlacza")
-- Soul Harvest: dusza za trafionego (do 3), potem 2 za zabicie
local herd = {}
for i = 1, 4 do herd[i] = newMonster("Sheep", 100 + i % 3, 101, 5000) end
WITCH.actions[1809](lich)
eq(WITCH.soulsOf(lich), 3, "Soul Harvest: najwyzej 3 dusze")
local sheep = newMonster("Sheep", 101, 100, 10)
PROFESSION_SPELLS.onHealthChange(sheep, lich, 5, COMBAT_ICEDAMAGE, 0, COMBAT_NONE, ORIGIN_SPELL)
WITCH.onCreatureDeath(sheep)
eq(WITCH.soulsOf(lich), 5, "w oknie Soul Harvest: 2 dusze za zabicie")
-- Eternal Lich: do 15 dusz, po koncu z powrotem 10
WITCH.actions[1812](lich)
eq(WITCH.addSouls(lich, 20), 15, "Eternal Lich: do 15 dusz")
clock = clock + 11001
eq(WITCH.soulsOf(lich), 10, "po Eternal Lich najwyzej 10")

-- ---------------------------------------------------------------- Frost i zamrozenie
reset()
lich = newPlayer(2, 27, "lich")
local yeti = newMonster("Yeti", 102, 100, 5000)
yeti.baseSpeed = 200
eq(WITCH.addFrost(lich, yeti, 2), 2, "2 Frost")
eq(yeti.conditions[CONDITION_PARALYZE .. ":21801"].params[CONDITION_PARAM_SPEED], -24, "spowolnienie 6% za Frost")
clock = clock + 4001
eq(WITCH.frostStacks(yeti), 0, "Frost gasnie po 4 s")
WITCH.addFrost(lich, yeti, 4)
WITCH.addFrost(lich, yeti, 1)
check(WITCH.isFrozen(yeti), "5 Frost = zamrozenie")
eq(yeti.conditions[CONDITION_ROOT .. ":31801"].params[CONDITION_PARAM_TICKS], 1500, "zamrozenie 1.5 s")
check(yeti.conditions[CONDITION_PARALYZE .. ":21801"] == nil, "zamrozony bez spowolnienia")
local p0 = WITCH.onTakeDamage(lich, yeti, 300, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE)
eq(p0, 0, "zamrozony wrog nie zadaje obrazen Lichowi")
clock = clock + 1501
check(not WITCH.isFrozen(yeti), "po 1.5 s odmarza")
WITCH.addFrost(lich, yeti, 5)
check(not WITCH.isFrozen(yeti), "przez 4 s odporny na zamrozenie")
clock = clock + 4000
WITCH.addFrost(lich, yeti, 5)
check(WITCH.isFrozen(yeti), "po odpornosci znow zamarza")
local frostBoss = newMonster("Boss", 102, 101, 5000, true)
eq(WITCH.freeze(lich, frostBoss), 500, "boss zamarza na 0.5 s")
lich.points[1811] = 10
eq(WITCH.freezeThreshold(lich), 4, "Permafrost 10 pkt: zamrozenie przy 4 Frost")
local yeti2 = newMonster("Yeti", 101, 101, 5000)
WITCH.addFrost(lich, yeti2, 4)
eq(yeti2.conditions[CONDITION_ROOT .. ":31801"].params[CONDITION_PARAM_TICKS], 2500, "Permafrost: +1 s zamrozenia")
-- Chilling Touch: rozbicie zamrozonego
reset()
lich = newPlayer(2, 27, "lich")
local block1 = newMonster("Yeti", 101, 100, 5000)
local side = newMonster("Yeti", 102, 100, 5000)
WITCH.freeze(lich, block1)
WITCH.actions[1803](lich, block1)
check(not WITCH.isFrozen(block1), "rozbicie konczy zamrozenie")
eq(combatsOn(block1)[1].raw, 247, "rozbicie 165% z 150")
eq(WITCH.frostStacks(side), 2, "sasiad rozbitego dostaje 2 Frost")
WITCH.actions[1803](lich, side)
check(WITCH.isFrozen(side), "2 + 3 Frost = zamrozenie")
-- Death Coil zuzywa Frost
local coil = newMonster("Yeti", 103, 100, 5000)
WITCH.addFrost(lich, coil, 3)
WITCH.actions[1807](lich, coil)
eq(combatsOn(coil)[1].raw, 279, "Death Coil: 120% + 3 x 22% = 186% z 150")
eq(WITCH.frostStacks(coil), 0, "Frost zuzyty")
-- Glacial Tomb: zamraza wszystkich, zamrozonych rozbija
local t1, t2 = newMonster("Yeti", 110, 100, 5000), newMonster("Yeti", 111, 101, 5000)
WITCH.freeze(lich, t2)
WITCH.actions[1810](lich, Position(110, 100, 7))
check(WITCH.isFrozen(t1), "Glacial Tomb zamraza")
check(not WITCH.isFrozen(t2), "juz zamrozony peka")
eq(combatsOn(t2)[1].raw, 198, "rozbicie 132% z 150")
-- Deathly Chill: Frost wokol i mniej obrazen od wrogow z Frost
AURAS.active["2Deathly Chill"] = true
local near1 = newMonster("Orc", 101, 101, 5000)
WITCH.deathlyChillTick(lich)
eq(WITCH.frostStacks(near1), 1, "aura: +1 Frost w 2 kratkach")
eq(WITCH.onTakeDamage(lich, near1, 1000, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE), 955, "4.5% mniej od wroga z Frost")
AURAS.active = {}

-- ---------------------------------------------------------------- Soul Ward, Phylactery, Eternal Lich, Wailing Soul, Frozen Soul
reset()
lich = newPlayer(2, 27, "lich")
WITCH.addSouls(lich, 2)
WITCH.actions[1802](lich)
eq(WITCH.state.wards[2].count, 3, "Soul Ward: 1 + 2 wydane dusze")
eq(WITCH.soulsOf(lich), 0, "dusze wydane")
eq(WITCH.onTakeDamage(lich, nil, 50, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE), 0, "oslona polyka cale trafienie")
eq(WITCH.onTakeDamage(lich, nil, 300, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE), 190, "najwyzej 11% maks. zycia (110)")
eq(WITCH.onTakeDamage(lich, nil, 30, COMBAT_FIREDAMAGE, 0, COMBAT_NONE, ORIGIN_CONDITION), 30, "tiki warunkow omijaja oslony")
eq(WITCH.state.wards[2].count, 1, "zostala jedna oslona")
-- Phylactery
lich.points[1805] = 1
lich.health = 100
eq(WITCH.onTakeDamage(lich, nil, 500, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_SPELL), 390, "bez 3 dusz Phylactery nie dziala (oslona 110)")
WITCH.state.wards[2] = nil
WITCH.addSouls(lich, 3)
local close = newMonster("Orc", 101, 100, 5000)
lich.health = 300
eq(WITCH.onTakeDamage(lich, close, 500, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE), 190, "Phylactery: zostaje 11% zycia")
eq(WITCH.soulsOf(lich), 0, "Phylactery zjada 3 dusze")
check(WITCH.isFrozen(close), "i zamraza wrogow w 2 kratkach")
check(not WITCH.phylacteryReady(lich), "odnowienie")
clock = clock + 190001
check(WITCH.phylacteryReady(lich), "po 190 s znow gotowa")
lich.health = 50
WITCH.addSouls(lich, 3)
eq(WITCH.onTakeDamage(lich, nil, 500, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_SPELL), 0, "przy zyciu ponizej 11%: cios zerowy")
advance(0)
eq(lich.health, 110, "i leczenie do 11%")
-- Eternal Lich: dusza zamiast smierci, +22% zimna i smierci
reset()
lich = newPlayer(2, 27, "lich")
WITCH.actions[1812](lich)
WITCH.addSouls(lich, 1)
lich.health = 10
eq(WITCH.onTakeDamage(lich, nil, 500, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_SPELL), 0, "Eternal Lich: dusza bierze cios")
eq(WITCH.soulsOf(lich), 0, "dusza wydana")
local dummy = newMonster("Dummy", 103, 100, 100000)
eq(WITCH.onDealDamage(lich, dummy, 100, COMBAT_ICEDAMAGE, 0, COMBAT_NONE, ORIGIN_SPELL), 122, "Eternal Lich: +22% zimna")
eq(WITCH.onDealDamage(lich, dummy, 100, COMBAT_FIREDAMAGE, 0, COMBAT_NONE, ORIGIN_SPELL), 100, "ognia nie")
lich.points[1811] = 10
near(WITCH.onDealDamage(lich, dummy, 100, COMBAT_ICEDAMAGE, 0, COMBAT_NONE, ORIGIN_SPELL), 100 * 1.3 * 1.22, "Permafrost +30% zimna")
-- fala mrozu co 2 s
local waveTarget = newMonster("Orc", 101, 100, 5000)
advance(2000)
eq(WITCH.frostStacks(waveTarget), 1, "fala mrozu: +1 Frost w 3x3")
-- Wailing Soul: dusze wracaja, gdy cel zginie
reset()
lich = newPlayer(2, 27, "lich")
WITCH.addSouls(lich, 3)
local weak = newMonster("Rat", 103, 100, 100)
WITCH.actions[1804](lich, weak)
eq(combatsOn(weak)[1].raw, 264, "Wailing Soul: 110% + 3 x 22% = 176% z 150")
eq(WITCH.soulsOf(lich), 4, "cel zginal: 3 dusze wracaja (+1 za zabicie)")
local strong = newMonster("Orc", 103, 100, 50000)
WITCH.actions[1804](lich, strong)
eq(WITCH.soulsOf(lich), 1, "cel przezyl: dusze przepadaja")
-- Frozen Soul
lich.health = 500
WITCH.addSouls(lich, 2)
local chilled = newMonster("Orc", 102, 100, 5000)
check(WITCH.actions[1806](lich), "Frozen Soul")
eq(lich.health, 632, "3 dusze x 4.4% z 1000")
eq(WITCH.frostStacks(chilled), 3, "wrog w 2 kratkach: Frost za kazda dusze")
check(not WITCH.actions[1806](lich), "bez dusz sie nie rzuca")

-- ---------------------------------------------------------------- hexy, Doom, Black Grimoire
reset()
local occ = newPlayer(3, 26, "occultist")
local goblin = newMonster("Goblin", 102, 100, 5000)
local hex = WITCH.applyHex(occ, goblin, "hex")
eq(WITCH.doom(hex), 0, "Doom na start 0")
clock = clock + 4000
eq(WITCH.doom(hex), 4, "+1 Doom na sekunde")
near(WITCH.hexFactor(hex, goblin), 1.2, "4 Doom = +20% efektu")
clock = clock + 4100
check(WITCH.hexOf(goblin, "hex") == nil, "hex trwa 8 s")
hex = WITCH.applyHex(occ, goblin, "hex")
clock = clock + 3000
WITCH.applyHex(occ, goblin, "hex")
eq(WITCH.doom(WITCH.hexOf(goblin, "hex")), 3, "ten sam hex odswieza czas, Doom zostaje")
WITCH.applyHex(occ, goblin, "vulnerability")
check(WITCH.hexOf(goblin, "hex") == nil and WITCH.hexOf(goblin, "vulnerability") ~= nil, "1 hex na wrogu: nowy zastepuje najstarszy")
WITCH.applyHex(occ, goblin, "frailty")
check(WITCH.hexOf(goblin, "vulnerability") ~= nil, "Frailty nie zajmuje miejsca")
occ.points[1711] = 1
eq(WITCH.hexSlots(occ), 2, "Black Grimoire: 2 hexy")
occ.points[1711] = 10
eq(WITCH.hexSlots(occ), 3, "Black Grimoire 10 pkt: 3 hexy")
eq(WITCH.hexDuration(occ), 12000, "+4 s trwania")
local fast = WITCH.applyHex(occ, goblin, "hex")
clock = clock + 2000
eq(WITCH.doom(fast), 3, "Doom 50% szybciej: 2 s = 3 Doom")
clock = clock + 20000
eq(WITCH.doom(WITCH.applyHex(occ, goblin, "despair")), 0, "nowy hex od zera")
local bossHexed = newMonster("Boss", 103, 100, 5000, true)
near(WITCH.hexFactor(WITCH.applyHex(occ, bossHexed, "hex"), bossHexed), 0.5, "boss: hex w polowie")

-- ---------------------------------------------------------------- Decay
reset()
occ = newPlayer(3, 26, "occultist")
goblin = newMonster("Goblin", 102, 100, 5000)
local weights = WITCH.decayWeights(0.25, 6)
local sum = 0
for _, w in ipairs(weights) do sum = sum + w end
near(sum, 1, "wagi Decay sumuja sie do 1")
near(weights[2] / weights[1], 1.25, "kazdy tik o 25% wiekszy")
local decay = WITCH.applyDecay(occ, goblin, 600)
local cursed = goblin.conditions[CONDITION_CURSED .. ":11701"]
check(cursed and #cursed.damages == 6, "Decay = 6 tikow CONDITION_CURSED")
eq(cursed.params[CONDITION_PARAM_OWNER], 3, "wlasciciel Decay = Occultist")
local totalDecay = 0
for _, d in ipairs(cursed.damages) do totalDecay = totalDecay - d[3] end
check(math.abs(totalDecay - 600) <= 3, "suma tikow = pula (" .. totalDecay .. ")")
check(-cursed.damages[6][3] > -cursed.damages[1][3] * 3, "ostatni tik ~3x pierwszy")
clock = clock + 3000
local rest = WITCH.decayRemaining(decay)
WITCH.applyDecay(occ, goblin, 100)
local merged = 0
for _, d in ipairs(goblin.conditions[CONDITION_CURSED .. ":11701"].damages) do merged = merged - d[3] end
check(math.abs(merged - (rest + 100)) <= 3, "nowy Decay dodaje reszte starego")
WITCH.applyHex(occ, goblin, "vulnerability")
WITCH.applyDecay(occ, goblin, 600)
local vd = goblin.conditions[CONDITION_CURSED .. ":11701"].damages
check(-vd[2][3] / -vd[1][3] > 1.4, "na Vulnerability Decay rosnie o 50%")
-- Chaos Bolt: 105% i Decay 44% trafienia
reset()
occ = newPlayer(3, 26, "occultist")
goblin = newMonster("Goblin", 102, 100, 5000)
WITCH.cast(occ, 1701, Variant(goblin.id))
eq(combatsOn(goblin)[1].type, COMBAT_DEATHDAMAGE, "Chaos Bolt = obrazenia death (chaos)")
eq(combatsOn(goblin)[1].raw, 157, "105% z 150")
eq(WITCH.state.decay[goblin.id] and #WITCH.state.decay[goblin.id].ticks, 6, "Chaos Bolt nakleja Decay")

-- ---------------------------------------------------------------- Frailty, Hex (rozklad), Vulnerability, Abyssal Mantle
reset()
occ = newPlayer(3, 26, "occultist")
goblin = newMonster("Goblin", 101, 100, 5000)
AURAS.active["3Dark Shroud"] = true
eq(WITCH.onTakeDamage(occ, goblin, 100, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE), 100, "pierwszy cios: Frailty dopiero po nim")
check(WITCH.hexOf(goblin, "frailty", 3) ~= nil, "Dark Shroud naklada Frailty")
near(WITCH.onTakeDamage(occ, goblin, 100, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE), 93.5, "Frailty: 6.5% mniej")
clock = clock + 10000
WITCH.onTakeDamage(occ, goblin, 100, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE)
clock = clock + 6000
near(WITCH.onTakeDamage(occ, goblin, 100, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE), 100 - 6.5 * 1.3, "Frailty rosnie z Doom (6 Doom)")
AURAS.active = {}
local rotting = newMonster("Goblin", 101, 101, 5000)
WITCH.applyHex(occ, rotting, "hex")
WITCH.onTakeDamage(occ, rotting, 50, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE)
check(WITCH.hasDecay(rotting), "Hex: wrog gnije, gdy zrani Occultista")
local firstStart = WITCH.state.decay[rotting.id].start
clock = clock + 500
WITCH.onTakeDamage(occ, rotting, 50, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE)
eq(WITCH.state.decay[rotting.id].start, firstStart, "rozklad najwyzej raz na sekunde")
local vuln = newMonster("Goblin", 104, 100, 5000)
WITCH.applyHex(occ, vuln, "vulnerability")
near(WITCH.onDealDamage(occ, vuln, 100, COMBAT_DEATHDAMAGE, 0, COMBAT_NONE, ORIGIN_SPELL), 105.5, "Vulnerability: +5.5%")
local other = newPlayer(4, 26, "occultist")
near(WITCH.onDealDamage(other, vuln, 100, COMBAT_DEATHDAMAGE, 0, COMBAT_NONE, ORIGIN_SPELL), 100, "cudza Vulnerability nie liczy sie")
occ.points[1705] = 10
WITCH.refresh(occ)
occ.health = 500
advance(1000)
check(WITCH.state.mantle[3], "Abyssal Mantle: wrog z Decay w 6 kratkach")
eq(occ.health, 510, "regeneracja 1% na sekunde")
eq(WITCH.onTakeDamage(occ, nil, 100, COMBAT_DEATHDAMAGE, 0, COMBAT_NONE, ORIGIN_CONDITION), 70, "30% mniej z obrazen w czasie")
eq(WITCH.onTakeDamage(occ, nil, 100, COMBAT_DEATHDAMAGE, 0, COMBAT_NONE, ORIGIN_SPELL), 100, "zwykle trafienia bez zmian")
clock = clock + 7000
advance(1000)
check(not WITCH.state.mantle[3], "Decay zgasl - plaszcz tez")

-- ---------------------------------------------------------------- Malediction, Void Gaze, Profane Bloom, Bond, Void Sphere, Despair
reset()
occ = newPlayer(3, 26, "occultist")
occ.points[1711] = 1
goblin = newMonster("Goblin", 102, 100, 50000)
WITCH.applyHex(occ, goblin, "hex")
WITCH.applyHex(occ, goblin, "vulnerability")
clock = clock + 5000
-- Profane Bloom
reset()
occ = newPlayer(3, 26, "occultist")
occ.points[1708] = 5
local dead = newMonster("Goblin", 102, 100, 10)
local n1, n2, n3 = newMonster("Goblin", 103, 100, 5000), newMonster("Goblin", 104, 100, 5000), newMonster("Goblin", 109, 100, 5000)
WITCH.applyHex(occ, dead, "despair")
clock = clock + 6000
eq(WITCH.bloom(dead), 2, "5 pkt: hex skacze na 2 wrogow w 3 kratkach")
eq(WITCH.doom(WITCH.hexOf(n1, "despair", 3)), 3, "z 50% Doom (6 -> 3)")
check(WITCH.hexOf(n3, "despair") == nil, "dalszy wrog nie")
-- Bond of Agony: czesc obrazen na pozostalych, bez rekurencji
reset()
occ = newPlayer(3, 26, "occultist")
local b1, b2, b3 = newMonster("Goblin", 102, 100, 5000), newMonster("Goblin", 103, 100, 5000), newMonster("Goblin", 104, 100, 5000)
check(not WITCH.actions[1709](occ), "Bond of Agony: trzeba 2 hexowanych")
WITCH.applyHex(occ, b1, "hex"); WITCH.applyHex(occ, b2, "hex"); WITCH.applyHex(occ, b3, "hex")
check(WITCH.actions[1709](occ), "Bond of Agony")
doTargetCombat(occ.id, b1, COMBAT_DEATHDAMAGE, -100, -100, CONST_ME_NONE, ORIGIN_SPELL)
advance(0)
eq(combatsOn(b2)[1] and combatsOn(b2)[1].raw, 22, "22% obrazen na kazdym zwiazanym")
eq(#combatsOn(b1), 1, "dzielone obrazenia nie wracaja")
eq(#combats, 3, "i nie dziela sie dalej")
doTargetCombat(occ.id, b1, COMBAT_DEATHDAMAGE, -50, -50, CONST_ME_NONE, ORIGIN_CONDITION)
advance(0)
eq(#combats, 4, "tiki Decay sie nie dziela")
-- Void Sphere: jeden wybuch 3x3, efekt 3090 na srodku
reset()
occ = newPlayer(3, 26, "occultist")
local blastIn = newMonster("Goblin", 111, 101, 5000)
local blastOut = newMonster("Goblin", 112, 100, 5000)
check(WITCH.actions[1707](occ, Position(110, 100, 7)), "Void Sphere: wybuch")
eq(#combatsOn(blastIn), 1, "Void Sphere: 3x3 dostaje jedno trafienie")
eq(#combatsOn(blastOut), 0, "Void Sphere: poza 3x3 nic")
advance(5000)
eq(#combatsOn(blastIn), 1, "Void Sphere: bez kolejnych pulsow")
eq(WITCH.voidBlast.effect, 3090, "Void Sphere: efekt 3090")
eq(WITCH.casts[1710].mode, "aim", "Malediction: celownik")
-- Malediction (dawna Void Sphere): przyciaga o krok, bije rdzen 3x3, na koniec +3 Doom
reset()
occ = newPlayer(3, 26, "occultist")
local pulled = newMonster("Goblin", 112, 100, 5000)
local core = newMonster("Goblin", 110, 101, 5000)
WITCH.applyHex(occ, core, "hex")
WITCH.actions[1710](occ, Position(110, 100, 7))
eq(pulled.pos.x, 111, "krok do srodka sfery")
eq(#combatsOn(core), 1, "rdzen 3x3 dostaje obrazenia od razu")
advance(3000)
eq(#combatsOn(core), 4, "4 pulsy")
advance(1000)
eq(WITCH.doom(WITCH.hexOf(core, "hex", 3)), 4 + 3, "zapadniecie: +3 Doom hexom w rdzeniu")
-- Dark Totem (dawniej Despair): totem wstaje po 1.4 s, bije co sekunde, chowa sie po 15 s
reset()
occ = newPlayer(3, 26, "occultist")
local totemFoe = newMonster("Goblin", 102, 100, 5000)
check(WITCH.actions[1706](occ, Position(100, 100, 7)), "Dark Totem: totem wstaje")
eq(TOTEMS.count(occ, "witch_dark_totem"), 0, "Dark Totem: w trakcie wstawania jeszcze go nie ma")
advance(1400)
eq(TOTEMS.count(occ, "witch_dark_totem"), 1, "Dark Totem stoi po 1.4 s")
advance(3000)
check(#combatsOn(totemFoe) >= 3, "Dark Totem bije najblizszego wroga co sekunde")
advance(15000)
eq(TOTEMS.count(occ, "witch_dark_totem"), 0, "Dark Totem chowa sie po 15 s")

-- ---------------------------------------------------------------- celownik, hak obrazen, forget
reset()
occ = newPlayer(3, 26, "occultist")
occ.mana = 10
WITCH.cast(occ, 1703, Variant(3))
aims[1].cb(occ, Position(101, 100, 7))
eq(occ.mana, 10, "za malo many: celownik nic nie robi")
occ.mana = 100
WITCH.cast(occ, 1703, Variant(3))
aims[2].cb(occ, Position(101, 100, 7))
eq(occ.mana, 85, "Hex: 15 many po kliknieciu")
eq(occ.conditions[CONDITION_SPELLCOOLDOWN .. ":11703"].params[CONDITION_PARAM_TICKS], 3000, "Hex: cooldown 3 s")
eq(casts[1].time, 500, "Hex: czas rzucania 0.5 s")
check(casts[1].followDirection == false, "czar z celownikiem nie liczy kierunku na nowo")
-- obrazenia od slugi ida do haka wlasciciela
necro = newPlayer(1, 25, "necromancer")
local s = WITCH.spawnMinion(necro, "skeleton", necro:getPosition(), {percent = 30})
local hurt = newMonster("Orc", 101, 100, 5000)
TOTEMS.strike(s, necro, hurt, COMBAT_PHYSICALDAMAGE, -10, -10)
check(hurt.events.WitchDeath, "trafienie slugi rejestruje smierc potwora")
necro.points[1611] = 1
WITCH.forget(1)
check(s.removed, "forget usuwa slugi")
eq(#WITCH.corpsesNear(necro:getPosition(), 3), 0, "bez kupek kosci przy forget")
check(WITCH.state.souls[1] == nil and WITCH.state.layers[1] == nil, "forget czysci stan gracza")

print(string.format("witch_spells: %d sprawdzen, %d bledow", checks, failures))
os.exit(failures == 0 and 0 or 1)
