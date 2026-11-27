-- Test lib/core/spells_priest.lua na atrapie silnika: punkty, leczenie i Halo, Foresight,
-- Time Ward (raty), Fervor i Retribution (z zanikiem), Blessing (klik w postac, premia,
-- nadmiar z obcego leczenia, przenoszenie, gaszenie), rezerwacja many i wybor rannego sojusznika.
--   cd ~/tfs1098/server && lua5.4 tests/priest_spells.lua
json = dofile("data/lib/compat/json.lua") or json

local clock = 1000000
os.mtime = function() return clock end
local events, eventId = {}, 0
function addEvent(fn, delay, ...)
	eventId = eventId + 1
	events[#events + 1] = {id = eventId, at = clock + delay, fn = fn, args = {...}}
	return eventId
end
function stopEvent(id)
	for i, event in ipairs(events) do
		if event.id == id then
			table.remove(events, i)
			return
		end
	end
end
local function advance(ms)
	local target = clock + ms
	while true do
		table.sort(events, function(a, b) return a.at < b.at end)
		local event = events[1]
		if not event or event.at > target then
			break
		end
		table.remove(events, 1)
		clock = event.at
		event.fn(table.unpack(event.args))
	end
	clock = target
end

COMBAT_HEALING, COMBAT_HOLYDAMAGE, COMBAT_PHYSICALDAMAGE = 1, 2, 3
ORIGIN_NONE, ORIGIN_CONDITION, ORIGIN_SPELL, ORIGIN_MELEE = 0, 1, 2, 3
CONDITION_ATTRIBUTES, CONDITIONID_DEFAULT = 10, 0
CONDITION_PARAM_SUBID, CONDITION_PARAM_TICKS, CONDITION_PARAM_STAT_MAXMANAPOINTSPERCENT = 1, 2, 3
CONST_ME_HOLYAREA, CONST_ME_HOLYDAMAGE, CONST_ME_MAGIC_BLUE, CONST_ME_HITAREA, CONST_ME_POFF = 1, 2, 3, 4, 5
MESSAGE_STATUS_SMALL = 1
TEXT_EFFECTS = {dodge = 3134}

function Condition(kind, id)
	return {kind = kind, id = id, params = {}, setParameter = function(self, key, v) self.params[key] = v end}
end

local positionMeta = {}
positionMeta.__index = positionMeta
local effects = {}
function positionMeta:sendMagicEffect(effect) effects[#effects + 1] = effect end
function Position(x, y, z) return setmetatable({x = x, y = y, z = z}, positionMeta) end

local players = {}
function Player(id) return players[id] end

local creaturesAt = {}
local function key(p) return p.x .. "," .. p.y .. "," .. p.z end
function Tile(position)
	return {getCreatures = function() return creaturesAt[key(position)] or {} end}
end

local function newPlayer(id, name, x, vocationId)
	local p = {id = id, name = name, health = 1000, maxHealth = 1000, x = x, conditions = {}, messages = {},
		vocation = vocationId or 9, party = nil, points = {}}
	p.getId = function() return id end
	p.getName = function() return name end
	p.isPlayer = function() return true end
	p.getPlayer = function() return p end
	p.getHealth = function() return p.health end
	p.getMaxHealth = function() return p.maxHealth end
	p.addHealth = function(_, v) p.health = math.max(0, math.min(p.maxHealth, p.health + v)) end
	p.getPosition = function() return Position(p.x, 100, 7) end
	p.getParty = function() return p.party end
	p.getVocation = function() return {getId = function() return p.vocation end} end
	p.sendTextMessage = function(_, _, text) p.messages[#p.messages + 1] = text end
	p.sendCancelMessage = function(_, text) p.cancel = text end
	p.addCondition = function(_, condition) p.conditions[condition.params[CONDITION_PARAM_SUBID]] = condition end
	p.removeCondition = function(_, kind, condId, subId)
		assert(kind == CONDITION_ATTRIBUTES and condId == CONDITIONID_DEFAULT)
		p.conditions[subId] = nil
	end
	players[id] = p
	return p
end

-- SPELL_TREE: tylko tyle, ile potrzebuje PRIEST.points
SPELL_TREE = {maxPoints = 10}
function SPELL_TREE.treesFor(player) return {player} end
function SPELL_TREE.findNode(trees, id) return {id = id, owner = trees[1]} end
function SPELL_TREE.points(player, node) return player.points[node.id] or 0 end

SPELL_DAMAGE = {values = function() return -100, -200 end}

-- AURAS: wlaczanie/gaszenie z onStart/onStop jak w lib/core/auras.lua
AURAS = {definitions = {}, active = {}}
function AURAS.register(def) AURAS.definitions[def.name] = def end
function AURAS.isActive(player, name) return AURAS.active[player:getId() .. name] == true end
function AURAS.enable(player, name)
	if AURAS.isActive(player, name) then return false end
	AURAS.active[player:getId() .. name] = true
	local def = AURAS.definitions[name]
	if def and def.onStart then def.onStart(player) end
	return true
end
function AURAS.disable(player, name, message)
	if not AURAS.isActive(player, name) then return false end
	AURAS.active[player:getId() .. name] = nil
	if message then player:sendTextMessage(MESSAGE_STATUS_SMALL, message) end
	local def = AURAS.definitions[name]
	if def and def.onStop then def.onStop(player) end
	return true
end
function AURAS.toggle(player, name)
	if AURAS.isActive(player, name) then return AURAS.disable(player, name) end
	return AURAS.enable(player, name)
end

-- celownik: zapamietuje callback, test "klika" kratke
local pendingAim
GROUND_FX = {requestAim = function(player, keyName, size, callback)
	assert(size == 1)
	pendingAim = {player = player, key = keyName, callback = callback}
end}
local function click(x)
	local aim = pendingAim
	pendingAim = nil
	aim.callback(aim.player, Position(x, 100, 7))
end

dofile("data/lib/core/spells_priest.lua")

local checks, failures = 0, 0
local function check(condition, label)
	checks = checks + 1
	if not condition then
		failures = failures + 1
		print("FAIL: " .. label)
	end
end
local function eq(actual, expected, label)
	check(actual == expected, string.format("%s: oczekiwano %s, jest %s", label, tostring(expected), tostring(actual)))
end

local function loadSpell(file)
	-- skrypty czarow rejestruja aury; onCastSpell trafia do zmiennej globalnej
	onCastSpell = nil
	dofile("data/spells/scripts/priest/" .. file)
	return onCastSpell
end

-- atrapa Combat/CASTING na tyle, zeby skrypty sie wczytaly
CALLBACK_PARAM_LEVELMAGICVALUE, COMBAT_PARAM_TYPE, COMBAT_PARAM_EFFECT, COMBAT_PARAM_DISTANCEEFFECT = 1, 2, 3, 4
CONST_ANI_HOLY, CONST_ANI_ENERGYBALL, CONST_ME_PURPLEENERGY = 1, 2, 3
function Combat()
	return {setParameter = function() end, setCallback = function() end, execute = function() return true end}
end
CASTING = {start = function(player, cast, variant, fn) return fn(player, variant) end}

local seraph = newPlayer(1, "Seraph", 100, 34)
local ally = newPlayer(2, "Ally", 102, 21)
local far = newPlayer(3, "Far", 110, 21)
local zealot = newPlayer(4, "Zealot", 100, 36)
local party = {
	getMembers = function() return {ally, far} end,
	getLeader = function() return seraph end,
}
seraph.party, ally.party, far.party = party, party, party
creaturesAt[key(Position(100, 100, 7))] = {seraph}
creaturesAt[key(Position(102, 100, 7))] = {ally}

-- ---------------------------------------------------------------- punkty
eq(PRIEST.points(seraph, 2501), 1, "bez punktow czar liczy sie jak z 1")
seraph.points[2501] = 7
eq(PRIEST.points(seraph, 2501), 7, "punkty z drzewka")
seraph.points[2501] = 15
eq(PRIEST.points(seraph, 2501), 10, "punkty przyciete do 10")
seraph.points[2501] = nil
eq(PRIEST.value(seraph, 2501, "damage"), 105, "Holy Light obr. przy 1 pkt")
seraph.points[2501] = 10
eq(PRIEST.value(seraph, 2501, "damage"), 150, "Holy Light obr. przy 10 pkt")
local minimum, maximum = PRIEST.damage(seraph, 2501, "damage")
eq(minimum, -150, "obrazenia min (ujemne jak SPELL_DAMAGE)")
eq(maximum, -300, "obrazenia max")
seraph.points[2501] = nil

-- ---------------------------------------------------------------- ranny sojusznik
eq(PRIEST.mostInjured(seraph, 5), seraph, "nikt nie ranny -> sam rzucajacy")
ally.health = 600
far.health = 100
eq(PRIEST.mostInjured(seraph, 5), ally, "najbardziej ranny w zasiegu (daleki pominiety)")

-- ---------------------------------------------------------------- leczenie i Halo
ally.health = 900
local healed, overflow = PRIEST.heal(seraph, ally, 300)
eq(healed, 100, "leczenie do pelna")
eq(overflow, 200, "nadmiar")
eq(PRIEST.haloOf(ally), 200, "nadmiar w Halo")
PRIEST.heal(seraph, ally, 500)
eq(PRIEST.haloOf(ally), 250, "Halo przyciete do 25% zycia")
-- Halo pochlania trafienie w haku
local p, _, s = PRIEST.onHealthChange(ally, nil, 120, COMBAT_PHYSICALDAMAGE, 30, COMBAT_HOLYDAMAGE, ORIGIN_MELEE)
eq(p + s, 0, "Halo pochlonelo cale trafienie")
eq(PRIEST.haloOf(ally), 100, "Halo po trafieniu")
p, _, s = PRIEST.onHealthChange(ally, nil, 300, COMBAT_PHYSICALDAMAGE, 0, COMBAT_HOLYDAMAGE, ORIGIN_MELEE)
eq(p, 200, "reszta trafienia po pekniecu Halo")
eq(PRIEST.haloOf(ally), 0, "Halo peklo")
PRIEST.heal(seraph, seraph, 100)
advance(PRIEST.halo.fadeMs + 1)
eq(PRIEST.haloOf(seraph), 0, "Halo gasnie po 8 s bez dolania")
PRIEST.heal(seraph, seraph, 100, 1.5)
eq(PRIEST.haloOf(seraph), 150, "mnoznik nadmiaru (Mercy)")
PRIEST.forget(seraph:getId())

-- ---------------------------------------------------------------- Foresight
PRIEST.addForesight(seraph, 1)
PRIEST.addForesight(seraph, 5)
eq(PRIEST.foresightOf(seraph), 2, "Foresight przyciety do 2")
seraph.health = 1000
p, _, s = PRIEST.onHealthChange(seraph, nil, 0, COMBAT_HOLYDAMAGE, 50, COMBAT_HOLYDAMAGE, ORIGIN_CONDITION)
eq(s, 50, "tyk warunku nie zjada ladunku")
eq(PRIEST.foresightOf(seraph), 2, "ladunki po tyku")
p, _, s = PRIEST.onHealthChange(seraph, nil, 400, COMBAT_PHYSICALDAMAGE, 0, COMBAT_HOLYDAMAGE, ORIGIN_MELEE)
eq(p + s, 0, "trafienie chybia")
eq(PRIEST.foresightOf(seraph), 1, "ladunek zuzyty")
check(effects[#effects] == TEXT_EFFECTS.dodge, "napis DODGE! przy chybieniu")
advance(PRIEST.foresight.durationMs + 1)
eq(PRIEST.foresightOf(seraph), 0, "Foresight wygasa")
-- Omen Bolt daje ladunek z szansa (math.random podmieniony)
local castOmen = loadSpell("omen_bolt.lua")
local realRandom = math.random
math.random = function() return 1 end
check(castOmen(seraph, nil), "Omen Bolt rzucony")
eq(PRIEST.foresightOf(seraph), 1, "Omen Bolt dal ladunek")
math.random = function() return 100 end
castOmen(seraph, nil)
eq(PRIEST.foresightOf(seraph), 1, "Omen Bolt bez ladunku przy chybionym rzucie")
math.random = realRandom
PRIEST.forget(seraph:getId())

-- ---------------------------------------------------------------- Time Ward
local castTimeWard = loadSpell("time_ward.lua")
seraph.health = 1000
check(castTimeWard(seraph, nil), "Time Ward wlaczony")
eq(seraph.conditions[42602] and seraph.conditions[42602].params[CONDITION_PARAM_STAT_MAXMANAPOINTSPERCENT], 80,
	"rezerwacja 20% many")
eq(seraph.conditions[42602].params[CONDITION_PARAM_TICKS], -1, "rezerwacja bez czasu (nie zapisuje sie w bazie)")
p = PRIEST.onHealthChange(seraph, nil, 1000, COMBAT_PHYSICALDAMAGE, 0, COMBAT_HOLYDAMAGE, ORIGIN_MELEE)
eq(p, 780, "22% trafienia odroczone (1 pkt)")
eq(PRIEST.delayedOf(seraph), 220, "w kolejce")
advance(1000)
eq(seraph.health, 1000 - 55, "pierwsza rata")
advance(3000)
eq(seraph.health, 1000 - 220, "wszystkie raty")
eq(PRIEST.delayedOf(seraph), 0, "kolejka pusta")
check(#events == 0, "brak wiszacych zdarzen po ratach")
castTimeWard(seraph, nil)
eq(seraph.conditions[42602], nil, "rezerwacja zdjeta po zgaszeniu")
p = PRIEST.onHealthChange(seraph, nil, 100, COMBAT_PHYSICALDAMAGE, 0, COMBAT_HOLYDAMAGE, ORIGIN_MELEE)
eq(p, 100, "bez aury nic nie odroczone")
PRIEST.forget(seraph:getId())

-- ---------------------------------------------------------------- Retribution i Fervor
zealot.health = 1000
p = PRIEST.onHealthChange(zealot, nil, 100, COMBAT_PHYSICALDAMAGE, 0, COMBAT_HOLYDAMAGE, ORIGIN_MELEE)
eq(p, 100, "bez Fervor obrazenia bez zmian")
eq(PRIEST.retributionOf(zealot), 100, "Retribution z trafienia")
PRIEST.onHealthChange(ally, nil, 100, COMBAT_PHYSICALDAMAGE, 0, COMBAT_HOLYDAMAGE, ORIGIN_MELEE)
eq(PRIEST.retributionOf(ally), 0, "nie-Priest nie zbiera Retribution")
local castFervor = loadSpell("fervor.lua")
castFervor(zealot, nil)
eq(zealot.conditions[42702].params[CONDITION_PARAM_STAT_MAXMANAPOINTSPERCENT], 80, "Fervor rezerwuje 20%")
p = PRIEST.onHealthChange(zealot, nil, 1000, COMBAT_PHYSICALDAMAGE, 0, COMBAT_HOLYDAMAGE, ORIGIN_MELEE)
eq(p, 900, "Fervor: 10% obrazen w Retribution zamiast w zycie")
eq(PRIEST.retributionOf(zealot), 400, "Retribution przycieta do 40% zycia")
advance(PRIEST.retribution.decayDelayMs)
eq(PRIEST.retributionOf(zealot), 400, "brak zaniku przez 4 s")
advance(1000)
eq(PRIEST.retributionOf(zealot), 360, "zanik 10% maksimum (40) na sekunde")
eq(PRIEST.spendRetribution(zealot, 0.25), 90, "wydanie czesci")
eq(PRIEST.retributionOf(zealot), 270, "po wydaniu zanik nie liczy sie drugi raz")
advance(1000)
eq(PRIEST.retributionOf(zealot), 230, "zanik dalej po wydaniu")
advance(6000)
eq(PRIEST.retributionOf(zealot), 0, "zanik do zera")
-- Zealous Strike: obrazenia + czesc Retribution
PRIEST.addRetribution(zealot, 200)
local formula
Combat = function()
	return {setParameter = function() end, execute = function() return true end,
		setCallback = function(_, _, name) formula = name end}
end
loadSpell("zealous_strike.lua")
minimum, maximum = _G[formula](zealot)
eq(minimum, -126, "Zealous Strike min: 115% z 100 + 5.5% z 200 Retribution")
eq(maximum, -241, "Zealous Strike max: 115% z 200 + 11")
castFervor(zealot, nil)
eq(zealot.conditions[42702], nil, "Fervor zgaszony")
PRIEST.forget(zealot:getId())

-- ---------------------------------------------------------------- Blessing
local castBlessing = loadSpell("blessing.lua")
ally.health, seraph.health = 1000, 1000
check(castBlessing(seraph, nil), "Blessing: wlaczenie bez celownika")
check(AURAS.isActive(seraph, "Blessing"), "Blessing wlaczony")
PRIEST.blessingTick(seraph) -- prawdziwe AURAS.enable robi pierwszy przebieg od razu
eq(AURAS.definitions["Blessing"].runeEffect, 21, "aura nosi rune 21")
eq(seraph.conditions[42502].params[CONDITION_PARAM_STAT_MAXMANAPOINTSPERCENT], 85, "rezerwacja 15% many")
eq(PRIEST.blessingBonus(seraph), 6, "rzucajacy ma premie przy 1 pkt")
eq(PRIEST.blessingBonus(ally), 0, "sojusznik 2 kratki dalej - bez premii")
ally.x = 101
check(PRIEST.blessingTick(seraph), "przebieg aury")
eq(PRIEST.blessingBonus(ally), 6, "sojusznik w 1 kratce - premia")
-- obce leczenie (mikstura) przez hak: premia i nadmiar w Halo
ally.health = 950
p = PRIEST.onHealthChange(ally, nil, 100, COMBAT_HEALING, 0, COMBAT_HEALING, ORIGIN_NONE)
eq(p, 106, "leczenie +6%")
eq(PRIEST.haloOf(ally), 56, "nadmiar obcego leczenia w Halo")
advance(PRIEST.halo.fadeMs * 3)
check(PRIEST.blessingTick(seraph), "przebieg aury")
eq(PRIEST.haloOf(ally), 56, "Halo pobloslawionego nie gasnie")
-- sojusznik odchodzi: traci premie, aura trwa, Halo zaczyna gasnac od tej chwili
ally.x = 102
PRIEST.blessingTick(seraph)
check(AURAS.isActive(seraph, "Blessing"), "odejscie sojusznika nie gasi aury")
eq(PRIEST.blessingBonus(ally), 0, "poza zasiegiem - bez premii")
eq(PRIEST.haloOf(ally), 56, "Halo nie znika od razu po wyjsciu")
advance(PRIEST.halo.fadeMs + 1000)
eq(PRIEST.haloOf(ally), 0, "Halo gasnie po czasie")
-- sojusznik wylogowany w zasiegu nie psuje przebiegu
ally.x = 101
PRIEST.blessingTick(seraph)
players[2] = nil
check(PRIEST.blessingTick(seraph), "przebieg bez wylogowanego")
players[2] = ally
-- zgaszenie tymi samymi slowami
castBlessing(seraph, nil)
check(not AURAS.isActive(seraph, "Blessing"), "drugie rzucenie gasi aure")
eq(seraph.conditions[42502], nil, "rezerwacja zdjeta")
eq(PRIEST.blessingBonus(seraph), 0, "bez premii po zgaszeniu")
eq(PRIEST.blessingBonus(ally), 0, "sojusznik bez premii po zgaszeniu")
ally.x = 102

-- ---------------------------------------------------------------- Holy Light
formula = nil
local castHolyLight = loadSpell("holy_light.lua")
ally.health = 500
local before = ally.health
check(castHolyLight(seraph, nil), "Holy Light rzucony")
eq(ally.health, before + 33, "Holy Light leczy rannego sojusznika o 3.3%")
seraph.health, ally.health, far.health = 1000, 1000, 1000
castHolyLight(seraph, nil)
eq(PRIEST.haloOf(seraph), 33, "Holy Light bez rannych - Halo na rzucajacym")

-- ---------------------------------------------------------------- rzedy 2-3
CONDITION_SPELLCOOLDOWN, CONST_ME_DRAWBLOOD, CALLBACK_PARAM_TARGETCREATURE = 11, 6, 5
AREA_SQUARE1X1 = {}
function createCombatArea(area) return area end
function Spell(name)
	for id, n in pairs(PRIEST.spells) do
		if n == name then return {id = function() return 10000 + id end} end
	end
end
function Variant(value) return {getNumber = function() return type(value) == "number" and value or 0 end, value = value} end
local creatures = {}
function Creature(id) return creatures[id] or players[id] end
for _, pl in pairs(players) do
	pl.mana = 1000
	pl.getMana = function() return pl.mana end
	pl.addMana = function(_, v) pl.mana = pl.mana + v end
	pl.addManaSpent = function() end
end
-- Combat: zapamietuje callbacki i "trafia" liste celow z atrapy
local combatTargets = {}
Combat = function()
	local c = {callbacks = {}}
	c.setParameter = function() end
	c.setArea = function() end
	c.setCallback = function(_, kind, name) c.callbacks[kind] = name end
	c.execute = function(_, caster, var)
		local name = c.callbacks[CALLBACK_PARAM_TARGETCREATURE]
		for _, target in ipairs(combatTargets) do
			if name then _G[name](caster, target) end
		end
		c.lastFormula = c.callbacks[CALLBACK_PARAM_LEVELMAGICVALUE] and {_G[c.callbacks[CALLBACK_PARAM_LEVELMAGICVALUE]](caster)}
		lastCombat = c
		return true
	end
	return c
end
-- CASTING: od razu wykonuje (czas ladowania testuje tests/casting... - tu tylko logika)
CASTING = {start = function(player, cast, variant, fn) return fn(player, variant) end}
for _, pl in pairs(players) do PRIEST.forget(pl:getId()) end
seraph.health, ally.health, far.health, zealot.health = 1000, 1000, 1000, 1000

-- Mercy: klik w sojusznika, mana na koncu, nadmiar x1.5 w Halo
local castMercy = loadSpell("mercy.lua")
ally.health = 900
check(castMercy(seraph, nil), "Mercy: celownik")
click(102)
eq(ally.health, 1000, "Mercy leczy do pelna")
eq(PRIEST.haloOf(ally), 97, "Mercy: nadmiar 65 x1.5 w Halo")
eq(seraph.mana, 975, "Mercy kosztuje 25 many po rzuceniu")
seraph.mana = 10
castMercy(seraph, nil)
click(102)
eq(seraph.mana, 10, "Mercy bez many nic nie zdejmuje")
seraph.mana = 1000
castMercy(seraph, nil)
click(105)
eq(seraph.mana, 1000, "Mercy - klik w pusta kratke nic nie kosztuje")
PRIEST.forget(ally:getId())

-- Radiance: Halo za trafionych wrogow (max 5, gracze sie nie licza)
local castRadiance = loadSpell("radiance.lua")
local monsters = {}
for i = 1, 7 do
	local m = {id = 100 + i}
	m.getId = function() return m.id end
	m.isPlayer = function() return false end
	m.getPosition = function() return Position(103, 100, 7) end
	monsters[i] = m
	creatures[m.id] = m
end
combatTargets = {monsters[1], monsters[2], ally}
check(castRadiance(seraph, Variant(101)), "Radiance rzucony")
eq(PRIEST.haloOf(seraph), 24, "Radiance: 2 wrogow x 1.2% zycia")
combatTargets = monsters
castRadiance(seraph, Variant(101))
eq(PRIEST.haloOf(seraph), 24 + 60, "Radiance: najwyzej 5 wrogow")
combatTargets = {}
PRIEST.forget(seraph:getId())

-- Divine Shield: spadek ponizej 35% leczy i daje Halo, raz
local castShield = loadSpell("divine_shield.lua")
castShield(seraph, nil)
click(102)
eq(seraph.mana, 970, "Divine Shield kosztuje 30 many po kliknieciu")
check(seraph.conditions[12505] and seraph.conditions[12505].kind == CONDITION_SPELLCOOLDOWN
	and seraph.conditions[12505].params[CONDITION_PARAM_TICKS] == 20000, "cooldown 20 s nakladany po kliknieciu (subId = spellid)")
ally.health = 500
p = PRIEST.onHealthChange(ally, nil, 100, COMBAT_PHYSICALDAMAGE, 0, COMBAT_HOLYDAMAGE, ORIGIN_MELEE)
eq(ally.health, 500, "powyzej progu tarcza czeka")
p = PRIEST.onHealthChange(ally, nil, 300, COMBAT_PHYSICALDAMAGE, 0, COMBAT_HOLYDAMAGE, ORIGIN_MELEE)
eq(ally.health, 720, "ponizej 35%: leczenie 22% przed trafieniem")
eq(PRIEST.haloOf(ally), 55, "i Halo 5.5%")
eq(p, 300, "trafienie wchodzi normalnie (Halo dopiero na nastepne)")
ally.health = 400
PRIEST.onHealthChange(ally, nil, 300, COMBAT_PHYSICALDAMAGE, 0, COMBAT_HOLYDAMAGE, ORIGIN_MELEE)
eq(ally.health, 400, "tarcza peka tylko raz")
PRIEST.forget(ally:getId())
castShield(seraph, nil)
click(100)
advance(PRIEST.divineShield.durationMs + 1)
seraph.health = 400
PRIEST.onHealthChange(seraph, nil, 300, COMBAT_PHYSICALDAMAGE, 0, COMBAT_HOLYDAMAGE, ORIGIN_MELEE)
eq(seraph.health, 400, "tarcza wygasa po 15 s")

-- Prophecy: druzyna w 3 kratkach, 2 ladunki od 5 punktow
local castProphecy = loadSpell("prophecy.lua")
castProphecy(seraph, nil)
eq(PRIEST.foresightOf(seraph), 1, "Prophecy: ladunek dla rzucajacego")
eq(PRIEST.foresightOf(ally), 1, "Prophecy: ladunek dla sojusznika w 3 kratkach")
eq(PRIEST.foresightOf(far), 0, "Prophecy: daleki bez ladunku")
advance(6600)
eq(PRIEST.foresightOf(ally), 0, "ladunek z Prophecy trwa 6.5 s (1 pkt)")
seraph.points[2603] = 5
castProphecy(seraph, nil)
eq(PRIEST.foresightOf(ally), 2, "2 ladunki od 5 punktow")
seraph.points[2603] = nil
for _, pl in pairs(players) do PRIEST.forget(pl:getId()) end

-- Retribution: wypuszcza caly licznik
local castRetribution = loadSpell("retribution.lua")
PRIEST.addRetribution(zealot, 200)
castRetribution(zealot, nil)
eq(lastCombat.lastFormula[1], -80 - 110, "Retribution: 80% z 100 + 55% z 200")
eq(PRIEST.retributionOf(zealot), 0, "licznik wypuszczony do zera")

-- Holy Fire: zuzywa czwarta czesc
local castHolyFire = loadSpell("holy_fire.lua")
creatures[101] = monsters[1]
PRIEST.addRetribution(zealot, 400)
castHolyFire(zealot, Variant(101))
eq(lastCombat.lastFormula[1], -100 - 110, "Holy Fire: 100% z 100 + 110% z 100 zuzytej")
eq(PRIEST.retributionOf(zealot), 300, "Holy Fire zuzyl czwarta czesc")
PRIEST.forget(zealot:getId())

-- Martyrdom: poswiecenie zycia, leczenie druzyny bez Halo, Retribution x1.5
local castMartyrdom = loadSpell("martyrdom.lua")
seraph.party, zealot.party = party, party
party.getMembers = function() return {ally, far, zealot} end
zealot.health, ally.health = 1000, 500
check(castMartyrdom(zealot, nil), "Martyrdom rzucony")
eq(zealot.health, 850, "poswiecone 15% obecnego zycia")
eq(ally.health, 500 + 165, "sojusznik leczony 110% poswieconego")
eq(seraph.health, 400 + 165, "lider w zasiegu tez leczony")
eq(PRIEST.retributionOf(zealot), 225, "Retribution z poswiecenia x1.5")
eq(PRIEST.haloOf(ally), 0, "Martyrdom nie daje Halo")
seraph.health = 1000
castMartyrdom(zealot, nil)
eq(PRIEST.haloOf(seraph), 0, "nadmiar z Martyrdom przepada")
zealot.health = 1
check(not castMartyrdom(zealot, nil), "przy 1 hp nie ma czego poswiecic")
eq(zealot.health, 1, "poswiecenie nigdy nie zabija")

-- ================================================================ rzedy 18-42 (wszystkie czary)
CONDITION_HASTE, CONDITION_PARALYZE, CONDITION_OUTFIT, CONDITION_POISON, CONDITION_SPELLGROUPCOOLDOWN = 20, 21, 22, 23, 24
CONDITIONID_COMBAT, CONDITION_PARAM_SPEED = 1, 30
TILESTATE_BLOCKSOLID, TILESTATE_PROTECTIONZONE = 1, 2
CONST_ME_LOSEENERGY, CONST_ME_SOUND_YELLOW, CONST_ME_MAGIC_GREEN, CONST_ME_NONE = 7, 8, 9, 0
COMBAT_UNDEFINEDDAMAGE, CONST_ANI_SMALLHOLY = 99, 5
function positionMeta:sendDistanceEffect() end
function positionMeta:isSightClear() return true end

-- warunki: rozne typy pod rozne klucze, zeby dalo sie je sprawdzac
Condition = function(kind, id)
	local c = {kind = kind, id = id or CONDITIONID_COMBAT, params = {}}
	c.setParameter = function(self, k, v) self.params[k] = v end
	c.setOutfit = function(self, outfit) self.outfit = outfit end
	c.getTicks = function(self) return self.params[CONDITION_PARAM_TICKS] end
	return c
end
local function condKey(kind, subId) return kind .. ":" .. (subId or 0) end

-- rejestr stworow na mapie (pozycje zmienne)
local world = {}
local function place(creature, x, y)
	creature.pos = {x = x, y = y or 100, z = 7}
	world[creature:getId()] = creature
end
local strikes = {}
function doTargetCombat(cid, target, kind, minimum, maximum, effect, origin)
	strikes[#strikes + 1] = {cid = cid, target = target, kind = kind, min = minimum, origin = origin}
	return true
end
Game = {
	getPlayers = function()
		local list = {}
		for _, c in pairs(world) do if c:isPlayer() and players[c:getId()] then list[#list + 1] = c end end
		table.sort(list, function(a, b) return a:getId() < b:getId() end)
		return list
	end,
	getSpectators = function(position, multi, onlyPlayers, rx)
		local list = {}
		for _, c in pairs(world) do
			local p = c:getPosition()
			if p.z == position.z and math.abs(p.x - position.x) <= rx and math.abs(p.y - position.y) <= rx then
				list[#list + 1] = c
			end
		end
		table.sort(list, function(a, b) return a:getId() < b:getId() end)
		return list
	end,
}
Tile = function(position)
	return {
		getGround = function() return true end,
		hasFlag = function() return false end,
		getTopCreature = function()
			for _, c in pairs(world) do
				local p = c:getPosition()
				if p.x == position.x and p.y == position.y and p.z == position.z then return c end
			end
		end,
		getCreatures = function()
			local list = {}
			for _, c in pairs(world) do
				local p = c:getPosition()
				if p.x == position.x and p.y == position.y and p.z == position.z then list[#list + 1] = c end
			end
			return list
		end,
	}
end

local function upgrade(c)
	c.conds = {}
	c.getPosition = function() return Position(c.pos.x, c.pos.y, c.pos.z) end
	-- strefa ochronna gracza w testach: pole c.inPz (silnik: tile:hasFlag)
	c.getTile = function()
		return {hasFlag = function(_, flag) return flag == TILESTATE_PROTECTIONZONE and c.inPz == true end}
	end
	c.getBaseSpeed = function() return 200 end
	c.addCondition = function(_, cond)
		c.conds[condKey(cond.kind, cond.params[CONDITION_PARAM_SUBID])] = cond
		if cond.kind == CONDITION_ATTRIBUTES then c.conditions[cond.params[CONDITION_PARAM_SUBID]] = cond end
		if cond.kind == CONDITION_SPELLCOOLDOWN then c.conditions[cond.params[CONDITION_PARAM_SUBID]] = cond end
	end
	c.removeCondition = function(_, kind, condId, subId)
		c.conds[condKey(kind, subId)] = nil
		if kind == CONDITION_ATTRIBUTES then c.conditions[subId] = nil end
	end
	c.getCondition = function(_, kind, condId, subId) return c.conds[condKey(kind, subId)] end
	c.teleportTo = function(_, p) c.pos = {x = p.x, y = p.y, z = p.z} end
	c.getMaxMana = function() return 1000 end
	c.getTarget = function() return c.target end
	c.getMaster = function() return nil end
	c.isMonster = function() return false end
	return c
end
for _, pl in pairs(players) do upgrade(pl) end
place(seraph, 100); place(ally, 102); place(far, 110); place(zealot, 101)
local monsterCount = 0
local function newMonster(x, y, pushable)
	monsterCount = monsterCount + 1
	local m = {id = 500 + monsterCount, conditions = {}, health = 1000}
	m.getId = function() return m.id end
	m.isPlayer = function() return false end
	m.getPlayer = function() return nil end
	m.isRemoved = function() return false end
	upgrade(m)
	m.isMonster = function() return true end
	m.setIdle = function(_, v) m.idle = v end
	m.getType = function() return {isPushable = function() return pushable ~= false end} end
	place(m, x, y)
	creatures[m.id] = m
	return m
end
GROUND_FX.requestAim = function(player, keyName, size, callback)
	pendingAim = {player = player, key = keyName, callback = callback}
end
local function clickAt(x, y)
	local aim = pendingAim
	pendingAim = nil
	aim.callback(aim.player, Position(x, y or 100, 7))
end
-- TOTEMS: atrapa (define/place/list/creature/byOwner) - zycie totemu testuje tests/profession_spells.lua
TOTEMS = {kinds = {}, byOwner = {}}
function TOTEMS.define(key, kind) TOTEMS.kinds[key] = kind end
function TOTEMS.place(owner, key, position, data)
	local kind = TOTEMS.kinds[key]
	local totem = newMonster(position.x, position.y)
	totem.getMaster = function() return owner end
	world[totem.id] = totem
	local entry = {cid = totem.id, owner = owner:getId(), kind = key, group = kind.group, data = data or {}, expires = math.huge}
	TOTEMS.byOwner[owner:getId()] = TOTEMS.byOwner[owner:getId()] or {}
	table.insert(TOTEMS.byOwner[owner:getId()], entry)
	if kind.onPlace then kind.onPlace(totem, owner, entry) end -- jak prawdziwe TOTEMS.place
	return totem, entry
end
function TOTEMS.list(owner, group)
	local list = {}
	for _, e in ipairs(TOTEMS.byOwner[owner:getId()] or {}) do
		if not e.removed and (e.group == group or e.kind == group) then list[#list + 1] = e end
	end
	return list
end
function TOTEMS.creature(entry) return creatures[entry.cid] end
function TOTEMS.remove(entry, reason)
	entry.removed = true
	local kind = TOTEMS.kinds[entry.kind]
	if kind.onRemove then kind.onRemove(creatures[entry.cid], Player(entry.owner), entry, reason) end
	world[entry.cid] = nil
end
for key, kind in pairs(PRIEST.totems) do TOTEMS.define(key, kind) end
for _, pl in pairs(players) do PRIEST.forget(pl:getId()) end
local function resetAll()
	for _, pl in pairs(players) do
		pl.health, pl.mana = 1000, 1000
		PRIEST.forget(pl:getId())
		pl.conds = {}
	end
	strikes = {}
end
resetAll()
seraph.party, ally.party, far.party, zealot.party = party, party, party, party
party.getMembers = function() return {ally, far, zealot} end

-- ---------------------------------------------------------------- Light Wings
local castWings = loadSpell("light_wings.lua")
ally.health = 500
check(castWings(seraph, nil), "Light Wings rzucone")
eq(seraph.conds[condKey(CONDITION_HASTE, 12506)].params[CONDITION_PARAM_SPEED], 44, "Light Wings: +22% predkosci bazowej")
seraph.conds[condKey(CONDITION_PARALYZE, 0)] = Condition(CONDITION_PARALYZE)
advance(2000)
PRIEST.loopTick()
eq(seraph.conds[condKey(CONDITION_PARALYZE, 0)], nil, "Light Wings zdejmuja paraliz")
eq(ally.health, 522, "pioro co 2 s leczy rannego sojusznika o 2.2%")
advance(PRIEST.lightWings.durationMs)
PRIEST.loopTick()
eq(PRIEST.state.wings[seraph:getId()], nil, "skrzydla wygasaja")
resetAll()

-- ---------------------------------------------------------------- Sacred Nova
local castNova = loadSpell("sacred_nova.lua")
PRIEST.addHalo(seraph, 200)
castNova(seraph, nil)
eq(PRIEST.haloOf(seraph), 0, "Sacred Nova zuzywa Halo rzucajacego")
eq(PRIEST.haloOf(ally), 110, "sojusznik w 3 kratkach dostaje 55% Halo")
eq(PRIEST.haloOf(far), 0, "daleki nie dostaje")
check(lastCombat and lastCombat.lastFormula[1] == -110, "Sacred Nova: 110% obrazen")
resetAll()

-- ---------------------------------------------------------------- Renewal (skok przy pelnym zyciu)
local castRenewal = loadSpell("renewal.lua")
ally.health = 900
castRenewal(seraph, nil)
clickAt(102)
eq(seraph.mana, 970, "Renewal: 30 many po kliknieciu")
check(seraph.conditions[12508] and seraph.conditions[12508].params[CONDITION_PARAM_TICKS] == 8000, "Renewal: cooldown 8 s po kliknieciu")
advance(2000)
eq(ally.health, 933, "Renewal leczy 3.3% co 2 s")
ally.health = 1000
zealot.health = 600
advance(2000)
eq(PRIEST.renewalOf(seraph).target, zealot:getId(), "pelne zycie - Renewal skacze na rannego")
eq(zealot.health, 633, "i leczy go")
eq(PRIEST.haloOf(ally), 0, "Renewal nie daje Halo")
advance(20000)
eq(PRIEST.renewalOf(seraph), nil, "Renewal konczy sie po 12 s")
resetAll()

-- ---------------------------------------------------------------- Angelic Grace (pasyw)
minimum = PRIEST.damage(seraph, 2501, "damage")
eq(minimum, -105, "bez pasywu i Halo zwykle obrazenia")
seraph.points[2509] = 10
PRIEST.addHalo(seraph, 100)
minimum = PRIEST.damage(seraph, 2501, "damage")
eq(minimum, -137, "Angelic Grace 10 pkt: +30% pod Halo (136.5 w dol)")
ally.health, zealot.health = 500, 500
PRIEST.addHalo(ally, 50, seraph:getId())
PRIEST.onHealthChange(ally, nil, 80, COMBAT_PHYSICALDAMAGE, 0, COMBAT_HOLYDAMAGE, ORIGIN_MELEE)
eq(zealot.health, 520, "peknicie Halo od Seraphia leczy sojusznika obok (2%)")
eq(ally.health, 520, "i samego trafionego")
seraph.points[2509] = nil
resetAll()

-- ---------------------------------------------------------------- Dusza i Resurrection
local castRes = loadSpell("resurrection.lua")
local orc = newMonster(103, 100)
ally.health = 300
p = PRIEST.onHealthChange(ally, orc, 500, COMBAT_PHYSICALDAMAGE, 0, COMBAT_HOLYDAMAGE, ORIGIN_MELEE)
eq(p, 500, "bez Priesta z Resurrection smierc normalna")
check(not PRIEST.isSoul(ally), "bez duszy")
check(PRIEST.onPrepareDeath(ally, orc) == true, "bez Priesta z Resurrection onPrepareDeath nie wstrzymuje smierci")
seraph.points[2510] = 1
ally.health = 300
-- audyt 10-01: hak zycia Priesta nie ocenia juz, czy cios zabija (robia to obrony ofiary po nim)...
p = PRIEST.onHealthChange(ally, orc, 500, COMBAT_PHYSICALDAMAGE, 0, COMBAT_HOLYDAMAGE, ORIGIN_MELEE)
eq(p, 500, "hak zycia przepuszcza smiertelny cios bez zmian")
check(not PRIEST.isSoul(ally), "hak zycia nie robi duszy")
-- ...a dusza powstaje dopiero w onPrepareDeath, gdy cios naprawde zabija
ally.setHealth = function(_, value) ally.health = value end
check(PRIEST.onPrepareDeath(ally, orc) == false, "onPrepareDeath wstrzymuje smierc")
eq(ally.health, 1, "smiertelny cios zostawia 1 hp")
check(PRIEST.isSoul(ally), "sojusznik jest dusza")
check(PRIEST.onPrepareDeath(ally, orc) == true, "dusza nie jest ratowana drugi raz")
check(ally.conds[condKey(CONDITION_OUTFIT, 12510)].outfit.lookType == 48, "wyglad ducha")
p = PRIEST.onHealthChange(ally, orc, 500, COMBAT_PHYSICALDAMAGE, 0, COMBAT_HOLYDAMAGE, ORIGIN_MELEE)
eq(p, 0, "dusza nie dostaje obrazen")
eq((PRIEST.onHealthChange(ally, nil, 300, COMBAT_HEALING, 0, COMBAT_HEALING, ORIGIN_NONE)), 0, "dusze nic nie leczy")
castMercy(seraph, nil)
clickAt(102)
check(seraph.cancel:find("Resurrection"), "zwykly czar nie celuje w dusze")
ally.health = 1
castRes(seraph, nil)
clickAt(102)
check(not PRIEST.isSoul(ally), "Resurrection podnosi dusze")
eq(ally.health, 280, "wstaje z 28% zycia")
eq(ally.conds[condKey(CONDITION_PARALYZE, 12510)], nil, "paraliz duszy zdjety")
eq(seraph.mana, 900, "Resurrection: 100 many")
check(seraph.conditions[12510] and seraph.conditions[12510].params[CONDITION_PARAM_TICKS] == 120000, "cooldown 120 s")
-- dusza bez wskrzeszenia: po 4 s zwykla smierc od zabojcy, bez hakow
ally.health = 300
strikes = {}
check(PRIEST.onPrepareDeath(ally, orc) == false, "drugi smiertelny cios: znowu dusza")
-- konczacy cios silnik tez przepuszcza przez onPrepareDeath - nie moze z niego powstac kolejna dusza
local expiryVerdict
local plainCombat = doTargetCombat
doTargetCombat = function(cid, target, ...)
	expiryVerdict = PRIEST.onPrepareDeath(target, Creature(cid))
	return plainCombat(cid, target, ...)
end
advance(4000)
PRIEST.loopTick()
doTargetCombat = plainCombat
check(not PRIEST.isSoul(ally), "dusza wygasa po 4 s")
check(expiryVerdict == true, "cios konczacy dusze nie jest wstrzymywany, choc Priest stoi obok")
check(PRIEST.expiringSoul == nil, "znacznik wygasania zdjety po ciosie")
check(#strikes == 1 and strikes[1].cid == orc.id and strikes[1].origin == ORIGIN_NONE
	and strikes[1].kind == COMBAT_UNDEFINEDDAMAGE, "smierc od zabojcy, ORIGIN_NONE (fragi jak dotad)")
seraph.points[2510] = nil
world[orc.id] = nil
resetAll()

-- ---------------------------------------------------------------- Wellspring (totem)
local castWell = loadSpell("healing_totem.lua")
seraph.points[2511] = 10
-- znaczniki zasiegu: 5x5 kratek wokol totemu, bez kratek strefy ochronnej
local zoneSent, zoneCleared = {}, 0
GROUND_FX.newOwner = function() return 77 end
GROUND_FX.viewers = function() return {} end
GROUND_FX.replace = function(_, owner, effect, positions, options) zoneSent[#zoneSent + 1] = {owner = owner, effect = effect, count = #positions, loop = options.loop} end
GROUND_FX.clear = function(_, owner) zoneCleared = zoneCleared + (owner == 77 and 1 or 0) end
local realTile = Tile
Tile = function(position)
	local tile = realTile(position) or {}
	tile.getGround = tile.getGround or function() return true end
	local hasFlag = tile.hasFlag
	tile.hasFlag = function(self, flag)
		if position.x == 103 and position.y == 103 then return flag == TILESTATE_PROTECTIONZONE end
		return hasFlag ~= nil and hasFlag(self, flag) or false
	end
	return tile
end
castWell(seraph, nil)
clickAt(101, 101)
Tile = realTile
check(#zoneSent == 1 and zoneSent[1].effect == PRIEST.wellspring.zoneEffect and zoneSent[1].count == 24 and zoneSent[1].loop == true,
	"Healing Totem: 24 znaczniki (25 kratek bez jednej w PZ)")
eq(TOTEMS.kinds.priest_wellspring.name, "Healing Totem", "nazwa totemu")
local wellEntry = TOTEMS.list(seraph, "priest_wellspring")[1]
check(wellEntry ~= nil, "Wellspring postawiony")
eq(seraph.mana, 960, "Wellspring: 40 many")
ally.health = 1000
TOTEMS.kinds.priest_wellspring.onTick(TOTEMS.creature(wellEntry), seraph, wellEntry)
eq(PRIEST.haloOf(ally), 40, "zrodlo leczy (4%), nadmiar w Halo")
for _ = 1, 20 do TOTEMS.kinds.priest_wellspring.onTick(TOTEMS.creature(wellEntry), seraph, wellEntry) end
eq(PRIEST.haloOf(ally), 450, "limit Halo przy zrodle 25% + 20 pkt")
TOTEMS.remove(wellEntry)
eq(zoneCleared, 1, "znaczniki znikaja razem z totemem")
check(#zoneSent == 22, "znaczniki odswiezane co przebieg")
GROUND_FX.replace, GROUND_FX.clear = nil, nil
seraph.points[2511] = nil
resetAll()

-- ---------------------------------------------------------------- Seraphic Ascension
local castAsc = loadSpell("seraphic_ascension.lua")
castAsc(seraph, nil)
check(PRIEST.ascended(seraph), "Ascension aktywne")
eq(PRIEST.haloCap(seraph), 500, "podwojny limit Halo")
local imp = newMonster(104, 100)
ally.health, zealot.health = 500, 500
strikes = {}
PRIEST.heal(seraph, ally, 100, 0)
eq(ally.health, 600, "leczenie celu")
eq(zealot.health, 550, "rozlane 50% na sojusznika obok celu")
check(#strikes == 1 and strikes[1].target == imp and strikes[1].min == -44, "razenie najblizszego wroga (44%)")
advance(11001)
check(not PRIEST.ascended(seraph), "Ascension wygasa po 11 s")
world[imp.id] = nil
resetAll()

-- ---------------------------------------------------------------- Slow Time (klepsydra)
local castSlow = loadSpell("slow_time.lua")
local a1, a2 = newMonster(106, 100), newMonster(110, 104)
castSlow(seraph, nil)
clickAt(105)
local glass = TOTEMS.list(seraph, "priest_hourglass")[1]
for _ = 1, 3 do TOTEMS.kinds.priest_hourglass.onTick(TOTEMS.creature(glass), seraph, glass) end
eq(a1.conds[condKey(CONDITION_PARALYZE, 12604)].params[CONDITION_PARAM_SPEED], -66, "klepsydra spowalnia o 33%")
eq(a2.conds[condKey(CONDITION_PARALYZE, 12604)], nil, "daleki wrog bez spowolnienia")
strikes = {}
TOTEMS.remove(glass, "expired")
check(#strikes == 1 and strikes[1].target == a1 and strikes[1].min == -66, "wybuch: 3 sekundy x 22%")
world[a1.id], world[a2.id] = nil, nil
resetAll()

-- ---------------------------------------------------------------- Stasis
local castStasis = loadSpell("stasis.lua")
castStasis(seraph, nil)
clickAt(102)
check(PRIEST.inStasis(ally), "Stasis na sojuszniku")
eq((PRIEST.onHealthChange(ally, nil, 500, COMBAT_PHYSICALDAMAGE, 0, COMBAT_HOLYDAMAGE, ORIGIN_MELEE)), 0, "w Stasis nic nie rani")
check(ally.conds[condKey(CONDITION_PARALYZE, 12605)] ~= nil, "Stasis unieruchamia")
advance(1700)
check(not PRIEST.inStasis(ally), "Stasis trwa 1.6 s")
eq((PRIEST.onHealthChange(ally, nil, 500, COMBAT_PHYSICALDAMAGE, 0, COMBAT_HOLYDAMAGE, ORIGIN_MELEE)), 500, "po stazy normalnie")
resetAll()

-- ---------------------------------------------------------------- Mind Blast
local castMind = loadSpell("mind_blast.lua")
local m1 = newMonster(104, 100)
PRIEST.addForesight(seraph, 2)
castMind(seraph, Variant(m1.id))
eq(PRIEST.foresightOf(seraph), 0, "Mind Blast zuzywa ladunki")
eq(lastCombat.lastFormula[1], -135, "110% x (1 + 2 x 11%)")
world[m1.id] = nil
resetAll()

-- ---------------------------------------------------------------- Temporal Shift
local castShift = loadSpell("temporal_shift.lua")
SPELL_TREE.treesFor = function(player) return {{nodes = {{id = 2501}, {id = 2504}}}} end
local cd = Condition(CONDITION_SPELLCOOLDOWN, CONDITIONID_DEFAULT)
cd:setParameter(CONDITION_PARAM_SUBID, 12504)
cd:setParameter(CONDITION_PARAM_TICKS, 10000)
ally:addCondition(cd)
castShift(seraph, nil)
clickAt(102)
eq(ally.conds[condKey(CONDITION_SPELLCOOLDOWN, 12504)].params[CONDITION_PARAM_TICKS], 6700, "cooldown krotszy o 33%")
SPELL_TREE.treesFor = function(player) return {player} end
resetAll()

-- ---------------------------------------------------------------- Clairvoyance i Prescience (pasywy)
seraph.points[2608] = 5
eq(PRIEST.foresightMax(seraph), 3, "Clairvoyance 5 pkt: 3 ladunki")
PRIEST.loopTick()
advance(7500)
PRIEST.loopTick()
eq(PRIEST.foresightOf(seraph), 1, "ladunek co 7.5 s")
seraph.points[2608] = nil
seraph.points[2611] = 10
local hitter = newMonster(101, 101)
seraph.health = 500
PRIEST.onHealthChange(seraph, hitter, 300, COMBAT_PHYSICALDAMAGE, 0, COMBAT_HOLYDAMAGE, ORIGIN_MELEE)
eq(seraph.health, 550, "Prescience: chybienie leczy 5%")
check(hitter.conds[condKey(CONDITION_PARALYZE, 12611)] ~= nil, "atakujacy spowolniony")
seraph.points[2611] = nil
world[hitter.id] = nil
resetAll()

-- ---------------------------------------------------------------- Rewind
local castRewind = loadSpell("rewind.lua")
ally.pos = {x = 103, y = 100, z = 7}
PRIEST.loopTick()
for _ = 1, 6 do advance(500); PRIEST.loopTick() end
ally.pos = {x = 106, y = 102, z = 7}
ally.health = 400
castRewind(seraph, nil)
clickAt(106, 102)
eq(ally.pos.x .. "," .. ally.pos.y, "103,100", "Rewind cofa pozycje sprzed 3 s")
eq(ally.health, 730, "i odzyskuje 55% straconego zycia")
ally.pos = {x = 102, y = 100, z = 7}
resetAll()

-- ---------------------------------------------------------------- Time Stop
local castStop = loadSpell("time_stop.lua")
local frozen, enemyPlayer = newMonster(105, 100), newPlayer(9, "Enemy", 106, 21)
upgrade(enemyPlayer); place(enemyPlayer, 106)
enemyPlayer.getMana = function() return 0 end
enemyPlayer.addMana = function() end
castStop(seraph, nil)
clickAt(105)
check(frozen.idle == true, "potwor zatrzymany (setIdle)")
check(frozen.conds[condKey(CONDITION_PARALYZE, 12610)] ~= nil, "i unieruchomiony")
eq(enemyPlayer.conds[condKey(CONDITION_PARALYZE, 12610)].params[CONDITION_PARAM_SPEED], -160, "gracz tylko spowolniony o 80%")
eq((PRIEST.onDealDamage(seraph, frozen, 100, COMBAT_HOLYDAMAGE, 0, COMBAT_HOLYDAMAGE)), 111, "obrazenia w zatrzymanego +11%")
eq(seraph.mana, 940, "Time Stop: 60 many")
advance(2300)
PRIEST.loopTick()
check(frozen.idle == false, "czas rusza po 2.2 s")
-- audyt 10-03: gracz stojacy w strefie ochronnej nie jest spowalniany
enemyPlayer.conds = {}
enemyPlayer.inPz = true
PRIEST.stopTime(seraph, Position(105, 100, 7))
eq(enemyPlayer.conds[condKey(CONDITION_PARALYZE, 12610)], nil, "Time Stop: gracz w PZ poza zasiegiem")
enemyPlayer.inPz = false
PRIEST.stopTime(seraph, Position(105, 100, 7))
check(enemyPlayer.conds[condKey(CONDITION_PARALYZE, 12610)] ~= nil, "Time Stop: ten sam gracz poza PZ jest spowalniany")
advance(5000)
PRIEST.loopTick()
-- audyt 10-03: powrot na kratke PZ tylko bez blokady walki
do
	local plainTile = Tile
	Tile = function(position)
		local tile = plainTile(position) or {}
		tile.getGround = tile.getGround or function() return true end
		tile.getTopCreature = tile.getTopCreature or function() return nil end
		local hasFlag = tile.hasFlag
		tile.hasFlag = function(self, flag)
			if position.x == 99 and position.y == 100 then return flag == TILESTATE_PROTECTIONZONE end
			return hasFlag ~= nil and hasFlag(self, flag) or false
		end
		return tile
	end
	seraph.isPzLocked = function() return true end
	check(not PRIEST.canStand(seraph, Position(99, 100, 7)), "powrot do PZ odmowiony graczowi zablokowanemu walka")
	check(PRIEST.canStand(seraph, Position(98, 100, 7)), "zwykla kratka dalej dozwolona przy blokadzie walki")
	seraph.isPzLocked = function() return false end
	check(PRIEST.canStand(seraph, Position(99, 100, 7)), "bez blokady walki powrot do PZ dozwolony")
	seraph.isPzLocked = nil
	Tile = plainTile
end
world[frozen.id], world[enemyPlayer.id], players[9] = nil, nil, nil
resetAll()

-- ---------------------------------------------------------------- Eye of Eternity
local castEye = loadSpell("eye_of_eternity.lua")
seraph.health = 800
castEye(seraph, nil)
PRIEST.loopTick()
eq(PRIEST.foresightOf(seraph), 1, "oko daje ladunek od razu")
seraph.pos = {x = 104, y = 101, z = 7}
seraph.health = 300
advance(11000)
PRIEST.loopTick()
eq(seraph.pos.x, 100, "po zamknieciu oka powrot na miejsce otwarcia")
eq(seraph.health, 800, "z co najmniej tamtym zyciem")
seraph.pos = {x = 100, y = 100, z = 7}
resetAll()

-- ---------------------------------------------------------------- Crusade
local castCrusade = loadSpell("crusade.lua")
local foe = newMonster(104, 100)
ally.target = foe
PRIEST.addRetribution(zealot, 400)
castCrusade(zealot, nil)
check(ally.conds[condKey(CONDITION_HASTE, 12706)] ~= nil, "druzyna szybsza")
strikes = {}
PRIEST.loopTick()
check(#strikes == 1 and strikes[1].target == foe and strikes[1].min == -17, "sojusznik z celem ciagnie 4.4% Retribution")
eq(PRIEST.retributionOf(zealot), 392, "zuzyte 2% licznika")
ally.target = nil
world[foe.id] = nil
resetAll()

-- ---------------------------------------------------------------- Wrath
local castWrath = loadSpell("wrath.lua")
local w1, w2 = newMonster(104, 102), newMonster(105, 100, false)
strikes = {}
castWrath(zealot, nil)
eq(PRIEST.distance(w1:getPosition(), zealot:getPosition()), 1, "wrog przyciagniety obok Zealota")
eq(w2.pos.x, 105, "boss (pushable=0) zostaje")
eq(#strikes, 2, "obaj obrywaja")
world[w1.id], world[w2.id] = nil, nil
resetAll()

-- ---------------------------------------------------------------- Fanaticism
local castVow = loadSpell("fanaticism.lua")
castVow(zealot, nil)
zealot.health = 500
eq((PRIEST.onHealthChange(zealot, nil, 200, COMBAT_HEALING, 0, COMBAT_HEALING, ORIGIN_NONE)), 0, "w slubie nic nie leczy")
PRIEST.onHealthChange(zealot, nil, 100, COMBAT_PHYSICALDAMAGE, 0, COMBAT_HOLYDAMAGE, ORIGIN_MELEE)
eq(PRIEST.retributionOf(zealot), 200, "Retribution podwojnie")
advance(8000)
eq(PRIEST.retributionOf(zealot), 200, "bez zaniku w slubie")
advance(4000)
eq(zealot.health, 500 + 70, "koniec slubu leczy 35% zebranej")
resetAll()

-- ---------------------------------------------------------------- Penance
local castPenance = loadSpell("penance.lua")
ally.conds[condKey(CONDITION_POISON, 0)] = Condition(CONDITION_POISON)
check(castPenance(zealot, nil), "Penance rzucony")
eq(zealot.health, 900, "poswiecone 10% maksymalnego zycia")
eq(PRIEST.retributionOf(zealot), 200, "zycie x2 w Retribution")
eq(ally.conds[condKey(CONDITION_POISON, 0)], nil, "sojusznik oczyszczony")
eq((PRIEST.onHealthChange(ally, nil, 30, COMBAT_PHYSICALDAMAGE, 0, COMBAT_HOLYDAMAGE, ORIGIN_CONDITION)), 0, "tyk warunku zablokowany w ochronie")
advance(1300)
eq((PRIEST.onHealthChange(ally, nil, 30, COMBAT_PHYSICALDAMAGE, 0, COMBAT_HOLYDAMAGE, ORIGIN_CONDITION)), 30, "po 1.2 s ochrona mija")
resetAll()

-- ---------------------------------------------------------------- Conviction
zealot.points[2711] = 10
eq(PRIEST.retributionMax(zealot), 600, "Conviction: maksimum 60% zycia")
PRIEST.addRetribution(zealot, 600)
advance(5000)
eq(PRIEST.retributionOf(zealot), 570, "zanik o 50% wolniejszy (60 -> 30 na sekunde)")
zealot.points[2711] = nil
resetAll()

-- ---------------------------------------------------------------- Holy War (dzwon)
local castWar = loadSpell("holy_war.lua")
castWar(zealot, nil)
clickAt(102, 101)
check(PRIEST.holyWarBell(zealot) ~= nil, "dzwon postawiony")
eq(zealot.mana, 930, "Holy War: 70 many")
PRIEST.onHealthChange(ally, nil, 500, COMBAT_PHYSICALDAMAGE, 0, COMBAT_HOLYDAMAGE, ORIGIN_MELEE)
eq(PRIEST.retributionOf(zealot), 110, "22% obrazen sojusznika przy dzwonie w Retribution")
local near = newMonster(103, 100)
strikes = {}
PRIEST.addRetribution(zealot, 1000)
eq(PRIEST.retributionOf(zealot), 0, "pelny licznik - dzwon bije i zuzywa Retribution")
check(#strikes >= 1 and strikes[1].min == -200, "wybuch 50% maksimum przy sojusznikach")
world[near.id] = nil
TOTEMS.remove(PRIEST.holyWarBell(zealot))
check(PRIEST.holyWarBell(zealot) == nil, "dzwon zdjety")
resetAll()

-- ---------------------------------------------------------------- Burning Saint
local castSaint = loadSpell("burning_saint.lua")
ally.health = 400
check(castSaint(zealot, nil), "Burning Saint rzucony")
eq(zealot.health, 700, "poswiecone 30% obecnego zycia")
eq(ally.health, 1000, "druzyna leczona 200% poswieconego")
check(PRIEST.retributionMax(zealot) == math.huge, "bez limitu Retribution")
PRIEST.onHealthChange(zealot, nil, 300, COMBAT_PHYSICALDAMAGE, 0, COMBAT_HOLYDAMAGE, ORIGIN_MELEE)
eq(PRIEST.retributionOf(zealot), 400 + 600, "poswiecenie przed swietoscia w limicie, potem przyrost x2 bez limitu")
local burnt = newMonster(102, 101)
strikes = {}
advance(10500)
check(#strikes == 1 and strikes[1].min == -1100, "wybuch 110% zgromadzonej Retribution: " .. #strikes .. " " .. tostring(strikes[1] and strikes[1].min))
eq(PRIEST.retributionOf(zealot), 0, "licznik wypuszczony")
world[burnt.id] = nil
resetAll()

print(string.format("priest_spells: %d sprawdzen, %d bledow", checks, failures))
os.exit(failures == 0 and 0 or 1)
