-- Test lib/core/spells_marauder.lua na atrapie silnika: punkty i obrazenia (z Rage i armorem),
-- Endurance (ladunki, wygasanie, redukcja), Rage (przyrost, limit, zanik), Iron Skin (armor
-- wiekszy o X%), Ancestral Ward, Blood Rage (zycie, Rage, gasniecie), Ignite, hak obrazen
-- oraz spojnosc z spells.xml i drzewkiem (nazwy, spellid = 10000 + id, pliki skryptow).
--   cd ~/tfs1098/server && lua5.4 tests/marauder_spells.lua

local clock = 1000000
os.mtime = function() return clock end

COMBAT_NONE, COMBAT_HEALING, COMBAT_PHYSICALDAMAGE, COMBAT_FIREDAMAGE = 0, 1, 2, 3
COMBAT_ENERGYDAMAGE, COMBAT_EARTHDAMAGE, COMBAT_ICEDAMAGE, COMBAT_HOLYDAMAGE = 4, 5, 6, 7
ORIGIN_NONE, ORIGIN_CONDITION, ORIGIN_SPELL, ORIGIN_MELEE, ORIGIN_RANGED = 0, 1, 2, 3, 4
CONDITION_ATTRIBUTES, CONDITION_FIRE, CONDITIONID_DEFAULT = 10, 11, 0
CONDITION_PARAM_SUBID, CONDITION_PARAM_TICKS, CONDITION_PARAM_STAT_MAXMANAPOINTSPERCENT = 1, 2, 3
CONDITION_PARAM_SKILL_FIST, CONDITION_PARAM_OWNER, CONDITION_PARAM_DELAYED = 4, 5, 6
CONST_ME_BLOCKHIT, CONST_ME_HITBYFIRE, CONST_ME_MAGIC_RED = 1, 2, 3
MESSAGE_STATUS_SMALL = 1

