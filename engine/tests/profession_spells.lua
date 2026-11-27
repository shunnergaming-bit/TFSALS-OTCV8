-- Test wspolnej bazy czarow profesji (lib/core/profession_spells.lua) i totemow (lib/core/totems.lua)
-- na atrapie silnika: bramka czarow drzewka (onSpellCheck), legacy spellid sztandarow, castInfo dla
-- paska akcji, refresh (pasywy + gaszenie aur bez punktow), haki obrazen (gracz, totem, ofiara),
-- totemy (limit, zastepowanie, wygasanie, smycz), wczytywanie modulow profesji.
--   cd ~/tfs1098/server && lua5.4 tests/profession_spells.lua

local checks, failures = 0, 0
local function check(cond, label)
	checks = checks + 1
	if not cond then
		failures = failures + 1
		print("BLAD: " .. label)
	end
end

local clock = 1000000
os.mtime = function() return clock end

COMBAT_NONE, COMBAT_HEALING, COMBAT_PHYSICALDAMAGE, COMBAT_FIREDAMAGE = 0, 1, 2, 3
ORIGIN_SPELL, ORIGIN_MELEE = 2, 3
CONDITION_ATTRIBUTES, CONDITIONID_DEFAULT = 10, 0
CONDITION_PARAM_SUBID, CONDITION_PARAM_TICKS, CONDITION_PARAM_STAT_MAXMANAPOINTSPERCENT = 1, 2, 3
CONDITION_PARAM_SKILL_FIST = 4
MESSAGE_STATUS_SMALL = 1
CONST_ME_POFF, CONST_ME_MAGIC_GREEN, CONST_ME_NONE = 1, 2, 0
TILESTATE_PROTECTIONZONE = 1

function Condition(kind, id)
	return {kind = kind, id = id, params = {},
		setParameter = function(self, k, v) self.params[k] = v end}
end

-- Pozycje i stwory ------------------------------------------------------
local function pos(x, y, z)
	return {x = x, y = y, z = z or 7,
		sendMagicEffect = function() end,
		sendDistanceEffect = function() end,
		isSightClear = function() return true end}
end

local creatures = {}
local nextId = 0x40000000

local function newCreature(kind, x, y)
	nextId = nextId + 1
	local c = {cid = nextId, kind = kind, position = pos(x, y), health = 100, maxHealth = 100}
	c.getId = function() return c.cid end
	c.getPosition = function() return c.position end
	c.isPlayer = function() return kind == "player" end
	c.isMonster = function() return kind == "monster" end
	c.getPlayer = function() return kind == "player" and c or nil end
	c.getMaster = function() return c.master end
	c.setMaster = function(_, m) c.master = m end
	c.getMaxHealth = function() return c.maxHealth end
	c.setMaxHealth = function(_, v) c.maxHealth = v end
	c.addHealth = function(_, v) c.health = math.min(c.maxHealth, c.health + v) end
	c.rename = function(_, n) c.name = n end
	c.setOutfit = function(_, o) c.outfit = o end
	c.remove = function() creatures[c.cid] = nil; c.removed = true end
	creatures[c.cid] = c
	return c
end

