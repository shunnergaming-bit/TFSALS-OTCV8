-- Migracja numerow storage (lib/core/storage_migration.lua), audyt 26.11.2026, znaleziska 04-01 i 09-04.
-- Laduje PRAWDZIWE pliki serwera (storages, creed, fate, spelltree, storage_migration) na atrapie gracza.
--   cd ~/tfs1098/server && lua5.4 tests/storage_migration.lua

local checks, failures = 0, 0
local function check(cond, label)
	checks = checks + 1
	if not cond then
		failures = failures + 1
		print("FAIL: " .. label)
	end
end
local function eq(a, b, label)
	check(a == b, string.format("%s (jest %s, ma byc %s)", label, tostring(a), tostring(b)))
end

-- === atrapy silnika (jak w audit_w01_storage_collision.lua) ===
CONDITION_ATTRIBUTES, CONDITION_REGENERATION, CONDITIONID_DEFAULT = 1, 2, -1
CONDITION_PARAM_TICKS, CONDITION_PARAM_SUBID = 1, 2
CONDITION_PARAM_SKILL_FIST, CONDITION_PARAM_SKILL_MELEE, CONDITION_PARAM_SKILL_DISTANCE = 10, 11, 12
CONDITION_PARAM_STAT_MAGICPOINTS, CONDITION_PARAM_STAT_MAXHITPOINTS, CONDITION_PARAM_STAT_MAXMANAPOINTS = 13, 14, 15
CONDITION_PARAM_SPECIALSKILL_CRITICALHITCHANCE, CONDITION_PARAM_SPECIALSKILL_CRITICALHITAMOUNT = 20, 21
CONDITION_PARAM_SPECIALSKILL_LIFELEECHCHANCE, CONDITION_PARAM_SPECIALSKILL_LIFELEECHAMOUNT = 22, 23
CONDITION_PARAM_SPECIALSKILL_MANALEECHCHANCE, CONDITION_PARAM_SPECIALSKILL_MANALEECHAMOUNT = 24, 25
CONDITION_PARAM_HEALTHGAIN, CONDITION_PARAM_HEALTHTICKS, CONDITION_PARAM_MANAGAIN, CONDITION_PARAM_MANATICKS = 30, 31, 32, 33
SKULL_BLACK = 5
SKILL_POINTS = {bonusPerPoint = 5}
Player = {}
Game = {getPlayers = function() return {} end}
function Condition() return {setParameter = function() end} end
function Vocation(id) return {getId = function() return id end, getDemotion = function() return nil end, getName = function() return 'v' .. id end} end

dofile('data/lib/core/storages.lua')
dofile('data/lib/core/storage_migration.lua')
dofile('data/lib/core/creed.lua')
dofile('data/lib/core/creed_marauder.lua')
dofile('data/lib/core/fate.lua')
CREED.initializeFate()
dofile('data/lib/core/spelltree.lua')
RANGER = {storage = {growth = 77000, called = 77001}, legacyStorage = {growth = 72400, called = 72401}}