function Condition(kind, id)
	return {kind = kind, id = id, params = {}, damages = {},
		setParameter = function(self, k, v) self.params[k] = v end,
		addDamage = function(self, rounds, time, value) self.damages[#self.damages + 1] = {rounds, time, value} end}
end

local effects = {}
local function position()
	return {sendMagicEffect = function(_, e) effects[#effects + 1] = e end}
end

local function newPlayer(id, vocationId)
	local p = {id = id, health = 1000, maxHealth = 1000, conditions = {}, messages = {}, vocation = vocationId,
		points = {}, armour = 0, armourPercent = 0, attackInterval = 2000}
	p.getId = function() return id end
	p.getPlayer = function() return p end
	p.getVocation = function() return {getId = function() return p.vocation end} end
	p.getHealth = function() return p.health end
	p.getMaxHealth = function() return p.maxHealth end
	p.addHealth = function(_, v) p.health = math.max(0, math.min(p.maxHealth, p.health + v)) end
	p.getPosition = position
	p.sendTextMessage = function(_, _, text) p.messages[#p.messages + 1] = text end
	p.getArmorValue = function() return p.armour, p.armourPercent end
	p.getAttackSpeedValue = function() return p.attackInterval end
	p.addCondition = function(_, c) p.conditions[c.params[CONDITION_PARAM_SUBID] or c.kind] = c end
	p.removeCondition = function(_, kind, condId, subId)
		if kind ~= CONDITION_ATTRIBUTES then p.conditions[kind] = nil return end
		assert(condId == CONDITIONID_DEFAULT)
		p.conditions[subId] = nil
	end
	return p
end

SPELL_TREE = {maxPoints = 10}
function SPELL_TREE.treesFor(player) return {player} end
function SPELL_TREE.findNode(trees, id) return {id = id} end
function SPELL_TREE.points(player, node) return trees_points and trees_points[node.id] or 0 end

SPELL_DAMAGE = {values = function() return -100, -200 end}

-- Tick gracza (MARAUDER.ensureTicker) - w tym tescie bez wykonywania; pelne scenariusze
-- z tickiem, totemami i skryptami czarow sa w tests/marauder_scripts.lua.
function addEvent() return 0 end
function Player() return nil end

AURAS = {active = {}}
function AURAS.isActive(player, name) return AURAS.active[player:getId() .. name] == true end

dofile("data/lib/core/spells_marauder.lua")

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
	check(math.abs(a - b) < 1e-9, label .. " (jest " .. tostring(a) .. ", ma byc " .. tostring(b) .. ")")
end

local jugg = newPlayer(1, 10)
local berserker = newPlayer(2, 11)
local chieftain = newPlayer(3, 12)
local priest = newPlayer(4, 9)

-- ---------------------------------------------------------------- punkty i obrazenia
eq(MARAUDER.points(jugg, 101), 1, "bez punktow liczy sie 1 punkt")
trees_points = {[101] = 10}
eq(MARAUDER.points(jugg, 101), 10, "punkty z drzewka")
trees_points = {[101] = 15}
eq(MARAUDER.points(jugg, 101), 10, "najwyzej maxPoints")
trees_points = nil
eq(MARAUDER.value(jugg, 101, "damage"), 125, "Crushing Blow 1 pkt: 125%")
local minimum, maximum = MARAUDER.damage(jugg, 101, "physical")
eq(minimum, -125, "obrazenia min: 125% z 100")
eq(maximum, -250, "obrazenia max: 125% z 200")
minimum, maximum = MARAUDER.damage(jugg, 101, "physical", 30)
eq(minimum, -155, "dokladka z armoru odejmowana (wartosci ujemne)")
check(MARAUDER.isMarauder(jugg) and MARAUDER.isMarauder(berserker) and not MARAUDER.isMarauder(priest),
	"Marauder i podklasy tak, Priest nie")

-- ---------------------------------------------------------------- Endurance
eq(MARAUDER.enduranceOf(jugg), 0, "na start bez ladunkow")
MARAUDER.addEndurance(jugg, 1)
MARAUDER.addEndurance(jugg, 1)
eq(MARAUDER.enduranceOf(jugg), 2, "dwa ladunki")
MARAUDER.addEndurance(jugg, 5)
eq(MARAUDER.enduranceOf(jugg), 3, "najwyzej 3 ladunki")
near(MARAUDER.damageFactor(jugg, COMBAT_PHYSICALDAMAGE, ORIGIN_MELEE), 0.88, "3 ladunki: -12% fizycznych")
near(MARAUDER.damageFactor(jugg, COMBAT_FIREDAMAGE, ORIGIN_SPELL), 0.88, "3 ladunki: -12% od ognia")
near(MARAUDER.damageFactor(jugg, COMBAT_HOLYDAMAGE, ORIGIN_SPELL), 1, "swiete obrazenia bez redukcji")
clock = clock + 9000
MARAUDER.addEndurance(jugg, 0)
clock = clock + 9000
eq(MARAUDER.enduranceOf(jugg), 3, "nowy ladunek (nawet 0) odswieza czas wszystkich")
clock = clock + 1001
eq(MARAUDER.enduranceOf(jugg), 0, "po 10 s bez odswiezenia ladunki znikaja")

-- ---------------------------------------------------------------- Rage
eq(MARAUDER.addRage(berserker, 4), 4, "Rage +4")
minimum = MARAUDER.damage(berserker, 301, "physical")
eq(minimum, -120, "Rage 4: 115% * 1.04 z 100 = -119.6 -> w dol -120")
eq(MARAUDER.addRage(berserker, 100), 30, "Rage najwyzej 30")
clock = clock + 4000
eq(MARAUDER.rageOf(berserker), 30, "4 s bez trafienia: jeszcze bez zaniku")
clock = clock + 1
eq(MARAUDER.rageOf(berserker), 29, "po 4 s traci pierwszy punkt")
clock = clock + 1000
eq(MARAUDER.rageOf(berserker), 27, "potem 1 co 0,5 s")
eq(MARAUDER.addRage(berserker, 2), 29, "nowe Rage dolicza do stanu po zaniku")
clock = clock + 4000 + 15000
eq(MARAUDER.rageOf(berserker), 0, "po dlugiej przerwie zero")
eq(MARAUDER.value(berserker, 301, "rage"), 2.2, "Rage Strike 1 pkt: 2.2")
eq(MARAUDER.addRage(berserker, MARAUDER.value(berserker, 301, "rage")), 2, "Rage Strike daje 2 (w dol)")

-- ---------------------------------------------------------------- Iron Skin
jugg.armour, jugg.armourPercent = 2000, 20
near(MARAUDER.damageFactor(jugg, COMBAT_PHYSICALDAMAGE, ORIGIN_MELEE), 1, "bez aury bez zmian")
AURAS.active["1Iron Skin"] = true
-- 1 pkt: +22% armoru -> 20% * 1.22 = 24.4% zamiast 20%
near(MARAUDER.damageFactor(jugg, COMBAT_PHYSICALDAMAGE, ORIGIN_MELEE), (100 - 24.4) / 80, "melee: jak armor +22%")
near(MARAUDER.damageFactor(jugg, COMBAT_PHYSICALDAMAGE, ORIGIN_RANGED), (100 - 24.4) / 80, "dystans tez")
near(MARAUDER.damageFactor(jugg, COMBAT_PHYSICALDAMAGE, ORIGIN_SPELL), 1, "czary fizyczne omijaja armor - Iron Skin tez")
jugg.armourPercent = 70
near(MARAUDER.damageFactor(jugg, COMBAT_PHYSICALDAMAGE, ORIGIN_MELEE), 20 / 30, "limit 80% scinanych obrazen")
jugg.armourPercent = 80
near(MARAUDER.damageFactor(jugg, COMBAT_PHYSICALDAMAGE, ORIGIN_MELEE), 1, "przy limicie nic wiecej")
AURAS.active["1Iron Skin"] = nil
MARAUDER.reserve(jugg, 102)
local reserved = jugg.conditions[10102]
check(reserved and reserved.params[CONDITION_PARAM_STAT_MAXMANAPOINTSPERCENT] == 85 and reserved.params[CONDITION_PARAM_TICKS] == -1,
	"rezerwacja 15% many (85% maks. many, bez zapisu w bazie)")
MARAUDER.unreserve(jugg, 102)
check(jugg.conditions[10102] == nil, "zdjecie rezerwacji")

-- ---------------------------------------------------------------- Ancestral Ward
near(MARAUDER.damageFactor(chieftain, COMBAT_FIREDAMAGE, ORIGIN_SPELL), 1, "bez Ward bez zmian")
MARAUDER.placeWard(chieftain)
near(MARAUDER.damageFactor(chieftain, COMBAT_FIREDAMAGE, ORIGIN_SPELL), 0.88, "Ward 1 pkt: -12% od ognia")
near(MARAUDER.damageFactor(chieftain, COMBAT_ICEDAMAGE, ORIGIN_SPELL), 1, "Ward tylko na ogien")
clock = clock + 12001
near(MARAUDER.damageFactor(chieftain, COMBAT_FIREDAMAGE, ORIGIN_SPELL), 1, "Ward gasnie po 12 s")

-- ---------------------------------------------------------------- Blood Rage
eq(MARAUDER.attackSpeedPoints(berserker, 6), 12, "+6% szybkosci przy 2000 ms = 12 punktow po 10 ms")
MARAUDER.bloodRageStart(berserker)
local speed = berserker.conditions[10302]
check(speed and speed.params[CONDITION_PARAM_SKILL_FIST] == 12 and speed.params[CONDITION_PARAM_TICKS] == -1,
	"aura daje punkty szybkosci ataku w slocie 0")
local rageBefore = MARAUDER.rageOf(berserker)
check(MARAUDER.bloodRageTick(berserker) == true, "tick przy pelnym zyciu trwa")
eq(berserker.health, 995, "tick kosztuje 0,5% maks. zycia")
eq(MARAUDER.rageOf(berserker), rageBefore + 1, "tick daje 1 Rage")
berserker.health = 199
check(MARAUDER.bloodRageTick(berserker) == false, "ponizej 20% zycia aura gasnie")
eq(berserker.health, 199, "zgaszona aura nie zabiera zycia")
berserker.health = 3
berserker.maxHealth = 10
check(MARAUDER.bloodRageTick(berserker) == true, "dokladnie 30% przy malym zyciu - trwa")
eq(berserker.health, 2, "zawsze zostaje przynajmniej 1 zycia")
berserker.health, berserker.maxHealth = 1000, 1000
MARAUDER.bloodRageStop(berserker)
check(berserker.conditions[10302] == nil, "zgaszenie zdejmuje szybkosc ataku")

-- ---------------------------------------------------------------- Ignite
local target = {conditions = {}, getPosition = position}
target.addCondition = function(_, c) target.conditions[#target.conditions + 1] = c end
check(MARAUDER.ignite(chieftain, target, 400) == true, "podpalenie nalozone")
local fire = target.conditions[1]
check(fire and fire.kind == CONDITION_FIRE and fire.params[CONDITION_PARAM_OWNER] == 3, "ogien z wlascicielem = rzucajacy")
check(fire and fire.damages[1][1] == 4 and fire.damages[1][2] == 1000 and fire.damages[1][3] == -40,
	"40% z 400 w 4 turach co 1 s = -40 na ture")
check(MARAUDER.ignite(chieftain, target, 5) == false, "za slabe trafienie nie podpala")

-- ---------------------------------------------------------------- hak obrazen
MARAUDER.addEndurance(jugg, 2)
local p1, t1, s1, t2 = MARAUDER.onHealthChange(jugg, nil, 100, COMBAT_PHYSICALDAMAGE, 50, COMBAT_FIREDAMAGE, ORIGIN_MELEE)
eq(p1, 92, "hak: fizyczne -8% przy 2 ladunkach")
eq(s1, 46, "hak: drugi typ obrazen tez")
check(t1 == COMBAT_PHYSICALDAMAGE and t2 == COMBAT_FIREDAMAGE, "typy bez zmian")
p1 = MARAUDER.onHealthChange(jugg, nil, 100, COMBAT_HEALING, 0, COMBAT_NONE, ORIGIN_NONE)
eq(p1, 100, "leczenie bez zmian")
p1 = MARAUDER.onHealthChange(priest, nil, 100, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE)
eq(p1, 100, "nie-Marauder bez zmian")
p1 = MARAUDER.onHealthChange({getPlayer = function() return nil end}, nil, 100, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE)
eq(p1, 100, "potwor bez zmian")

MARAUDER.forget(1)
eq(MARAUDER.enduranceOf(jugg), 0, "forget czysci ladunki")

-- ---------------------------------------------------------------- spells.xml i drzewko
local xml = assert(io.open("data/spells/spells.xml")):read("a")
dofile("data/lib/core/spelltree.lua")
local seenIds = {}
for id, name in pairs(MARAUDER.spells) do
	local tag = not MARAUDER.passives[id] and xml:match('(<instant[^>]-name="' .. name .. '"[^>]->)')
	check(tag ~= nil or MARAUDER.passives[id], name .. ": wpis w spells.xml (poza pasywami)")
	if tag then
		eq(tonumber(tag:match('spellid="(%d+)"')), 10000 + id, name .. ": spellid = 10000 + id")
		local script = tag:match('script="([^"]+)"')
		check(script and io.open("data/spells/scripts/" .. script) ~= nil, name .. ": plik skryptu istnieje")
		check(tag:match('needlearn="0"') ~= nil, name .. ": needlearn=0 (bramka w PROFESSION_SPELLS.checkCast)")
		check(tag:match('words="' .. name:lower() .. '"') ~= nil, name .. ": slowa = nazwa malymi literami")
	end
	local node = SPELL_TREE.findNode(SPELL_TREE.trees[1], id)
	check(node and node.name == name, name .. ": ta sama nazwa w drzewku (id " .. id .. ")")
end
-- zadne dwa czary w spells.xml nie maja tej samej nazwy ani spellid >= 10000 dwa razy
local names, dupNames = {}, {}
for name in xml:gmatch('<instant[^>]-name="([^"]+)"') do
	local key = name:lower()
	if names[key] then dupNames[#dupNames + 1] = name end
	names[key] = true
end
eq(#dupNames, 0, "unikalne nazwy czarow w spells.xml: " .. table.concat(dupNames, ", "))
for sid in xml:gmatch('spellid="(1%d%d%d%d)"') do
	check(not seenIds[sid], "spellid " .. sid .. " tylko raz")
	seenIds[sid] = true
end

print(string.format("marauder_spells: %d sprawdzen, %d bledow", checks, failures))
os.exit(failures == 0 and 0 or 1)