local function newPlayer(vocationId, x, y)
	local p = newCreature("player", x or 100, y or 100)
	p.maxHealth, p.health = 1000, 1000
	p.vocation = vocationId
	p.conditions, p.messages, p.storage = {}, {}, {}
	p.getVocation = function() return {getId = function() return p.vocation end} end
	p.sendTextMessage = function(_, _, text) p.messages[#p.messages + 1] = text end
	p.addCondition = function(_, c) p.conditions[c.params[CONDITION_PARAM_SUBID]] = c end
	p.removeCondition = function(_, kind, id, subId)
		assert(kind == CONDITION_ATTRIBUTES and id == CONDITIONID_DEFAULT)
		p.conditions[subId] = nil
	end
	return p
end

function Creature(cid) return creatures[cid] end
function Player(cid) local c = creatures[cid]; return c and c.kind == "player" and c or nil end
function Tile(position) return {hasFlag = function() return position.pz == true end} end

local spectators = {}
Game = {
	getSpectators = function() return spectators end,
	createMonster = function(name, position)
		if position.blocked then return nil end
		local m = newCreature("monster", position.x, position.y)
		m.monsterName = name
		return m
	end,
}

local events = {}
function addEvent(fn, delay, ...) events[#events + 1] = {fn = fn, args = {...}}; return #events end
local function runEvents()
	local list = events
	events = {}
	for _, e in ipairs(list) do e.fn(table.unpack(e.args)) end
end

local combats = {}
function doTargetCombat(cid, target, type, min, max, effect, origin)
	combats[#combats + 1] = {cid = cid, target = target, type = type, min = min, max = max,
		striking = TOTEMS.striking}
	return true
end

-- Drzewko: wokacja 1 ma wezly 101 (aktywny) i 105 (pasyw), wokacja 2 ma sztandar 602.
local points = {}
SPELL_TREE = {maxPoints = 10}
local trees = {
	[1] = {{nodes = {{id = 101, name = "Crushing Blow"}, {id = 105, name = "Stone Hide"}, {id = 102, name = "Iron Skin"}}}},
	[2] = {{nodes = {{id = 602, name = "War Banner"}}}},
}
function SPELL_TREE.treesFor(player) return trees[player.vocation] end
function SPELL_TREE.findNode(list, id)
	for _, tree in ipairs(list or {}) do
		for _, node in ipairs(tree.nodes) do
			if node.id == id then return node end
		end
	end
end
function SPELL_TREE.points(player, node) return points[node.id] or 0 end

AURAS = {on = {}}
function AURAS.isActive(player, name) return AURAS.on[name] == true end
function AURAS.disable(player, name) AURAS.on[name] = nil end

-- Czary w silniku (Spell(nazwa)).
local engineSpells = {
	["Crushing Blow"] = {id = 10101, words = "crushing blow", mana = 10, cooldown = 2000, group = 1, enabled = true},
	["War Banner"] = {id = 210, words = "war banner", mana = 0, cooldown = 1000, group = 3, enabled = true},
	["Stone Hide"] = {id = 99, words = "exura", mana = 20, cooldown = 1000, group = 2, enabled = true}, -- stary czar o tej nazwie
}
function Spell(name)
	local s = engineSpells[name]
	if not s then return nil end
	return {
		id = function() return s.id end, name = function() return name end,
		words = function() return s.words end, mana = function() return s.mana end,
		cooldown = function() return s.cooldown end, group = function() return s.group end,
		isEnabled = function() return s.enabled end,
	}
end

dofile("data/lib/core/profession_spells.lua")
dofile("data/lib/core/totems.lua")

-- Modul testowy ---------------------------------------------------------
local calls = {}
PROFESSION_SPELLS.register({
	key = "testprof", vocations = {[1] = true, [10] = true},
	refresh = function(player)
		calls.refresh = (calls.refresh or 0) + 1
		if PROFESSION_SPELLS.knows(player, 105) then
			PROFESSION_SPELLS.setPassive(player, 10105, {[CONDITION_PARAM_STAT_MAXMANAPOINTSPERCENT] = 110})
		else
			PROFESSION_SPELLS.clearPassive(player, 10105)
		end
	end,
	onDealDamage = function(player, target, p, pt, s, st, origin, source)
		calls.deal = {player = player, target = target, source = source}
		return p * 2, pt, s, st
	end,
	onTakeDamage = function(player, attacker, p, pt, s, st)
		calls.take = {player = player, attacker = attacker}
		return math.floor(p / 2), pt, s, st
	end,
	onKill = function(player, target) calls.kill = target end,
	forget = function(id) calls.forget = id end,
})

local hero = newPlayer(1)
local other = newPlayer(3)

-- Bramka czarow drzewka -------------------------------------------------
check(PROFESSION_SPELLS.treeIdOf(10101) == 101, "treeIdOf 10101")
check(PROFESSION_SPELLS.treeIdOf(210) == 602, "treeIdOf sztandaru")
check(PROFESSION_SPELLS.treeIdOf(80) == nil, "stary czar Tibii poza drzewkiem")
check(PROFESSION_SPELLS.spellIdOf(602) == 210 and PROFESSION_SPELLS.spellIdOf(101) == 10101, "spellIdOf")
check(PROFESSION_SPELLS.checkCast(hero, Spell("Crushing Blow")) == false, "bez punktu czar sie nie rzuca")
check(hero.messages[#hero.messages]:find("Spells window") ~= nil, "komunikat o oknie Spells")
points[101] = 1
check(PROFESSION_SPELLS.checkCast(hero, Spell("Crushing Blow")) == true, "z punktem czar sie rzuca")
check(PROFESSION_SPELLS.checkCast(hero, {id = function() return 80 end}) == true, "stare czary bez zmian")
local warlord = newPlayer(2)
check(PROFESSION_SPELLS.checkCast(warlord, Spell("War Banner")) == false, "sztandar wymaga punktu")
points[602] = 2
check(PROFESSION_SPELLS.checkCast(warlord, Spell("War Banner")) == true, "sztandar z punktem")
check(PROFESSION_SPELLS.checkCast(other, Spell("War Banner")) == false, "inna wokacja nie ma wezla")

-- castInfo (Assign Spell) ------------------------------------------------
local info = PROFESSION_SPELLS.castInfo(101, "Crushing Blow")
check(info and info.sid == 10101 and info.words == "crushing blow" and info.mana == 10 and info.cd == 2000 and info.group == 1, "castInfo aktywnego czaru")
check(PROFESSION_SPELLS.castInfo(105, "Stone Hide") == nil, "stary czar o tej samej nazwie to nie czar drzewka")
check(PROFESSION_SPELLS.castInfo(110, "Unstoppable Charge") == nil, "czar bez wpisu w spells.xml")
check(PROFESSION_SPELLS.castInfo(602, "War Banner").sid == 210, "castInfo sztandaru")
engineSpells["Crushing Blow"].enabled = false
check(PROFESSION_SPELLS.castInfo(101, "Crushing Blow") == nil, "wylaczony czar nie trafia na liste")
engineSpells["Crushing Blow"].enabled = true

-- refresh: pasywy i aury -------------------------------------------------
PROFESSION_SPELLS.refresh(hero)
check(hero.conditions[10105] == nil, "pasyw bez punktu zdjety")
points[105] = 3
PROFESSION_SPELLS.refresh(hero)
check(hero.conditions[10105] and hero.conditions[10105].params[CONDITION_PARAM_TICKS] == -1, "pasyw nalozony na stale")
AURAS.on["Iron Skin"] = true
PROFESSION_SPELLS.refresh(hero)
check(AURAS.on["Iron Skin"] == nil, "aura bez punktu gasnie")
points[102] = 1
AURAS.on["Iron Skin"] = true
PROFESSION_SPELLS.refresh(hero)
check(AURAS.on["Iron Skin"] == true, "aura z punktem zostaje")
points[105] = 0
PROFESSION_SPELLS.refresh(hero)
check(hero.conditions[10105] == nil, "pasyw zdjety po resecie punktow")
PROFESSION_SPELLS.refresh(other) -- wokacja bez modulu: nic sie nie sypie

-- rezerwacja many ---------------------------------------------------------
PROFESSION_SPELLS.reserveMana(hero, 102, 15)
check(hero.conditions[40102].params[CONDITION_PARAM_STAT_MAXMANAPOINTSPERCENT] == 85, "rezerwacja 15%")
PROFESSION_SPELLS.releaseMana(hero, 102)
check(hero.conditions[40102] == nil, "zwolnienie rezerwacji")

-- haki obrazen ------------------------------------------------------------
local monster = newCreature("monster", 101, 100)
local p, pt, s, st = PROFESSION_SPELLS.onHealthChange(monster, hero, 50, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE)
check(p == 100 and calls.deal.player == hero and calls.deal.target == monster, "onDealDamage gracza")
p = PROFESSION_SPELLS.onHealthChange(hero, monster, 50, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE)
check(p == 25 and calls.take.player == hero, "onTakeDamage gracza")
p = PROFESSION_SPELLS.onHealthChange(monster, hero, 30, COMBAT_HEALING, 0, COMBAT_NONE, ORIGIN_SPELL)
check(p == 30, "leczenie bez zmian")
local pet = newCreature("monster", 102, 100)
pet.master = hero
calls.deal = nil
p = PROFESSION_SPELLS.onHealthChange(monster, pet, 10, COMBAT_FIREDAMAGE, 0, COMBAT_NONE, ORIGIN_SPELL)
check(p == 20 and calls.deal.player == hero and calls.deal.source == pet, "trafienie przywolania liczy sie wlascicielowi")
calls.deal = nil
p = PROFESSION_SPELLS.onHealthChange(monster, other, 10, COMBAT_FIREDAMAGE, 0, COMBAT_NONE, ORIGIN_SPELL)
check(p == 10 and calls.deal == nil, "gracz bez modulu bez zmian")
PROFESSION_SPELLS.onKill(pet, monster)
check(calls.kill == monster, "zabicie przez przywolanie trafia do wlasciciela")

-- audyt 07-03: wlasciciel w strefie ochronnej nie zadaje obrazen (takze totemem i przywolaniem)
TILESTATE_PROTECTIONZONE = TILESTATE_PROTECTIONZONE or 1
local heroInPz, heroAccess = true, false
hero.getTile = function() return {hasFlag = function(_, flag) return flag == TILESTATE_PROTECTIONZONE and heroInPz end} end
hero.getGroup = function() return {getAccess = function() return heroAccess end} end
calls.deal = nil
p, pt, s, st = PROFESSION_SPELLS.onHealthChange(monster, hero, 50, COMBAT_PHYSICALDAMAGE, 7, COMBAT_FIREDAMAGE, ORIGIN_SPELL)
check(p == 0 and s == 0 and pt == COMBAT_PHYSICALDAMAGE and st == COMBAT_FIREDAMAGE, "gracz w PZ: obrazenia wyzerowane")
check(calls.deal == nil, "gracz w PZ: hak onDealDamage profesji nie jest wolany")
p = PROFESSION_SPELLS.onHealthChange(monster, pet, 10, COMBAT_FIREDAMAGE, 0, COMBAT_NONE, ORIGIN_SPELL)
check(p == 0, "gracz w PZ: jego przywolanie nie zadaje obrazen")
p = PROFESSION_SPELLS.onHealthChange(monster, hero, 30, COMBAT_HEALING, 0, COMBAT_NONE, ORIGIN_SPELL)
check(p == 30, "gracz w PZ: leczenie przechodzi")
p = PROFESSION_SPELLS.onHealthChange(hero, monster, 50, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE)
check(p == 25, "gracz w PZ: obrazenia otrzymywane licza sie jak dotad")
p = PROFESSION_SPELLS.onHealthChange(monster, other, 10, COMBAT_FIREDAMAGE, 0, COMBAT_NONE, ORIGIN_SPELL)
check(p == 10, "strefa jednego gracza nie dotyczy innego atakujacego")
heroAccess = true
p = PROFESSION_SPELLS.onHealthChange(monster, hero, 50, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE)
check(p == 100, "postac z dostepem GM zadaje obrazenia takze ze strefy")
heroAccess, heroInPz = false, false
p = PROFESSION_SPELLS.onHealthChange(monster, hero, 50, COMBAT_PHYSICALDAMAGE, 0, COMBAT_NONE, ORIGIN_MELEE)
check(p == 100, "poza strefa obrazenia wracaja")
hero.getTile, hero.getGroup = nil, nil

-- wrogowie ---------------------------------------------------------------
check(PROFESSION_SPELLS.isEnemy(hero, monster) == true, "potwor to wrog")
check(PROFESSION_SPELLS.isEnemy(hero, pet) == false, "przywolanie gracza to nie wrog")
check(PROFESSION_SPELLS.isEnemy(hero, other) == false, "gracz to nie wrog bez allowPlayers")
check(PROFESSION_SPELLS.isEnemy(hero, other, true) == true, "gracz z allowPlayers")
check(PROFESSION_SPELLS.isEnemy(hero, hero) == false, "sam sobie nie wrogiem")
spectators = {monster, pet, other, hero}
check(#PROFESSION_SPELLS.enemiesAround(hero, hero:getPosition(), 3) == 1, "enemiesAround")
local tileCalls = 0
local realTile = Tile
Tile = function(position) tileCalls = tileCalls + 1 return {getCreatures = function() return {monster} end, hasFlag = function() return false end} end
check(#PROFESSION_SPELLS.enemiesAround(hero, monster:getPosition(), 0) == 1 and tileCalls == 1, "promien 0 = jedna kratka (nie getSpectators)")
Tile = realTile

-- totemy -----------------------------------------------------------------
local ticks, removed = 0, {}
TOTEMS.define("test", {
	name = "Test Totem", outfit = {lookTypeEx = 1}, durationMs = 5000, intervalMs = 1000, lifePercent = 30,
	group = "testgroup", limit = function(owner) return owner.totemLimit or 1 end,
	onTick = function(totem, owner, entry)
		ticks = ticks + 1
		TOTEMS.strikeArea(totem, owner, 1, COMBAT_FIREDAMAGE, -10, -20)
	end,
	onRemove = function(totem, owner, entry, reason) removed[#removed + 1] = reason end,
})
local t1 = TOTEMS.place(hero, "test", pos(103, 100))
check(t1 and t1.master == hero and t1.name == "Test Totem" and t1.maxHealth == 300, "totem postawiony (30% zycia)")
check(TOTEMS.count(hero, "testgroup") == 1 and TOTEMS.isTotem(t1), "lista totemow")
local t2 = TOTEMS.place(hero, "test", pos(104, 100))
check(TOTEMS.count(hero) == 1 and t1.removed and removed[1] == "replaced", "limit 1: nowy zastepuje stary")
hero.totemLimit = 2
local t3 = TOTEMS.place(hero, "test", pos(105, 100))
check(TOTEMS.count(hero) == 2, "limit 2")
local blocked = pos(106, 100); blocked.blocked = true
local none, why = TOTEMS.place(hero, "test", blocked)
check(none == nil and why:find("room"), "brak miejsca")
local pz = pos(107, 100); pz.pz = true
none, why = TOTEMS.place(hero, "test", pz)
check(none == nil and why:find("cannot"), "strefa ochronna")
local nearest = TOTEMS.nearest(hero, 10)
check(nearest and nearest.cid == t2.cid, "najblizszy totem")
spectators = {monster, pet}
combats = {}
runEvents()
check(ticks >= 2 and #combats >= 2 and combats[1].striking ~= nil and combats[1].cid == hero:getId(), "tick totemu trafia od wlasciciela")
check(TOTEMS.striking == nil, "striking wyczyszczony")
hero.position = pos(140, 100)
runEvents()
check(TOTEMS.count(hero) == 0 and removed[#removed] == "leash", "smycz: wlasciciel za daleko")
hero.position = pos(100, 100)
TOTEMS.place(hero, "test", pos(103, 100))
clock = clock + 6000
runEvents()
check(TOTEMS.count(hero) == 0 and removed[#removed] == "expired", "totem wygasa")
TOTEMS.place(hero, "test", pos(103, 100))
PROFESSION_SPELLS.forget(hero:getId())
check(TOTEMS.count(hero) == 0 and calls.forget == hero:getId(), "forget czysci totemy i stan modulow")

-- wczytywanie modulow ------------------------------------------------------
local loaded = {}
local realDofile = dofile
dofile = function(path) loaded[#loaded + 1] = path end
PROFESSION_SPELLS.loadModules("data/lib/core/")
dofile = realDofile
local hasMarauder = false
for _, path in ipairs(loaded) do
	if path:find("spells_marauder.lua") then hasMarauder = true end
end
check(hasMarauder, "loadModules wczytuje istniejace moduly")

print(string.format("%d/%d sprawdzen OK", checks - failures, checks))
os.exit(failures == 0 and 0 or 1)