local logLines = {}
local realPrint = print
local function quiet(fn, ...)
	print = function(text) logLines[#logLines + 1] = tostring(text) end
	local results = {pcall(fn, ...)}
	print = realPrint
	assert(results[1], results[2])
	return table.unpack(results, 2)
end

local nextGuid = 0
local function fakePlayer(level, vocationId, storage)
	nextGuid = nextGuid + 1
	local p = {storage = storage or {}, guid = nextGuid, level = level, voc = vocationId, health = 1000, mana = 1000, packed = ''}
	local engine = {
		getStorageValue = function(self, key) return self.storage[key] or -1 end,
		setStorageValue = function(self, key, value) self.storage[key] = (value ~= -1) and value or nil end,
		getLevel = function(self) return self.level end,
		getGuid = function(self) return self.guid end,
		getId = function(self) return 0x10000000 + self.guid end,
		getName = function(self) return "Player " .. self.guid end,
		getVocation = function(self) return Vocation(self.voc) end,
		setVocation = function(self, vocation) self.voc = vocation:getId() end,
		getHealth = function(self) return self.health end,
		getMana = function(self) return self.mana end,
		getMaxHealth = function() return 1000 end,
		getMaxMana = function() return 1000 end,
		addHealth = function() end, addMana = function() end,
		addCondition = function() end, removeCondition = function() end,
		learnSpell = function() end, forgetSpell = function() end,
		setFateMods = function(self, packed) self.packed = packed end,
		getSkull = function() return 0 end,
	}
	return setmetatable(p, {__index = function(_, key) return Player[key] or engine[key] end})
end

local K = PlayerStorageKeys
local MARK = STORAGE_MIGRATION.marker
eq(MARK, 30068, "znacznik migracji z storages.lua")
eq(SPELL_TREE.storageTree, 74000, "nowy numer wyboru drzewka")
eq(SPELL_TREE.storageNodeBase, 74000, "nowa baza punktow czarow")
eq(SPELL_TREE.legacyStorageTree, 47000, "stary numer wyboru drzewka zapamietany")

-- pewne wezly Fate do rachunku: pierwsze niedarmowe wezly passive spoza numerow dwuznacznych
local sampleTree = CREED.getTree(fakePlayer(10, 1))
local mastery = CREED.findNode(sampleTree, 7000)
check(mastery ~= nil and not mastery.granted, "wezel 7000 istnieje w drzewku Fate")
local masteryCost = mastery.cost or 1
local certainNodes, certainCost = {}, 0
for _, node in ipairs(sampleTree) do
	if #certainNodes < 5 and not node.granted and CREED.poolOf(node) == "passive" and (node.id < 7000 or node.id > 7115) then
		certainNodes[#certainNodes + 1] = node
		certainCost = certainCost + (node.cost or 1)
	end
end
eq(#certainNodes, 5, "piec pewnych wezlow do testu")
local function own(storage, nodes)
	for _, node in ipairs(nodes) do storage[CREED.nodeStorageBase + node.id] = 1 end
	return storage
end
local function fateOwned(player, id)
	local node = CREED.findNode(CREED.getTree(player), id)
	return node ~= nil and player:hasCreedNode(node)
end
local warriorTrees = SPELL_TREE.trees[2]
local marauderTrees = SPELL_TREE.trees[1]
local warriorSpell = warriorTrees[1].nodes[1]
check(warriorSpell.id > 115, "czar Warriora lezy poza numerami Fate (id " .. warriorSpell.id .. ")")
eq(marauderTrees[1].nodes[1].id, 101, "pierwszy czar Juggernauta ma id 101")

-- ---------------------------------------------------------------- a. nowa postac
do
	local p = fakePlayer(20, 2)
	local plan = quiet(STORAGE_MIGRATION.ensure, p)
	check(plan ~= nil and #plan.sets == 0, "nowa postac: nic do przeniesienia")
	eq(p.storage[MARK], 1, "nowa postac: znacznik ustawiony")
	eq(quiet(STORAGE_MIGRATION.ensure, p), nil, "drugie wywolanie w sesji nic nie robi")
	STORAGE_MIGRATION.forget(p:getId())
	eq(quiet(STORAGE_MIGRATION.ensure, p), nil, "po relogu znacznik zatrzymuje migracje")
end

-- ---------------------------------------------------------------- b. sama kolizja: wybor drzewka czarow
do
	local level = 50
	local p = fakePlayer(level, 2, {[47000] = 1, [47000 + warriorSpell.id] = 4,
		[K.creedPointsLevel] = level, [K.creedPoints] = level - 1, [K.creedPointsSpent] = 0})
	check(fateOwned(p, 7000), "przed migracja: wybor drzewka czarow wyglada jak kupione mastery 7000")
	local plan = quiet(STORAGE_MIGRATION.ensure, p)
	eq(p.storage[74000], 1, "wybor drzewka przeniesiony")
	eq(p.storage[74000 + warriorSpell.id], 4, "punkty czaru przeniesione")
	eq(p.storage[47000], nil, "stary numer wyboru wyczyszczony")
	eq(p.storage[47000 + warriorSpell.id], nil, "stary numer czaru wyczyszczony")
	check(not fateOwned(p, 7000), "po migracji mastery 7000 nie jest juz 'posiadane'")
	eq(p:getCreedPoints("passive"), level - 1, "saldo Fate bez zmian (nic nie bylo placone)")
	eq(plan.fateCleared[1], 7000, "raport: wezel 7000 zdjety")
	eq(SPELL_TREE.chosen(p, warriorTrees), warriorTrees[1], "drzewko czarow dalej wybrane")
	eq(SPELL_TREE.points(p, warriorSpell), 4, "punkty czaru dalej sa")
	p:applyCreed()
	eq(CREED.modsOf(p).spellIncrease or 0, 0, "po migracji brak darmowego bonusu z mastery")
end

-- ---------------------------------------------------------------- c. Marauder: czary 101-112
do
	local level = 200
	local storage = {[47000] = 1, [K.creedPointsLevel] = level, [K.creedPoints] = level - 1}
	for id = 101, 112 do storage[47000 + id] = 3 end
	local p = fakePlayer(level, 1, storage)
	check(fateOwned(p, 7101) and fateOwned(p, 7112), "przed migracja: 12 falszywych mastery")
	local plan = quiet(STORAGE_MIGRATION.ensure, p)
	eq(#plan.fateCleared, 13, "zdjete 13 wezlow Fate (7000 i 7101-7112)")
	for id = 101, 112 do
		check(p.storage[74000 + id] == 3 and p.storage[47000 + id] == nil, "czar " .. id .. " przeniesiony")
	end
	check(not fateOwned(p, 7101) and not fateOwned(p, 7112), "po migracji bez falszywych mastery")
	eq(p:getCreedPoints("passive"), level - 1, "saldo bez zmian")
	eq(SPELL_TREE.spent(p, marauderTrees), 36, "36 punktow czarow jak przed migracja")
end

-- ---------------------------------------------------------------- d. prawdziwe mastery poza kolizja zostaje
do
	local level = 100
	local storage = own({[47000] = 2, [47008] = 1, [47050] = 2, [K.creedPointsLevel] = level}, certainNodes)
	local realCost = certainCost + (CREED.findNode(sampleTree, 7008).cost or 1) + (CREED.findNode(sampleTree, 7050).cost or 1)
	storage[K.creedPoints] = (level - 1) - realCost
	storage[K.creedPointsSpent] = realCost
	local p = fakePlayer(level, 2, storage)
	quiet(STORAGE_MIGRATION.ensure, p)
	check(fateOwned(p, 7008) and fateOwned(p, 7050), "mastery 7008 i 7050 (poza kolizja) zostaja")
	eq(p.storage[47050], 2, "numer efektu mastery nietkniety")
	check(not fateOwned(p, 7000), "niezaplacone 7000 zdjete")
	eq(p.storage[74000], 2, "wybor drzewka przeniesiony")
	eq(p:getCreedPoints("passive"), (level - 1) - realCost, "saldo bez zmian")
	eq(p.storage[K.creedPointsSpent], realCost, "licznik wydanych bez zmian")
end

-- ---------------------------------------------------------------- e. dwuznaczne, ale zaplacone: zostaje w obu systemach
do
	local level = 100
	local storage = own({[47000] = 2, [K.creedPointsLevel] = level}, certainNodes)
	storage[K.creedPoints] = (level - 1) - certainCost - masteryCost -- z salda zeszlo o cene mastery wiecej
	storage[K.creedPointsSpent] = certainCost + masteryCost
	local p = fakePlayer(level, 2, storage)
	local plan = quiet(STORAGE_MIGRATION.ensure, p)
	check(fateOwned(p, 7000), "zaplacone mastery 7000 zostaje")
	eq(p.storage[47000], 2, "jego numer efektu zostaje pod starym numerem")
	eq(p.storage[74000], 2, "ta sama wartosc trafia tez do drzewka czarow")
	eq(plan.fateKept[1], 7000, "raport: wezel 7000 zachowany")
	eq(p:getCreedPoints("passive"), (level - 1) - certainCost - masteryCost, "saldo bez zmian")
	eq(p.storage[K.creedPointsSpent], certainCost + masteryCost, "licznik bez zmian")
end

-- ---------------------------------------------------------------- f. czesciowo zaplacone: zdjete, punkty wracaja
do
	local level = 100
	local storage = own({[47000] = 2, [47101] = 3, [K.creedPointsLevel] = level}, certainNodes)
	local node7101 = CREED.findNode(sampleTree, 7101)
	local ambiguousCost = masteryCost + (node7101.cost or 1)
	storage[K.creedPoints] = (level - 1) - certainCost - 1 -- zaplacony tylko jeden z dwoch
	storage[K.creedPointsSpent] = certainCost + 1
	local p = fakePlayer(level, 1, storage)
	local plan = quiet(STORAGE_MIGRATION.ensure, p)
	check(not fateOwned(p, 7000) and not fateOwned(p, 7101), "nie da sie wskazac zaplaconego: oba zdjete")
	eq(plan.refunded.passive, 1, "raport: 1 punkt zwrocony")
	eq(p:getCreedPoints("passive"), (level - 1) - certainCost, "zaplacony punkt wraca na saldo")
	eq(p.storage[K.creedPointsSpent], certainCost, "licznik wydanych = cena pewnych wezlow")
	eq(p.storage[74101], 3, "punkty czaru 101 przeniesione")
	check(ambiguousCost >= 2, "dwa dwuznaczne wezly w tym przypadku")
end

-- ---------------------------------------------------------------- g. licznik wydanych liczyl falszywy wezel
do
	local level = 100
	local storage = own({[47000] = 3, [K.creedPointsLevel] = level}, certainNodes)
	storage[K.creedPoints] = (level - 1) - certainCost
	storage[K.creedPointsSpent] = certainCost + masteryCost -- licznik zalozony, gdy 7000 "bylo" juz posiadane
	local p = fakePlayer(level, 2, storage)
	quiet(STORAGE_MIGRATION.ensure, p)
	eq(p.storage[K.creedPointsSpent], certainCost, "licznik nie odda przy resecie punktow za falszywy wezel")
	eq(p:getCreedPoints("passive"), (level - 1) - certainCost, "saldo bez zmian")
end

-- ---------------------------------------------------------------- h. wartosc niepoprawna dla drzewka czarow = mastery
do
	local p = fakePlayer(100, 2, {[47000] = 7, [K.creedPointsLevel] = 100, [K.creedPoints] = 99})
	local plan = quiet(STORAGE_MIGRATION.ensure, p)
	eq(p.storage[47000], 7, "wartosc 7 nie moze byc numerem drzewka: zostaje jako efekt mastery")
	eq(p.storage[74000], nil, "nic nie trafia do drzewka czarow")
	eq(#plan.fateCleared, 0, "nic nie zdjete")
end

-- ---------------------------------------------------------------- i. towarzysz Rangera
do
	local p = fakePlayer(30, 4, {[72400] = 20, [72401] = 0})
	quiet(STORAGE_MIGRATION.ensure, p)
	eq(p.storage[77000], 20, "Growth przeniesiony")
	eq(p.storage[77001], 0, "znacznik przywolania przeniesiony (takze 0)")
	check(p.storage[72400] == nil and p.storage[72401] == nil, "numery w zakresie petow zwolnione")
end

-- ---------------------------------------------------------------- j. migracja sama, przy pierwszym uzyciu
do
	local p = fakePlayer(50, 2, {[47000] = 1, [47000 + warriorSpell.id] = 2, [K.creedPointsLevel] = 50, [K.creedPoints] = 49})
	eq(quiet(SPELL_TREE.points, p, warriorSpell), 2, "SPELL_TREE.points czyta juz po migracji")
	eq(p.storage[MARK], 1, "znacznik ustawiony przez pierwsze czytanie")
	local q = fakePlayer(50, 2, {[47000] = 1, [K.creedPointsLevel] = 50, [K.creedPoints] = 49})
	quiet(q.applyCreed, q)
	eq(q.storage[MARK], 1, "applyCreed tez zaczyna od migracji")
	eq(CREED.modsOf(q).spellIncrease or 0, 0, "pierwsze przeliczenie Fate bez falszywego mastery")
	local r = fakePlayer(50, 2, {[47000] = 1, [K.creedPointsLevel] = 49, [K.creedPoints] = 48})
	quiet(r.syncCreedPoints, r)
	eq(r.storage[74000], 1, "syncCreedPoints tez zaczyna od migracji")
	check(#logLines > 0 and logLines[1]:find("%[STORAGE_MIGRATION%]") ~= nil, "migracja zostawia wiersz w logu serwera")
end

-- ---------------------------------------------------------------- k. blad w planie: zadnych zapisow
do
	local p = fakePlayer(50, 2, {[47000] = 1})
	local realPlan = STORAGE_MIGRATION.plan
	STORAGE_MIGRATION.plan = function() error("boom") end
	eq(quiet(STORAGE_MIGRATION.ensure, p), nil, "blad planu: ensure oddaje nil")
	STORAGE_MIGRATION.plan = realPlan
	eq(p.storage[MARK], nil, "blad planu: znacznik nieustawiony")
	eq(p.storage[47000], 1, "blad planu: dane nietkniete")
	STORAGE_MIGRATION.forget(p:getId())
	quiet(STORAGE_MIGRATION.ensure, p)
	eq(p.storage[74000], 1, "nastepne logowanie ponawia migracje")
end

-- ---------------------------------------------------------------- l. po migracji systemy sa rozdzielone
do
	local p = fakePlayer(60, 2, {[K.creedPointsLevel] = 60, [K.creedPoints] = 59})
	quiet(STORAGE_MIGRATION.ensure, p)
	SPELL_TREE.choose(p, warriorTrees, warriorTrees[2])
	check(not fateOwned(p, 7000), "wybor drzewka czarow nie tworzy mastery")
	p:setCreedNode(mastery, true, 2)
	SPELL_TREE.reset(p, warriorTrees)
	check(fateOwned(p, 7000), "reset drzewka czarow nie kasuje mastery")
	eq(SPELL_TREE.chosen(p, warriorTrees), nil, "reset drzewka czarow zdejmuje wybor")
end

print(string.format("storage_migration: %d sprawdzen, %d bledow", checks, failures))
if failures > 0 then
	os.exit(1)
end
