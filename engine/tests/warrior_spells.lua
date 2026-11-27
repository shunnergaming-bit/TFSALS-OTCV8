-- Test lib/core/spells_warrior.lua na atrapie silnika (kratki, potwory, zegar, kolejka addEvent).
-- Laduje prawdziwe spelltree.lua, profession_spells.lua, totems.lua, groundfx.lua, auras.lua
-- i banners.lua. Sprawdza: zgodnosc z drzewkiem i blokiem spells.xml, punkty i liczby, Mase,
-- odrzut (waga, Zderzenia, Kregle, glaz, taranowanie), Jade (zanik, pekanie, armor), Exert
-- (okrzyki, echo, fala, cisza, skorupa), totemy (limit, prowokacja, Jade z trafien i zniszczenia),
-- szyk, rozkazy, sztandary (Standard Bearer, Warlord's Charge, Grand Standard) i skrypty czarow.
--   cd ~/tfs1098/server && lua5.4 tests/warrior_spells.lua

-- ---------------------------------------------------------------- zegar i addEvent
local clock = 1000000
os.mtime = function() return clock end
local realTime = os.time
os.time = function() return math.floor(clock / 1000) end

local events, eventId = {}, 0
function addEvent(fn, delay, ...)
	eventId = eventId + 1
	events[#events + 1] = {at = clock + math.max(0, delay or 0), id = eventId, fn = fn, args = {...}, n = select("#", ...)}
	return eventId
end
function stopEvent(id)
	for i = #events, 1, -1 do
		if events[i].id == id then table.remove(events, i) end
	end
end
local function run(ms)
	local target = clock + (ms or 0)
	while true do
		local best, index
		for i, e in ipairs(events) do
			if e.at <= target and (not best or e.at < best.at or (e.at == best.at and e.id < best.id)) then
				best, index = e, i
			end
		end
		if not best then break end
		table.remove(events, index)
		clock = math.max(clock, best.at)
		best.fn(table.unpack(best.args, 1, best.n))
	end
	clock = target
end

-- ---------------------------------------------------------------- stale silnika
setmetatable(_G, {__index = function(_, k)
	if type(k) == "string" and (k:match("^CONST_ME_") or k:match("^CONST_ANI_")) then return 0 end
end})
COMBAT_NONE, COMBAT_PHYSICALDAMAGE, COMBAT_HEALING, COMBAT_FIREDAMAGE = 0, 1, 2, 4
ORIGIN_NONE, ORIGIN_CONDITION, ORIGIN_SPELL, ORIGIN_MELEE, ORIGIN_RANGED = 0, 1, 2, 3, 4
CONDITION_ATTRIBUTES, CONDITION_SPELLCOOLDOWN, CONDITION_HASTE, CONDITION_PARALYZE = 1, 2, 3, 4
CONDITIONID_DEFAULT, CONDITIONID_COMBAT = 0, 1
CONDITION_PARAM_SUBID, CONDITION_PARAM_TICKS, CONDITION_PARAM_STAT_MAXMANAPOINTSPERCENT = 1, 2, 3
CONDITION_PARAM_STAT_MAXHITPOINTSPERCENT, CONDITION_PARAM_SPEED = 4, 5
CONDITION_PARAM_SPECIALSKILL_CRITICALHITCHANCE, CONDITION_PARAM_SPECIALSKILL_CRITICALHITAMOUNT = 6, 7
MESSAGE_STATUS_SMALL = 1
DIRECTION_NORTH, DIRECTION_EAST, DIRECTION_SOUTH, DIRECTION_WEST = 0, 1, 2, 3
DIRECTION_SOUTHWEST, DIRECTION_SOUTHEAST, DIRECTION_NORTHWEST, DIRECTION_NORTHEAST = 4, 5, 6, 7
TILESTATE_PROTECTIONZONE, TILESTATE_FLOORCHANGE, TILESTATE_TELEPORT = 1, 2, 4
CONST_PROP_BLOCKSOLID, FLAG_IGNOREFIELDDAMAGE, RETURNVALUE_NOERROR = 1, 16, 0
RETURNVALUE_NOTENOUGHMANA = 5
json = {encode = function() return "{}" end, decode = function() return {} end}

function Condition(kind, id)
	return {kind = kind, id = id, params = {},
		setParameter = function(self, k, v) self.params[k] = v end}
end

-- ---------------------------------------------------------------- swiat: kratki, przedmioty, stwory
local walls, pz, items = {}, {}, {}
local creatures, nextId = {}, 100
local hits, effects = {}, 0
local function key(x, y, z) return x .. ":" .. y .. ":" .. z end

local PositionMeta = {}
PositionMeta.__index = PositionMeta
function Position(x, y, z)
	if type(x) == "table" then x, y, z = x.x, x.y, x.z end
	return setmetatable({x = x, y = y, z = z}, PositionMeta)
end
function PositionMeta:sendMagicEffect() effects = effects + 1 end
function PositionMeta:sendDistanceEffect() effects = effects + 1 end
function PositionMeta:isSightClear() return true end

local function creatureAt(position)
	for _, c in pairs(creatures) do
		if c.pos.x == position.x and c.pos.y == position.y and c.pos.z == position.z then
			return c
		end
	end
	return nil
end

function Tile(position)
	local k = key(position.x, position.y, position.z)
	local tile = {}
	function tile:getGround() return true end
	function tile:hasFlag(flag) return flag == TILESTATE_PROTECTIONZONE and pz[k] == true end
	function tile:hasProperty() return walls[k] == true end
	function tile:getTopCreature() return creatureAt(position) end
	function tile:getCreatures()
		local c = creatureAt(position)
		return c and {c} or {}
	end
	function tile:queryAdd()
		if walls[k] or creatureAt(position) then return 1 end
		return RETURNVALUE_NOERROR
	end
	function tile:getItemById(id)
		for _, item in ipairs(items[k] or {}) do
			if item.id == id then return item end
		end
		return nil
	end
	return tile
end

local function newCreature(kind, x, y)
	nextId = nextId + 1
	local c = {id = nextId, pos = {x = x, y = y, z = 7}, health = 1000000, maxHealth = 1000000, conditions = {},
		kind = kind, baseSpeed = 200, speed = 200, events = {}, selected = nil}
	function c:getId() return c.id end
	function c:getPosition() return Position(c.pos.x, c.pos.y, c.pos.z) end
	function c:teleportTo(p) c.pos = {x = p.x, y = p.y, z = p.z} end
	function c:getHealth() return c.health end
	function c:getMaxHealth() return c.maxHealth end
	function c:addHealth(v) c.health = math.max(0, math.min(c.maxHealth, c.health + v)) end
	function c:isRemoved() return c.removed == true end
	function c:isMonster() return kind == "monster" end
	function c:isPlayer() return kind == "player" end
	function c:getPlayer() return kind == "player" and c or nil end
	function c:getMaster() return c.master end
	function c:getBaseSpeed() return c.baseSpeed end
	function c:changeSpeed(d) c.speed = c.speed + d end
	function c:addCondition(cond) c.conditions[(cond.params[CONDITION_PARAM_SUBID] or 0) .. ":" .. cond.kind] = cond end
	function c:removeCondition(kind, _, subId)
		if subId then
			c.conditions[subId .. ":" .. kind] = nil
		else
			for k in pairs(c.conditions) do
				if k:match(":" .. kind .. "$") then c.conditions[k] = nil end
			end
		end
	end
	function c:condition(subId, kind) return c.conditions[subId .. ":" .. kind] end
	function c:remove() c.removed = true; creatures[c.id] = nil end
	function c:registerEvent(name) c.events[name] = true end
	creatures[c.id] = c
	return c
end

local function newMonster(x, y, opts)
	local m = newCreature("monster", x, y)
	opts = opts or {}
	m.boss, m.heavy = opts.boss, opts.heavy
	function m:getType()
		return {isBoss = function() return m.boss == true end, isPushable = function() return not m.heavy end}
	end
	function m:addTarget(t) m.targetList = m.targetList or {}; m.targetList[#m.targetList + 1] = t:getId() end
	function m:selectTarget(t) m.selected = t:getId(); return true end
	function m:setMaster(master) m.master = master end
	function m:rename(name) m.name = name end
	function m:setOutfit(o) m.outfit = o end
	function m:setMaxHealth(v) m.maxHealth = v end
	return m
end

local function newPlayer(vocationId, x, y)
	local p = newCreature("player", x, y)
	p.vocation, p.storage, p.mana, p.maxMana, p.messages = vocationId, {}, 1000, 1000, {}
	p.direction, p.armour, p.armourPercent, p.cancels = DIRECTION_EAST, 0, 0, {}
	local base = {getId = function() return 2 end, getDemotion = function() return nil end}
	function p:getVocation()
		return {getId = function() return p.vocation end,
			getDemotion = function() return p.vocation ~= 2 and base or nil end}
	end
	function p:getStorageValue(k) return p.storage[k] or -1 end
	function p:setStorageValue(k, v) p.storage[k] = v end
	function p:getMana() return p.mana end
	function p:getMaxMana() return p.maxMana end
	function p:addMana(v) p.mana = math.max(0, math.min(p.maxMana, p.mana + v)) end
	function p:addManaSpent() end
	function p:sendTextMessage(_, text) p.messages[#p.messages + 1] = text end
	function p:sendCancelMessage(text) p.cancels[#p.cancels + 1] = text end
	function p:sendExtendedOpcode() end
	function p:getDirection() return p.direction end
	function p:getTile() return Tile(p.pos) end
	function p:getTarget() return p.target end
	function p:getParty() return p.party end
	function p:getGroup() return {getAccess = function() return false end} end
	function p:getArmorValue() return p.armour, p.armourPercent end
	return p
end

local function setPoints(player, id, points)
	player.storage[SPELL_TREE.storageNodeBase + id] = points
end

function Creature(id)
	if type(id) == "table" then return id end
	return creatures[id]
end
function Player(id)
	local c = creatures[id]
	return c and c.kind == "player" and c or nil
end
function Variant(v)
	return {getNumber = function() return type(v) == "number" and v or 0 end,
		getPosition = function() return type(v) == "table" and v or Position(0, 0, 0) end,
		getString = function() return "" end}
end

Game = {}
function Game.getSpectators(position, _, onlyPlayers, minX, maxX, minY, maxY)
	local result = {}
	for _, c in pairs(creatures) do
		if c.pos.z == position.z and math.abs(c.pos.x - position.x) <= (maxX or minX)
				and math.abs(c.pos.y - position.y) <= (maxY or minY) and (not onlyPlayers or c.kind == "player") then
			result[#result + 1] = c
		end
	end
	table.sort(result, function(a, b) return a.id < b.id end)
	return result
end
function Game.createMonster(_, position)
	if creatureAt(position) or walls[key(position.x, position.y, position.z)] then return nil end
	return newMonster(position.x, position.y)
end
function Game.createItem(id, _, position)
	local k = key(position.x, position.y, position.z)
	local item = {id = id}
	function item:decay() item.decaying = true end
	function item:remove()
		for i, it in ipairs(items[k] or {}) do
			if it == item then table.remove(items[k], i) end
		end
	end
	items[k] = items[k] or {}
	table.insert(items[k], item)
	return item
end

function doTargetCombat(cid, target, combatType, minimum, maximum, effect, origin, blockArmor)
	hits[#hits + 1] = {target = target:getId(), min = minimum, max = maximum, blockArmor = blockArmor}
	target.health = target.health + math.floor((minimum + maximum) / 2)
	if target.health <= 0 then target:remove() end
	return true
end

SPELL_DAMAGE = {values = function() return -100, -200 end}

CASTING = {started = {}}
function CASTING.start(player, config, variant, cast)
	CASTING.started[#CASTING.started + 1] = config
	return cast(player, variant or Variant(player:getId()))
end

-- ---------------------------------------------------------------- prawdziwe moduly
dofile("data/lib/core/spelltree.lua")
dofile("data/lib/core/profession_spells.lua")
dofile("data/lib/core/totems.lua")
dofile("data/lib/core/groundfx.lua")
dofile("data/lib/core/auras.lua")
dofile("data/lib/core/banners.lua")
dofile("data/lib/core/spells_warrior.lua")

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
local function at(c, x, y) return c.pos.x == x and c.pos.y == y end
local function reset()
	for id in pairs(creatures) do creatures[id] = nil end
	walls, pz, items, hits, events = {}, {}, {}, {}, {}
	for k in pairs(BANNERS.active) do BANNERS.active[k] = nil end
	for k in pairs(BANNERS.guard) do BANNERS.guard[k] = nil end
	for k in pairs(TOTEMS.byOwner) do TOTEMS.byOwner[k] = nil end
	for k in pairs(AURAS.active) do AURAS.active[k] = nil end
	for _, tbl in pairs(WARRIOR.state) do
		for k in pairs(tbl) do tbl[k] = nil end
	end
	GROUND_FX.pendingAim = {}
end
local function hitsOn(c)
	local list = {}
	for _, h in ipairs(hits) do
		if h.target == c.id then list[#list + 1] = h end
	end
	return list
end

-- ================================================================ dane: drzewko, blok spells.xml, sztandary
local nodes = {}
for _, tree in ipairs(SPELL_TREE.trees[2]) do
	for _, node in ipairs(tree.nodes) do nodes[node.id] = node end
end
local named = 0
for id, name in pairs(WARRIOR.spells) do
	named = named + 1
	check(nodes[id] and nodes[id].name == name, name .. ": ta sama nazwa w SPELL_TREE (id " .. id .. ")")
	if not WARRIOR.banners[id] then
		check(WARRIOR.values[id] ~= nil, name .. ": liczby w WARRIOR.values")
	end
end
eq(named, 36, "36 czarow Warriora")

local block = assert(io.open("data/spells/blocks/warrior.xml")):read("a")
local entries = 0
for _ in block:gmatch("<instant ") do entries = entries + 1 end
eq(entries, 28, "28 wpisow w bloku (36 - 5 pasywow - 3 sztandary)")
for id, name in pairs(WARRIOR.spells) do
	local tag = block:match('(<instant[^>]-name="' .. name:gsub("'", "'") .. '"[^>]->)')
	if WARRIOR.passives[id] or WARRIOR.banners[id] then
		check(tag == nil, name .. ": pasyw/sztandar bez wpisu w bloku")
	else
		check(tag ~= nil, name .. ": wpis w bloku")
		if tag then
			local cost = WARRIOR.costs[id]
			eq(tonumber(tag:match('spellid="(%d+)"')), 10000 + id, name .. ": spellid = 10000 + id")
			check(tag:match('words="' .. name:lower() .. '"') ~= nil, name .. ": slowa = nazwa malymi literami")
			eq(tonumber(tag:match('level="(%d+)"')), SPELL_TREE.rowLevels[nodes[id].row + 1], name .. ": level rzedu")
			check(tag:match('needlearn="0"') ~= nil, name .. ": needlearn=0 (bramka w onSpellCheck)")
			eq(tonumber(tag:match('mana="(%d+)"')), cost.aim and 0 or cost.mana, name .. ": mana jak WARRIOR.costs")
			eq(tonumber(tag:match('cooldown="(%d+)"')), cost.aim and WARRIOR.aimCooldown or cost.cooldown, name .. ": cooldown jak WARRIOR.costs")
			local script = tag:match('script="([^"]+)"')
			local f = script and io.open("data/spells/scripts/" .. script)
			check(f ~= nil, name .. ": plik skryptu istnieje")
			if f then f:close() end
		end
	end
end
local vocs = 0
for _ in block:gmatch('<vocation name="Warrior" />%s*<vocation name="Titan" />%s*<vocation name="Warbringer" />%s*<vocation name="Warlord" />') do vocs = vocs + 1 end
eq(vocs, 28, "kazdy wpis: Warrior + 3 podklasy")

-- blok wstawiony do spells.xml (spells-xml-block.py warrior) i bez dubli
local xml = assert(io.open("data/spells/spells.xml")):read("a")
local inserted = xml:match("WARRIOR BEGIN[^\n]*\n(.-)<!%-%- === WARRIOR END")
check(inserted ~= nil and inserted:find('spellid="10401"', 1, true) ~= nil, "blok Warriora wstawiony do spells.xml")

-- sztandary z banners.lua zgodne z rozpiska
eq(BANNERS.kinds.war.spellId, PROFESSION_SPELLS.legacySpellIds[602], "War Banner = spellid 210")
eq(BANNERS.kinds.iron.spellId, PROFESSION_SPELLS.legacySpellIds[605], "Iron Banner = spellid 211")
eq(BANNERS.kinds.dread.spellId, PROFESSION_SPELLS.legacySpellIds[608], "Dread Banner = spellid 213")
check(BANNERS.kinds.war.critChance.base == 4 and BANNERS.kinds.war.critChance.perPoint == 1.6
	and BANNERS.kinds.war.critDamage.base == 10 and BANNERS.kinds.war.critDamage.perPoint == 4, "War Banner 4/1.6 i 10/4")
check(BANNERS.kinds.iron.damageTaken.base == 6 and BANNERS.kinds.iron.damageTaken.perPoint == 1.4, "Iron Banner 6/1.4")
check(BANNERS.kinds.dread.slow.base == 10 and BANNERS.kinds.dread.slow.perPoint == 3, "Dread Banner 10/3")
check(BANNERS.duration == 20000 and BANNERS.mana == 40 and BANNERS.cooldown == 30000, "sztandary: 20 s, 40 many, 30 s")
check(BANNERS.kinds.war.spell == WARRIOR.spells[602] and BANNERS.kinds.iron.spell == WARRIOR.spells[605]
	and BANNERS.kinds.dread.spell == WARRIOR.spells[608], "nazwy sztandarow jak w drzewku")

for _, v in ipairs({2, 13, 14, 15}) do
	eq(PROFESSION_SPELLS.byVocation[v] and PROFESSION_SPELLS.byVocation[v].key, "warrior", "wokacja " .. v .. " -> modul warrior")
end

-- skrypty czarow wykonuja sie (aury rejestruja sie w AURAS)
for id, name in pairs(WARRIOR.spells) do
	if not WARRIOR.passives[id] and not WARRIOR.banners[id] then
		local script = block:match('name="' .. name .. '"[^>]-script="([^"]+)"')
		onCastSpell = nil
		local ok, err = pcall(dofile, "data/spells/scripts/" .. script)
		check(ok and type(onCastSpell) == "function", name .. ": skrypt definiuje onCastSpell " .. tostring(err))
	end
end
check(AURAS.definitions["Mountain Stance"] ~= nil and AURAS.definitions["Battle Hymn"] ~= nil, "aury zarejestrowane")

-- ================================================================ punkty i liczby
reset()
local titan = newPlayer(13, 100, 100)
eq(WARRIOR.points(titan, 401), 1, "czar aktywny bez punktow liczy sie jak 1")
eq(WARRIOR.value(titan, 401, "damage"), 125, "Heavy Slam 1 pkt: 125%")
eq(WARRIOR.points(titan, 405), 0, "pasyw bez punktow = 0")
eq(WARRIOR.value(titan, 411, "impact"), 0, "pasyw bez punktow nic nie daje")
setPoints(titan, 401, 10)
eq(WARRIOR.value(titan, 401, "damage"), 170, "Heavy Slam 10 pkt: 170%")
setPoints(titan, 401, 1)
local minimum, maximum = WARRIOR.damage(titan, 125)
check(minimum == -125 and maximum == -250, "125% z broni 100-200")
eq(WARRIOR.value(titan, 508, "interval"), 4.8, "Battle Hymn 1 pkt: co 4.8 s")

-- ================================================================ Masa
eq(WARRIOR.mass(titan), 0, "Masa bazowo 0")
setPoints(titan, 405, 1)
setPoints(titan, 411, 1)
eq(WARRIOR.mass(titan), 2, "Bedrock + Weight of the World = 2")
WARRIOR.setBuff(titan, 402, 12000)
AURAS.active[titan.id] = {["Mountain Stance"] = {}}
WARRIOR.setBuff(titan, 412, 10000)
eq(WARRIOR.mass(titan), 7, "+ Titanic Hide 1 + Mountain Stance 2 + Wrath 2 = 7")
reset()

-- ================================================================ odrzut i Zderzenia
titan = newPlayer(13, 100, 100)
local m1 = newMonster(101, 100)
WARRIOR.heavySlam(titan, m1)
check(at(m1, 102, 100), "pierwszy krok odrzutu od razu")
run(200)
check(at(m1, 103, 100), "Heavy Slam: 2 kratki (Masa 0)")
eq(#hitsOn(m1), 1, "bez przeszkody bez Zderzenia")
check(hitsOn(m1)[1].blockArmor == true, "cios bronia liczy armor celu")

reset()
titan = newPlayer(13, 100, 100)
m1 = newMonster(101, 100)
walls[key(102, 100, 7)] = true
WARRIOR.heavySlam(titan, m1)
run(500)
check(at(m1, 101, 100), "sciana tuz za celem - nie leci")
local impact = hitsOn(m1)[2]
-- 44% * (1 + 25% * 2 niewykorzystane) = 66% z broni 100-200
check(impact and impact.min == -66 and impact.max == -132, "Zderzenie 44% +50% za 2 kratki = 66%")

reset()
titan = newPlayer(13, 100, 100)
local heavy = newMonster(101, 100, {heavy = true})
WARRIOR.heavySlam(titan, heavy)
run(500)
check(at(heavy, 102, 100), "ciezki (nie-pushable) leci 1 kratke krocej")

reset()
titan = newPlayer(13, 100, 100)
local boss = newMonster(101, 100, {boss = true})
WARRIOR.heavySlam(titan, boss)
run(500)
check(at(boss, 101, 100), "boss nie rusza sie")
impact = hitsOn(boss)[2]
check(impact and impact.min == -66, "boss od razu dostaje Zderzenie z premia za wszystkie kratki")
setPoints(titan, 411, 1)
WARRIOR.heavySlam(titan, boss)
run(500)
check(at(boss, 102, 100), "Weight of the World: boss leci 1 kratke")

-- Kregle
reset()
titan = newPlayer(13, 100, 100)
m1 = newMonster(101, 100)
local m2 = newMonster(103, 100)
WARRIOR.heavySlam(titan, m1)
run(500)
check(at(m1, 102, 100), "lecacy zatrzymal sie na drugim wrogu")
impact = hitsOn(m1)[2]
check(impact and impact.min == -55, "Zderzenie: 44% +25% za 1 kratke = 55%")
local chain = hitsOn(m2)[1]
check(chain and chain.min == math.floor(-100 * 27.5 / 100), "trafiony w lancuchu dostaje polowe (27.5%)")
check(at(m2, 104, 100), "Kregle: trafiony leci 1 kratke dalej")

-- limit ogniw: 5 wrogow w rzedzie, 3 ogniwa
reset()
titan = newPlayer(13, 100, 100)
m1 = newMonster(101, 100)
local row = {}
for i = 1, 5 do row[i] = newMonster(102 + i, 100) end
walls[key(109, 100, 7)] = true
WARRIOR.heavySlam(titan, m1)
run(2000)
check(at(row[1], 103, 100) and at(row[2], 104, 100) and at(row[3], 105, 100), "trzy ogniwa: kazdy wbity w nastepnego zostaje")
eq(#hitsOn(row[3]), 2, "trzeci: polowa jako 3. ogniwo i wlasne Zderzenie")
eq(#hitsOn(row[4]), 0, "czwarty juz nie (limit 3 ogniw)")

-- Masa wydluza odrzut, najwyzej 6
reset()
titan = newPlayer(13, 100, 100)
setPoints(titan, 405, 1)
m1 = newMonster(101, 100)
WARRIOR.heavySlam(titan, m1)
run(1000)
check(at(m1, 104, 100), "Bedrock (+1 Masy): 3 kratki")
WARRIOR.setBuff(titan, 412, 20000)
WARRIOR.setBuff(titan, 402, 12000)
setPoints(titan, 411, 1)
AURAS.active[titan.id] = {["Mountain Stance"] = {}}
local far = newMonster(100, 101)
WARRIOR.heavySlam(titan, far)
run(2000)
check(at(far, 100, 107), "Masa 7 + 2 kratki = najwyzej 6")
AURAS.active[titan.id] = nil

-- premia Zderzen i Bedrock
reset()
titan = newPlayer(13, 100, 100)
titan.health = 500000
setPoints(titan, 411, 10)
setPoints(titan, 405, 10)
near(WARRIOR.impactPercent(titan, 40, 0), 60, "Weight of the World 10 pkt: Zderzenia +50%")
WARRIOR.setBuff(titan, 412, 10000)
near(WARRIOR.impactPercent(titan, 40, 0), 40 * 1.72, "+ Wrath 1 pkt (+22%): premie sumuja sie do +72%")
eq(WARRIOR.bedrockHeal(titan), true, "Bedrock leczy przy Zderzeniu")
eq(titan.health, 500000 + 30000, "3% z 1 000 000 maks. zycia")
eq(WARRIOR.bedrockHeal(titan), false, "najwyzej raz na sekunde")
clock = clock + 1000
eq(WARRIOR.bedrockHeal(titan), true, "po sekundzie znowu")

-- PZ i gracze
reset()
titan = newPlayer(13, 100, 100)
m1 = newMonster(101, 100)
pz[key(102, 100, 7)] = true
WARRIOR.heavySlam(titan, m1)
run(500)
check(at(m1, 101, 100), "strefa PZ zatrzymuje lot")
local other = newPlayer(2, 99, 100)
eq(WARRIOR.knockback(titan, other, -1, 0, 2, 40), false, "gracze nie lataja (PvP)")

-- glaz z Boulder Toss
reset()
titan = newPlayer(13, 100, 100)
check(TOTEMS.place(titan, WARRIOR.boulder.kind, Position(103, 100, 7)) ~= nil, "glaz postawiony")
local neighbour = newMonster(104, 101)
m1 = newMonster(101, 100)
WARRIOR.heavySlam(titan, m1)
run(500)
eq(TOTEMS.count(titan, WARRIOR.boulder.kind), 0, "wrog wbity w glaz rozbija go")
check(#hitsOn(neighbour) == 1, "odlamki glazu ranią wrogow obok")
check(at(m1, 102, 100), "lecacy zatrzymal sie na glazie")

-- Boulder Toss przez celownik: koszt przy skutku, glaz na kratce
reset()
titan = newPlayer(13, 100, 100)
m1 = newMonster(104, 100)
local nearby = newMonster(104, 101)
check(WARRIOR.aim(titan, 404, WARRIOR.boulderToss), "Boulder Toss prosi o kratke")
eq(titan.mana, 1000, "przed kliknieciem nic nie kosztuje")
GROUND_FX.pendingAim[titan.id].callback(titan, Position(104, 100, 7))
eq(titan.mana, 975, "25 many przy skutku")
check(titan:condition(10404, CONDITION_SPELLCOOLDOWN) ~= nil, "cooldown 6 s przy skutku")
check(at(m1, 105, 100), "wrog ze srodka odlatuje")
eq(#hitsOn(nearby), 1, "3x3: sasiad trafiony")
eq(TOTEMS.count(titan, WARRIOR.boulder.kind), 1, "glaz stoi")
GROUND_FX.pendingAim[titan.id] = nil
WARRIOR.aim(titan, 404, WARRIOR.boulderToss)
GROUND_FX.pendingAim[titan.id].callback(titan, Position(110, 100, 7))
eq(titan.cancels[#titan.cancels], "That spot is too far away.", "dalej niz 6 kratek - odmowa")

-- Wrecking Blow taranuje
reset()
titan = newPlayer(13, 100, 100)
m1 = newMonster(101, 100)
m2 = newMonster(103, 100)
WARRIOR.wreckingBlow(titan, m1)
run(1000)
check(at(m1, 105, 100), "Wrecking Blow: cel leci 4 kratki mimo wroga na drodze")
check(m2.pos.x == 103 and m2.pos.y ~= 100, "taranowany odskoczyl w bok")
eq(#hitsOn(m2), 1, "taranowany dostal cios")

-- Repelling Stomp, Upheaval, Avalanche
reset()
titan = newPlayer(13, 100, 100)
local around = {newMonster(99, 99), newMonster(101, 101), newMonster(100, 99)}
WARRIOR.repellingStomp(titan)
run(500)
check(at(around[1], 98, 98) and at(around[2], 102, 102) and at(around[3], 100, 98), "Repelling Stomp: wszyscy 1 kratke od Titana")
eq(#WARRIOR.cone(Position(100, 100, 7), 1, 0), 7, "stozek Upheaval: 1 + 3 + 3 kratki")
reset()
titan = newPlayer(13, 100, 100)
titan.direction = DIRECTION_SOUTH
local lane = newMonster(100, 102)
local side = newMonster(101, 103)
WARRIOR.avalanche(titan)
run(2000)
eq(#hitsOn(lane), 1, "Avalanche: glaz srodkowy trafia")
check(at(lane, 100, 106), "i pcha wroga do konca drogi (6 kratek)")
check(at(side, 101, 106), "boczny glaz tez")

-- Giant's Grip
reset()
titan = newPlayer(13, 100, 100)
m1 = newMonster(101, 100)
check(WARRIOR.giantsGrip(titan, Position(105, 100, 7)), "Giant's Grip")
check(at(m1, 105, 100), "rzut na wskazana kratke")
local landing = hitsOn(m1)[1]
check(landing and landing.min == -115, "ladowanie = Zderzenie 115%")
reset()
titan = newPlayer(13, 100, 100)
eq(WARRIOR.giantsGrip(titan, Position(105, 100, 7)), false, "bez wroga obok - nic")
heavy = newMonster(99, 100, {heavy = true})
WARRIOR.giantsGrip(titan, Position(95, 100, 7))
check(at(heavy, 97, 100), "ciezki leci 2 kratki krocej")

-- Titanic Hide, Mountain Stance, Wrath
reset()
titan = newPlayer(13, 100, 100)
WARRIOR.titanicHide(titan)
local hide = titan:condition(10402, CONDITION_ATTRIBUTES)
check(hide and hide.params[CONDITION_PARAM_STAT_MAXHITPOINTSPERCENT] == 111 and hide.params[CONDITION_PARAM_TICKS] == 12000, "Titanic Hide: +11% zycia na 12 s")
m1 = newMonster(101, 100)
WARRIOR.onTakeDamage(titan, m1, 10, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE)
run(500)
check(at(m1, 103, 100), "wrog bijacy wrecz odlatuje (1 + Masa 1)")
m1.pos = {x = 101, y = 100, z = 7}
WARRIOR.onTakeDamage(titan, m1, 10, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE)
run(500)
check(at(m1, 101, 100), "ten sam wrog najwyzej raz na 3 s")
WARRIOR.onTakeDamage(titan, m1, 10, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_SPELL)
run(3000)
check(at(m1, 101, 100), "czar potwora nie odpycha (tylko wrecz)")

reset()
titan = newPlayer(13, 100, 100)
setPoints(titan, 408, 1)
eq(AURAS.toggle(titan, "Mountain Stance"), true, "Mountain Stance wlaczona")
local reserve = titan:condition(40408, CONDITION_ATTRIBUTES)
check(reserve and reserve.params[CONDITION_PARAM_STAT_MAXMANAPOINTSPERCENT] == 80, "rezerwacja 20% many")
eq(titan.speed, 150, "25% wolniej")
m1 = newMonster(99, 100)
run(1100)
check(m1.pos.x < 99, "co sekunde odpycha sasiadow")
AURAS.toggle(titan, "Mountain Stance")
eq(titan.speed, 200, "zgaszenie oddaje szybkosc")
check(titan:condition(40408, CONDITION_ATTRIBUTES) == nil, "zgaszenie zwalnia mane")

reset()
titan = newPlayer(13, 100, 100)
WARRIOR.wrath(titan)
m1 = newMonster(101, 100)
local p = WARRIOR.onDealDamage(titan, m1, 100, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE)
eq(p, 100, "Wrath nie zmienia obrazen ciosu")
run(1000)
check(at(m1, 104, 100), "Wrath: cios wrecz odrzuca o 1 + Masa 2")

-- ================================================================ Warbringer: Jade
reset()
local wb = newPlayer(14, 100, 100)
eq(WARRIOR.addJade(wb, 3), 3, "Jade +3")
eq(WARRIOR.addJade(wb, 10), 5, "Jade najwyzej 5")
AURAS.active[wb.id] = {["Battle Hymn"] = {}}
eq(WARRIOR.addJade(wb, 10), 7, "z Battle Hymn najwyzej 7")
AURAS.active[wb.id] = nil
eq(WARRIOR.jadeOf(wb), 5, "bez Battle Hymn znow 5")
clock = clock + 5999
eq(WARRIOR.jadeOf(wb), 5, "6 s bez zaniku")
clock = clock + 1
eq(WARRIOR.jadeOf(wb), 4, "po 6 s gasnie pierwszy stos")
clock = clock + 2000
eq(WARRIOR.jadeOf(wb), 3, "potem 1 co 2 s")
WARRIOR.setJade(wb, 2)
wb.armourPercent = 20
near(WARRIOR.armourFactor(wb, COMBAT_PHYSICALDAMAGE, ORIGIN_MELEE), (100 - 22) / 80, "2 Jade = armor +10%")
near(WARRIOR.armourFactor(wb, COMBAT_PHYSICALDAMAGE, ORIGIN_SPELL), 1, "czary omijaja armor - Jade tez")
near(WARRIOR.armourFactor(wb, COMBAT_FIREDAMAGE, ORIGIN_MELEE), 1, "tylko fizyczne")

-- pekanie
local foe = newMonster(101, 100)
local p1 = WARRIOR.onTakeDamage(wb, foe, 49999, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_SPELL)
eq(WARRIOR.jadeOf(wb), 2, "trafienie < 5% maks. zycia nie zbija Jade")
WARRIOR.onTakeDamage(wb, foe, 50000, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_SPELL)
eq(WARRIOR.jadeOf(wb), 1, "trafienie >= 5% zbija stos")
run(100)
eq(#hitsOn(foe), 2, "stos peka w 2 odlamki")
WARRIOR.onTakeDamage(wb, foe, 50000, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_SPELL)
eq(WARRIOR.jadeOf(wb), 1, "najwyzej raz na sekunde")
clock = clock + 1000
WARRIOR.onTakeDamage(wb, foe, 50000, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_SPELL)
eq(WARRIOR.jadeOf(wb), 0, "po sekundzie znow")

-- ================================================================ Warbringer: Exert
reset()
wb = newPlayer(14, 100, 100)
foe = newMonster(101, 100)
local behind = newMonster(102, 102)
WARRIOR.warCry(wb)
eq(#hitsOn(foe), 1, "War Cry rani wrogow w 2 kratkach")
eq(#hitsOn(behind), 1, "War Cry: 5x5")
eq(WARRIOR.exertsOf(wb), 2, "War Cry 1 pkt: 2 wzmocnienia")
p = WARRIOR.onDealDamage(wb, foe, 100, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_SPELL)
eq(p, 100, "czar nie zuzywa wzmocnienia")
p = WARRIOR.onDealDamage(wb, foe, 100, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE)
near(p, 122, "wzmocniony cios +22%")
WARRIOR.onDealDamage(wb, foe, 100, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE)
p = WARRIOR.onDealDamage(wb, foe, 100, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE)
eq(p, 100, "trzeci cios juz zwykly")
setPoints(wb, 501, 10)
WARRIOR.warCry(wb)
eq(WARRIOR.exertsOf(wb), 4, "War Cry 10 pkt: 4 wzmocnienia")
clock = clock + 8001
eq(WARRIOR.exertsOf(wb), 0, "wzmocnienia gasna po 8 s")

-- okrzyki sie skladaja: War Cry + Warbringer's Call = premia i echo
reset()
wb = newPlayer(14, 100, 100)
foe = newMonster(101, 100)
WARRIOR.addExert(wb, 501, 2, {damage = 22})
WARRIOR.warbringersCall(wb)
p = WARRIOR.onDealDamage(wb, foe, 100, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE)
near(p, 122, "War Cry + Call: premia War Cry")
hits = {}
run(10)
eq(#hitsOn(foe), 0, "echo nie od razu")
run(500)
local echo = hitsOn(foe)[1]
check(echo and echo.min == -67, "echo po 0,5 s: 55% z 122")
setPoints(wb, 510, 10)
WARRIOR.warbringersCall(wb)
hits = {}
WARRIOR.onDealDamage(wb, foe, 100, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE)
run(1100)
eq(#hitsOn(foe), 2, "Call 10 pkt: dwa echa")

-- Bellow: fala przez cel
reset()
wb = newPlayer(14, 100, 100)
foe = newMonster(101, 100)
behind = newMonster(103, 100)
WARRIOR.bellow(wb)
WARRIOR.onDealDamage(wb, foe, 100, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE)
run(10)
local wave = hitsOn(behind)[1]
check(wave and wave.min == -44, "Bellow: fala 44% ciosu 2 kratki za celem")

-- Deafening Shout: cisza i Jade z ciosu
reset()
wb = newPlayer(14, 100, 100)
foe = newMonster(102, 100)
WARRIOR.deafeningShout(wb)
check(WARRIOR.isDeaf(foe), "wrogowie w 3 kratkach ogluszeni")
p1 = WARRIOR.onTakeDamage(wb, foe, 500, COMBAT_FIREDAMAGE, 0, COMBAT_NONE, ORIGIN_SPELL)
eq(p1, 0, "ogluszony potwor nie trafia czarem")
p1 = WARRIOR.onTakeDamage(wb, foe, 500, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE)
eq(p1, 500, "zwykly atak dziala")
clock = clock + 2201
check(not WARRIOR.isDeaf(foe), "cisza 2.2 s przy 1 pkt")
WARRIOR.onDealDamage(wb, foe, 100, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE)
run(10)
eq(WARRIOR.jadeOf(wb), 1, "wzmocniony cios Deafening Shout daje Jade")
check(WARRIOR.isDeaf(foe), "i znow ogluszy cel")

-- Shattering Cry
reset()
wb = newPlayer(14, 100, 100)
eq(WARRIOR.shatteringCry(wb), false, "bez Jade nic (bez kosztu)")
foe = newMonster(103, 100)
WARRIOR.setJade(wb, 4)
check(WARRIOR.shatteringCry(wb), "Shattering Cry")
eq(WARRIOR.jadeOf(wb), 0, "caly Jade zuzyty")
eq(#hitsOn(foe), 12, "4 Jade = 12 odlamkow")
eq(WARRIOR.exertsOf(wb), 2, "1 wzmocnienie za 2 Jade")

-- Defiant Roar
reset()
wb = newPlayer(14, 100, 100)
foe = newMonster(101, 100)
local bystander = newMonster(100, 102)
WARRIOR.defiantRoar(wb)
eq(WARRIOR.exertsOf(wb), 2, "Defiant Roar: 2 wzmocnienia")
WARRIOR.setJade(wb, 3)
WARRIOR.onTakeDamage(wb, foe, 60000, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_SPELL)
eq(WARRIOR.exertsOf(wb), 3, "pekniecie daje kolejne wzmocnienie")
run(100)
eq(#hitsOn(foe), 2, "odlamki leca w atakujacego")
eq(#hitsOn(bystander), 0, "nie w przypadkowych")
check(hitsOn(foe)[1].min == math.floor(-100 * 30 * 1.11 / 100), "odlamki +11%")

-- Herald of War
reset()
wb = newPlayer(14, 100, 100)
foe = newMonster(103, 100)
WARRIOR.herald(wb)
eq(WARRIOR.jadeOf(wb), 5, "Herald: Jade pelny")
eq(#hitsOn(foe), 1, "Herald: obrazenia w 4 kratkach")
run(2100)
eq(#hitsOn(foe), 3, "echo okrzyku po 1 i 2 s")
hits = {}
p = WARRIOR.onDealDamage(wb, foe, 100, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE)
near(p, 122, "Herald: kazdy cios wzmocniony (premia War Cry)")
run(600)
eq(#hitsOn(foe), 1, "i ma echo")

-- Battle Hymn
reset()
wb = newPlayer(14, 100, 100)
setPoints(wb, 508, 1)
AURAS.toggle(wb, "Battle Hymn")
check(wb:condition(40508, CONDITION_ATTRIBUTES) ~= nil, "Battle Hymn rezerwuje mane")
run(4700)
eq(WARRIOR.jadeOf(wb), 0, "przed 4.8 s nic")
run(1000)
eq(WARRIOR.jadeOf(wb), 1, "po 4.8 s 1 Jade")
eq(WARRIOR.exertsOf(wb), 1, "i 1 wzmocnienie")
eq(WARRIOR.jadeMax(wb), 7, "maks. Jade +2")
AURAS.toggle(wb, "Battle Hymn")
check(wb:condition(40508, CONDITION_ATTRIBUTES) == nil, "zgaszenie zwalnia mane")

-- Booming Voice
reset()
wb = newPlayer(14, 100, 100)
setPoints(wb, 511, 10)
local far3 = newMonster(103, 100)
local enemies = {far3, newMonster(101, 101), newMonster(99, 99), newMonster(100, 98)}
WARRIOR.warCry(wb)
eq(#hitsOn(far3), 1, "Booming Voice: okrzyk +1 kratka")
eq(WARRIOR.jadeOf(wb), 3, "Jade za trafionych, najwyzej 3")
eq(WARRIOR.cryCooldownMs(wb, 501), 4200, "cooldown -30%")
run(20)
local cd = wb:condition(10501, CONDITION_SPELLCOOLDOWN)
check(cd and cd.params[CONDITION_PARAM_TICKS] == 4200, "cooldown okrzyku podmieniony")

-- ================================================================ Warbringer: totemy
reset()
wb = newPlayer(14, 100, 100)
foe = newMonster(104, 100)
check(WARRIOR.aim(wb, 502, function(c, pos) return WARRIOR.placeTotem(c, 502, pos) end), "Jade Totem: celownik")
GROUND_FX.pendingAim[wb.id].callback(wb, Position(103, 100, 7))
eq(TOTEMS.count(wb, "warbringer"), 1, "totem stoi")
eq(wb.mana, 980, "20 many przy postawieniu")
local entry = TOTEMS.list(wb, "warbringer")[1]
local totem = Creature(entry.cid)
eq(totem.maxHealth, 220000, "zycie totemu 22% wlasciciela")
eq(foe.selected, totem.id, "potwory w 3 kratkach biora totem za cel")
check(totem.events.WarriorTotemDeath, "zdarzenie smierci na totemie")
totem.health = totem.health - 100
run(1000)
eq(WARRIOR.jadeOf(wb), 1, "trafienie w totem daje Jade")
run(1000)
eq(WARRIOR.jadeOf(wb), 1, "bez trafien bez Jade")
WARRIOR.onTotemDeath(totem)
eq(WARRIOR.jadeOf(wb), 3, "zniszczony totem: +2 Jade")
eq(WARRIOR.totemLimit(wb), 1, "jeden totem naraz")
TOTEMS.place(wb, WARRIOR.totems.jade.kind, Position(98, 100, 7))
eq(TOTEMS.count(wb, "warbringer"), 1, "nowy zastepuje stary")
setPoints(wb, 505, 1)
eq(WARRIOR.totemLimit(wb), 2, "Totem Ward: 2 totemy")
setPoints(wb, 505, 10)
eq(WARRIOR.totemLimit(wb), 3, "Totem Ward 10 pkt: 3 totemy")
near(WARRIOR.totemLifeFactor(wb), 2, "Totem Ward 10 pkt: +100% zycia totemow")

-- okrzyk z totemu (Totem Ward): prowokacja bez obrazen
local farFoe = newMonster(96, 100)
local t2 = TOTEMS.list(wb, "warbringer")[1]
hits = {}
farFoe.selected = nil
WARRIOR.warCry(wb)
eq(farFoe.selected, t2.cid, "Totem Ward: okrzyk z totemu prowokuje")
eq(#hitsOn(farFoe), 0, "ale nie rani")

-- Earthbound Totem i Jade Crust
reset()
wb = newPlayer(14, 100, 100)
foe = newMonster(101, 100)
local side1 = newMonster(102, 101)
WARRIOR.placeTotem(wb, 507, Position(103, 100, 7))
check(WARRIOR.state.crust[foe.id] ~= nil, "Earthbound Totem nakada Jade Crust w 3 kratkach")
eq(Creature(TOTEMS.list(wb, "warbringer")[1].cid).maxHealth, 400000, "40% zycia wlasciciela")
hits = {}
WARRIOR.addExert(wb, 501, 1, {damage = 22})
WARRIOR.onDealDamage(wb, foe, 100, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE)
run(10)
eq(#hitsOn(side1), 1, "wzmocniony cios rozbija skorupe: odlamki w sasiadow")
eq(WARRIOR.jadeOf(wb), 1, "i +1 Jade")
check(WARRIOR.state.crust[foe.id] == nil, "skorupa zuzyta")

-- ================================================================ Warlord
reset()
local lord = newPlayer(15, 100, 100)
setPoints(lord, 602, 1)
eq(WARRIOR.formationCount(lord), 0, "sam, bez sztandarow: szyk 0")
check(BANNERS.cast(lord, "war"), "War Banner (banners.lua)")
GROUND_FX.pendingAim[lord.id].callback(lord, Position(101, 100, 7))
local war = BANNERS.active[lord.id .. ":War Banner"]
check(war ~= nil, "sztandar stoi")
eq(WARRIOR.formationCount(lord), 1, "stoi w strefie swojego sztandaru: szyk 1")
lord.pos = {x = 110, y = 100, z = 7}
eq(WARRIOR.formationCount(lord), 0, "poza strefa sztandar sie nie liczy")
lord.pos = {x = 100, y = 100, z = 7}
local ally = newPlayer(9, 101, 101)
local party = {getLeader = function() return lord end, getMembers = function() return {ally} end}
lord.party, ally.party = party, party
eq(WARRIOR.formationCount(lord), 2, "+ czlonek druzyny w 2 kratkach")
for i = 1, 4 do
	local extra = newPlayer(9, 99, 99 + i % 3)
	extra.party = party
	local members = party.getMembers()
	party.getMembers = function() local l = {table.unpack(members)}; l[#l + 1] = extra; return l end
end
eq(WARRIOR.formationCount(lord), 4, "szyk najwyzej 4")
setPoints(lord, 611, 1)
eq(WARRIOR.formationCount(lord), 5, "Standard Bearer: +1")

-- Command Strike
reset()
lord = newPlayer(15, 100, 100)
foe = newMonster(101, 100)
WARRIOR.commandStrike(lord, foe)
check(hitsOn(foe)[1].min == -115, "Command Strike sam: 115%")
ally = newPlayer(2, 99, 100)
party = {getLeader = function() return lord end, getMembers = function() return {ally} end}
lord.party, ally.party = party, party
hits = {}
WARRIOR.commandStrike(lord, foe)
check(hitsOn(foe)[1].min == math.floor(-100 * 120.5 / 100), "z 1 zolnierzem: 115 + 5.5%")

-- Shield Wall
lord.armourPercent, ally.armourPercent = 20, 20
WARRIOR.shieldWall(lord)
eq(WARRIOR.shieldWallPercent(lord), 11, "Shield Wall: 5.5% za zolnierza (z rzucajacym): 11%")
eq(WARRIOR.shieldWallPercent(ally), 11, "dla calego oddzialu")
near(WARRIOR.armourFactor(ally, COMBAT_PHYSICALDAMAGE, ORIGIN_MELEE), (100 - 22.2) / 80, "armor Warriora z druzyny +11%")
WARRIOR.tacticalRetreat(lord)
eq(WARRIOR.shieldWallPercent(lord), 0, "nowy rozkaz konczy poprzedni")
clock = clock + 8001

-- Tactical Retreat
reset()
lord = newPlayer(15, 100, 100)
foe = newMonster(101, 100)
WARRIOR.tacticalRetreat(lord)
local haste = lord:condition(10609, CONDITION_HASTE)
check(haste and haste.params[CONDITION_PARAM_SPEED] == 44 and haste.params[CONDITION_PARAM_TICKS] == 4000, "Tactical Retreat: +22% szybkosci na 4 s")
p = WARRIOR.onDealDamage(lord, foe, 100, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE)
eq(p, 100, "w trakcie odwrotu bez kontry")
clock = clock + 4000
p = WARRIOR.onDealDamage(lord, foe, 100, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE)
near(p, 133, "po rozkazie pierwszy cios +33%")
p = WARRIOR.onDealDamage(lord, foe, 100, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE)
eq(p, 100, "tylko jeden")

-- Flank Attack
reset()
lord = newPlayer(15, 100, 100)
foe = newMonster(101, 100)
check(not WARRIOR.isPincer(lord, foe), "sam - bez kleszczy")
ally = newPlayer(2, 102, 100)
party = {getLeader = function() return lord end, getMembers = function() return {ally} end}
lord.party, ally.party = party, party
check(WARRIOR.isPincer(lord, foe), "sojusznik za celem - kleszcze")
ally.pos = {x = 100, y = 101, z = 7}
check(not WARRIOR.isPincer(lord, foe), "sojusznik z tej samej strony - bez kleszczy")
ally.pos = {x = 102, y = 100, z = 7}
WARRIOR.flankAttack(lord, foe)
check(hitsOn(foe)[1].min == math.floor(-100 * 110 * 1.33 / 100), "Flank Attack: 110% * 1.33")

-- Battle Orders: sztandary ida z oddzialem
reset()
lord = newPlayer(15, 100, 100)
setPoints(lord, 602, 1)
BANNERS.cast(lord, "war")
GROUND_FX.pendingAim[lord.id].callback(lord, Position(103, 100, 7))
lord.pos = {x = 120, y = 100, z = 7}
eq(WARRIOR.formationCount(lord), 0, "daleko od sztandaru")
WARRIOR.battleOrders(lord)
eq(WARRIOR.formationCount(lord), 1, "Battle Orders: sztandar liczy sie w szyku wszedzie")
local crit = lord:condition(BANNERS.kinds.war.subId, CONDITION_ATTRIBUTES)
check(crit and crit.params[CONDITION_PARAM_SPECIALSKILL_CRITICALHITCHANCE] == math.floor(5.6 * 0.55 * 100),
	"War Banner z sila 55%")
run(7000)
eq(WARRIOR.formationCount(lord), 0, "po 6.5 s koniec")

-- Phalanx
reset()
lord = newPlayer(15, 100, 100)
foe = newMonster(102, 100)
ally = newPlayer(2, 100, 102)
local foe2 = newMonster(100, 103)
party = {getLeader = function() return lord end, getMembers = function() return {ally} end}
lord.party, ally.party = party, party
WARRIOR.phalanx(lord)
eq(#hitsOn(foe), 1, "Phalanx: Warlord pcha najblizszego")
eq(#hitsOn(foe2), 1, "zolnierz szyku tez")

-- Standard Bearer i Warlord's Charge
reset()
lord = newPlayer(15, 100, 100)
setPoints(lord, 602, 1)
setPoints(lord, 611, 10)
BANNERS.cast(lord, "war")
GROUND_FX.pendingAim[lord.id].callback(lord, Position(101, 100, 7))
war = BANNERS.active[lord.id .. ":War Banner"]
eq(war.endsAt - clock, 30000, "Standard Bearer 10 pkt: sztandar 30 s")
eq(lord.mana, 1000 - 40 + 12, "i 30% many wraca")
foe = newMonster(103, 100)
clock = clock + 10000
WARRIOR.charge(lord, Position(105, 100, 7))
check(war.x == 105 and war.y == 100, "Warlord's Charge: sztandar przeniesiony")
check(Tile(Position(105, 100, 7)):getItemById(BANNERS.kinds.war.item) ~= nil and Tile(Position(101, 100, 7)):getItemById(BANNERS.kinds.war.item) == nil,
	"choragiew na nowej kratce")
eq(war.endsAt - clock, 25500, "pozostale 20 s + 5.5 s")
eq(#hitsOn(foe), 1, "wrog na drodze trafiony")
check(WARRIOR.inZone(war.tiles, Position(107, 100, 7)), "strefa przeniesiona")
local chargeHaste = lord:condition(10610, CONDITION_HASTE)
check(chargeHaste and chargeHaste.params[CONDITION_PARAM_SPEED] == 60, "oddzial +30% szybkosci")

-- Supreme Commander
reset()
lord = newPlayer(15, 100, 100)
setPoints(lord, 602, 1)
setPoints(lord, 608, 1)
foe = newMonster(103, 100)
check(WARRIOR.supremeCommander(lord, Position(101, 100, 7)), "Grand Standard")
eq(WARRIOR.formationCount(lord), WARRIOR.formation.max, "w strefie szyk pelny")
check(lord:condition(BANNERS.kinds.war.subId, CONDITION_ATTRIBUTES) ~= nil, "War Banner dziala w strefie")
check(foe:condition(BANNERS.kinds.dread.subId, CONDITION_PARALYZE) ~= nil, "Dread Banner spowalnia wrogow")
eq(WARRIOR.manaCost(lord, 610), 0, "rozkaz z celownikiem za darmo")
lord.mana = 500
WARRIOR.shieldWall(lord)
lord.mana = lord.mana - 25 -- silnik zdejmuje mane po onCastSpell
run(20)
eq(lord.mana, 500, "rozkaz slowami: mana oddana")
run(11000)
check(WARRIOR.state.grand[lord.id] == nil, "po 11 s Grand Standard znika")
check(Tile(Position(101, 100, 7)):getItemById(WARRIOR.grand.item) == nil, "choragiew zdjeta")

-- ================================================================ pasywy, wejscie skryptem, forget
reset()
titan = newPlayer(13, 100, 100)
setPoints(titan, 405, 5)
PROFESSION_SPELLS.refresh(titan)
local bedrock = titan:condition(10405, CONDITION_ATTRIBUTES)
check(bedrock and bedrock.params[CONDITION_PARAM_STAT_MAXHITPOINTSPERCENT] == 110 and bedrock.params[CONDITION_PARAM_TICKS] == -1,
	"Bedrock 5 pkt: +10% zycia na stale")
setPoints(titan, 405, 0)
PROFESSION_SPELLS.refresh(titan)
check(titan:condition(10405, CONDITION_ATTRIBUTES) == nil, "0 pkt zdejmuje pasyw")

m1 = newMonster(101, 100)
dofile("data/spells/scripts/warrior/heavy_slam.lua")
check(onCastSpell(titan, Variant(m1.id)), "skrypt Heavy Slam rzuca czar")
run(500)
check(at(m1, 103, 100), "skrypt -> odrzut")
dofile("data/spells/scripts/warrior/upheaval.lua")
CASTING.started = {}
check(onCastSpell(titan, Variant(Position(101, 100, 7))), "skrypt Upheaval przez CASTING")
eq(CASTING.started[1] and CASTING.started[1].time, 500, "czas rzucania 0,5 s")

WARRIOR.addJade(titan, 3)
WARRIOR.addExert(titan, 501, 2, {damage = 22})
WARRIOR.forget(titan.id)
eq(WARRIOR.jadeOf(titan), 0, "forget czysci Jade")
eq(WARRIOR.exertsOf(titan), 0, "i wzmocnienia")

os.time = realTime
print(string.format("warrior_spells: %d sprawdzen, %d bledow", checks, failures))
os.exit(failures == 0 and 0 or 1)
