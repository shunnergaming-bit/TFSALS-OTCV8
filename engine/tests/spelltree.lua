-- Test logiki drzewek czarow (data/lib/core/spelltree.lua) na atrapie gracza.
-- Uruchamianie z katalogu serwera:  lua5.4 tests/spelltree.lua
local function fakeVocation(id)
	return {getId = function() return id end, getDemotion = function() return nil end}
end

local function fakePlayer(level, vocationId)
	local storage = {}
	return {
		getLevel = function() return level end,
		setLevel = function(_, value) level = value end,
		getVocation = function() return fakeVocation(vocationId) end,
		getStorageValue = function(_, key) return storage[key] or -1 end,
		setStorageValue = function(_, key, value) storage[key] = value end,
	}
end

dofile('data/lib/core/spelltree.lua')

local passed, failed = 0, 0
local function check(label, condition)
	if condition then
		passed = passed + 1
	else
		failed = failed + 1
		print('BLAD: ' .. label)
	end
end

local trees = SPELL_TREE.trees[1]
local jug, chf = trees[1], trees[2]
local function node(tree, key)
	for _, n in ipairs(tree.nodes) do
		if n.key == key then return n end
	end
end

-- dane
check('3 drzewka Maraudera', #trees == 3)
for _, tree in ipairs(trees) do
	check(tree.name .. ': 12 czarow', #tree.nodes == 12)
end
local ids = {}
for _, tree in ipairs(trees) do
	for _, n in ipairs(tree.nodes) do
		check('unikalne id ' .. n.id, not ids[n.id])
		ids[n.id] = true
		check('storage czaru nie nachodzi na wybor drzewka', SPELL_TREE.storageNodeBase + n.id ~= SPELL_TREE.storageTree)
	end
end
check('Colossus wymaga dwoch czarow', #node(jug, 'l').requires == 2)

-- poziom 1: zero punktow
local p = fakePlayer(1, 1)
check('lvl 1: 0 punktow', SPELL_TREE.available(p) == 0)
check('lvl 1: brak punktow blokuje', SPELL_TREE.add(p, trees, node(jug, 'a')) ~= nil)

-- poziom 20: 19 punktow
p = fakePlayer(20, 1)
check('lvl 20: 19 punktow', SPELL_TREE.available(p) == 19)
check('wymaganie: Shield Bash bez Crushing Blow', SPELL_TREE.add(p, trees, node(jug, 'c')) ~= nil)
check('pierwszy punkt: Crushing Blow', SPELL_TREE.add(p, trees, node(jug, 'a')) == nil)
check('pierwszy punkt wybiera drzewko', SPELL_TREE.chosen(p, trees) == jug)
check('drugie drzewko zablokowane', SPELL_TREE.add(p, trees, node(chf, 'a')) ~= nil)
check('wybor innego drzewka odrzucony', SPELL_TREE.choose(p, trees, chf) ~= nil)
check('Shield Bash po Crushing Blow', SPELL_TREE.add(p, trees, node(jug, 'c')) == nil)
check('rzad lvl 24 zablokowany na lvl 20', SPELL_TREE.add(p, trees, node(jug, 'g')) ~= nil)

-- limit 10 w czarze
for _ = 1, 9 do SPELL_TREE.add(p, trees, node(jug, 'a')) end
check('Crushing Blow 10/10', SPELL_TREE.points(p, node(jug, 'a')) == 10)
check('11. punkt odrzucony', SPELL_TREE.add(p, trees, node(jug, 'a')) ~= nil)
check('wydane 11', SPELL_TREE.spent(p, trees) == 11)

-- zdejmowanie
check('nie zdejmie ostatniego punktu, gdy trzyma na nim Shield Bash',
	SPELL_TREE.remove(p, trees, node(jug, 'a')) == nil and SPELL_TREE.points(p, node(jug, 'a')) == 9)
for _ = 1, 8 do SPELL_TREE.remove(p, trees, node(jug, 'a')) end
check('ostatni punkt zablokowany', SPELL_TREE.remove(p, trees, node(jug, 'a')) ~= nil)
check('Shield Bash do zera', SPELL_TREE.remove(p, trees, node(jug, 'c')) == nil)
check('teraz Crushing Blow do zera', SPELL_TREE.remove(p, trees, node(jug, 'a')) == nil)
check('wybor zostaje po zdjeciu punktow', SPELL_TREE.chosen(p, trees) == jug)

-- pula punktow sie konczy
p = fakePlayer(5, 1)
for _ = 1, 4 do SPELL_TREE.add(p, trees, node(jug, 'b')) end
check('lvl 5: 4 punkty wydane', SPELL_TREE.spent(p, trees) == 4)
check('piaty punkt odrzucony', SPELL_TREE.add(p, trees, node(jug, 'b')) ~= nil)

-- reset
SPELL_TREE.reset(p, trees)
check('reset zeruje punkty', SPELL_TREE.spent(p, trees) == 0)
check('reset zdejmuje wybor', SPELL_TREE.chosen(p, trees) == nil)
check('po resecie inne drzewko', SPELL_TREE.add(p, trees, node(chf, 'a')) == nil and SPELL_TREE.chosen(p, trees) == chf)

-- wybor przez naglowek, bez punktow
p = fakePlayer(10, 1)
check('wybor naglowkiem', SPELL_TREE.choose(p, trees, chf) == nil and SPELL_TREE.chosen(p, trees) == chf)
check('po wyborze naglowkiem obce drzewko zablokowane', SPELL_TREE.add(p, trees, node(jug, 'a')) ~= nil)

-- stan dla klienta
local state = SPELL_TREE.buildState(p)
check('stan: 3 drzewka', #state.trees == 3)
check('stan: wybrane chieftain', state.chosen == 'chieftain')
check('stan: canAdd tylko w wybranym drzewku', state.trees[2].nodes[1].canAdd and not state.trees[1].nodes[1].canAdd)
check('stan: wymagania jako id', state.trees[1].nodes[12].requires[1] == node(jug, 'j').id)

-- wszystkie wokacje bazowe: dane zgodne z vocations.xml
local vocations = {}
for tag in io.open('data/XML/vocations.xml'):read('*a'):gmatch('<vocation%s[^>]*>') do
	local id = tonumber(tag:match('%sid="(%d+)"'))
	if id then
		vocations[id] = {name = tag:match('%sname="([^"]+)"'), fromvoc = tonumber(tag:match('%sfromvoc="(%d+)"'))}
	end
end
local allIds = {}
for base = 1, 9 do
	local vocTrees = SPELL_TREE.trees[base]
	check('wokacja ' .. base .. ': ma drzewka', vocTrees ~= nil)
	if vocTrees then
		check(vocations[base].name .. ': 3 drzewka', #vocTrees == 3)
		local names = {}
		for t, tree in ipairs(vocTrees) do
			local voc = vocations[tree.subclass]
			check(tree.name .. ': podklasa istnieje w vocations.xml', voc ~= nil)
			check(tree.name .. ': nazwa jak w vocations.xml', voc and voc.name == tree.name)
			check(tree.name .. ': podklasa wokacji ' .. base, voc and voc.fromvoc == base)
			check(tree.name .. ': 12 czarow', #tree.nodes == 12 and #tree.spells == 12)
			check(tree.name .. ': opis', type(tree.info) == 'string' and #tree.info > 0)
			if base > 1 then
				check(tree.name .. ': idBase po kolei', tree.idBase == (base - 1) * 300 + t * 100)
			end
			for _, n in ipairs(tree.nodes) do
				check('id ' .. n.id .. ' unikalne w calym serwerze', not allIds[n.id])
				allIds[n.id] = true
				check(n.name .. ': nazwa unikalna w wokacji', not names[n.name])
				names[n.name] = true
				-- zakres 74000-76999 (storages.lua); do 26.11.2026 bylo 47000+ i nachodzilo na wezly Fate
				check('storage ' .. n.id .. ' w zakresie 74001-76999',
					SPELL_TREE.storageNodeBase + n.id > SPELL_TREE.storageTree and SPELL_TREE.storageNodeBase + n.id < 77000)
			end
		end
	end
end

-- przyklad innej wokacji niz Marauder
p = fakePlayer(20, 9)
local priest = SPELL_TREE.treesFor(p)
check('Priest: 3 drzewka', priest and #priest == 3)
check('Priest: punkt w Holy Light', SPELL_TREE.add(p, priest, priest[1].nodes[1]) == nil and SPELL_TREE.chosen(p, priest) == priest[1])
check('Priest: Oracle zablokowany po wyborze Seraph', SPELL_TREE.add(p, priest, priest[2].nodes[1]) ~= nil)

-- wokacja bez drzewek (None)
p = fakePlayer(20, 0)
check('None: brak drzewek', SPELL_TREE.treesFor(p) == nil and #SPELL_TREE.buildState(p).trees == 0)

print(string.format('%d/%d sprawdzen OK', passed, passed + failed))
os.exit(failed == 0 and 0 or 1)
