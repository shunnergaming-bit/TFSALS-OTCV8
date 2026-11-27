-- Test lib/core/pets.lua na atrapie gracza: posiadanie (storage, konto z dostepem), wybor i zdjecie
-- peta, pole wings outfitu, lista dla klienta (opcode 76), opoznione nalozenie po logowaniu,
-- odrzucanie zlych zadan i spojnosc z oferta sklepu.
--   cd server && lua5.4 tests/pets.lua
json = dofile("data/lib/compat/json.lua") or json

local passed, failed = 0, 0
local function check(name, condition)
	if condition then
		passed = passed + 1
	else
		failed = failed + 1
		print("FAIL: " .. name)
	end
end
local function eq(actual, expected, name)
	check(name .. " (jest " .. tostring(actual) .. ", ma byc " .. tostring(expected) .. ")", actual == expected)
end

local clock = 0
os.mtime = function() return clock end
local events = {}
function addEvent(fn, delay, ...)
	events[#events + 1] = {at = clock + (delay or 0), fn = fn, args = {...}}
end
local function run(ms)
	clock = clock + ms
	local due = {}
	for i = #events, 1, -1 do
		if events[i].at <= clock then
			due[#due + 1] = table.remove(events, i)
		end
	end
	for i = #due, 1, -1 do
		due[i].fn(table.unpack(due[i].args))
	end
end

local players = {}
function Player(id) return players[id] end
local function newPlayer(id, access, noWings)
	local p = {id = id, storage = {}, sent = {}, wings = 0, wingsCalls = 0}
	p.getId = function() return id end
	p.getGuid = function() return id end
	p.getGroup = function() return {getAccess = function() return access == true end} end
	p.getStorageValue = function(_, key) return p.storage[key] or -1 end
	p.setStorageValue = function(_, key, value) p.storage[key] = value end
	p.sendExtendedOpcode = function(_, opcode, buffer) p.sent[#p.sent + 1] = {opcode = opcode, data = json.decode(buffer)} end
	if not noWings then
		p.setWings = function(_, looktype) p.wings = looktype; p.wingsCalls = p.wingsCalls + 1 end
	end
	players[id] = p
	return p
end
local function last(p) return p.sent[#p.sent] and p.sent[#p.sent].data end
local function request(p, data) PETS.handleOpcode(p, type(data) == "string" and data or json.encode(data)) end

dofile("data/lib/core/pets.lua")

-- definicje
local count, looks, names = 0, {}, {}
for id, definition in pairs(PETS.definitions) do
	count = count + 1
	check("pet " .. id .. " ma unikalny looktype", not looks[definition.looktype])
	check("pet " .. id .. " ma unikalna nazwe", not names[definition.name])
	looks[definition.looktype], names[definition.name] = true, true
	check("pet " .. id .. " ma looktype z Honey", definition.looktype >= 1979 and definition.looktype <= 11028)
end
eq(count, 20, "20 petow")
eq(PETS.opcode, 76, "opcode 76")

-- zwykly gracz bez petow
local alice = newPlayer(1)
eq(#PETS.ownedList(alice), 0, "nowy gracz nie ma petow")
request(alice, {action = "list"})
eq(last(alice).action, "list", "odpowiedz list")
eq(#last(alice).pets, 0, "pusta lista dla klienta")
eq(last(alice).current, 0, "brak noszonego peta")
local done, message = PETS.set(alice, 3)
check("nie mozna zalozyc peta, ktorego sie nie ma", done == false and message == "You do not own this pet.")
eq(alice.wings, 0, "pole wings bez zmian")

-- kupiony pet
check("grant", PETS.grant(alice, 3))
check("grant nieistniejacego peta odrzucony", PETS.grant(alice, 500) == false)
check("ma peta 3", PETS.has(alice, 3) and not PETS.has(alice, 4))
request(alice, {action = "list"})
eq(#last(alice).pets, 1, "jeden pet na liscie")
eq(last(alice).pets[1].looktype, 10647, "looktype na liscie")
eq(last(alice).pets[1].name, "Dusk Bat", "nazwa na liscie")
clock = clock + 1000
request(alice, {action = "set", id = 3})
eq(alice.wings, 10647, "set: pole wings = looktype peta")
eq(alice.storage[PETS.storageCurrent], 3, "set: wybor zapisany w storage")
eq(last(alice).current, 3, "set: klient dostaje noszonego peta")
local calls = alice.wingsCalls
request(alice, {action = "set", id = 0})
eq(alice.wingsCalls, calls, "druga zmiana w 300 ms pominieta")
clock = clock + 300
request(alice, {action = "set", id = 4})
eq(alice.wings, 10647, "cudzy pet: bez zmian")
eq(last(alice).message, "You do not own this pet.", "cudzy pet: komunikat")
clock = clock + 300
request(alice, {action = "set", id = 0})
eq(alice.wings, 0, "id 0 zdejmuje peta")
eq(last(alice).current, 0, "po zdjeciu current = 0")

-- zle zadania
local sentBefore = #alice.sent
clock = clock + 300
request(alice, "not json")
request(alice, {action = "set", id = 1.5})
request(alice, {action = "set", id = -1})
request(alice, {action = "set", id = "3"})
request(alice, {action = "unknown"})
request(alice, string.rep("x", 300))
eq(#alice.sent, sentBefore, "zle zadania bez odpowiedzi")
eq(alice.wings, 0, "zle zadania nic nie zmieniaja")

-- logowanie: pet wraca ze storage z opoznieniem
alice.storage[PETS.storageCurrent] = 3
alice.wings = 0
PETS.onLogin(alice)
eq(alice.wings, 0, "onLogin nic nie wysyla od razu")
run(PETS.loginDelay)
eq(alice.wings, 10647, "pet wraca po opoznieniu")
local bob = newPlayer(2)
PETS.onLogin(bob)
eq(#events, 0, "gracz bez peta: bez zdarzenia")

-- odebranie noszonego peta zdejmuje go
check("revoke", PETS.revoke(alice, 3))
eq(alice.wings, 0, "revoke zdejmuje noszonego peta")
eq(PETS.current(alice), 0, "po revoke brak peta")

-- konto z dostepem ma wszystkie
local gm = newPlayer(5, true)
eq(#PETS.ownedList(gm), 20, "konto z dostepem ma wszystkie pety")
clock = clock + 1000
request(gm, {action = "set", id = 20})
eq(gm.wings, 10987, "GM zaklada peta bez kupowania")
eq(gm.storage[PETS.storageUnlockBase + 20], nil, "bez wpisu odblokowania")

-- stary silnik bez creature:setWings: wybor zapisuje sie, nic sie nie wywraca
local old = newPlayer(6, true, true)
check("stary silnik: set nie rzuca bledu", pcall(PETS.set, old, 1))
eq(old.storage[PETS.storageCurrent], 1, "stary silnik: wybor zapisany")

-- oferta sklepu: kazdy pet ma oferte, nazwy zgodne
GAME_SHOP_OFFERS = nil
dofile("data/lib/core/shop_offers.lua")
local offered = {}
for _, category in ipairs(GAME_SHOP_OFFERS) do
	for _, offer in ipairs(category.offers) do
		if offer.kind == "pet" then
			check("oferta " .. offer.id .. " wskazuje istniejacego peta", PETS.definitions[offer.pet] ~= nil)
			check("oferta " .. offer.id .. " nie dubluje peta", not offered[offer.pet])
			offered[offer.pet] = true
			eq(offer.title, PETS.definitions[offer.pet] and PETS.definitions[offer.pet].name, "nazwa oferty " .. offer.id)
		end
	end
end
for id in pairs(PETS.definitions) do
	check("pet " .. id .. " jest w sklepie", offered[id])
end

-- ================================================================ autoloot
-- Atrapy: rzadkosc, rodzaje przedmiotow, kratki z lootem i Player.pickupLoot.
RARITY = {
	tiers = {[0] = {name = "Common", color = "#c8c8c8"}, [1] = {name = "Magic", color = "#6a9bff"},
		[2] = {name = "Rare", color = "#b45ef7"}, [3] = {name = "Legendary", color = "#ffd24a"},
		[4] = {name = "Unique", color = "#d08a3c"}, [5] = {name = "Mythic Unique", color = "#3fdc84"}},
	of = function(item) return item.rarity or 0 end,
	tagsOf = function(itemType) return itemType.tags end,
}
local TYPES = {
	[100] = {tags = {weapon = true}}, [101] = {tags = {armor = true}}, [102] = {tags = {shield = true}},
	[103] = {tags = {jewel = true}}, [104] = {tags = {flask = true}}, [105] = {}, [106] = {}, [107] = {}, [108] = {},
}
function ItemType(id) return TYPES[id] or {} end
POTIONS = {typeOf = function(id) return id == 105 and {} or nil end}                 -- 105: mikstura bez rzadkosci
SOCKETS = {gemOf = function(id) return id == 106 and {} or nil end, isTool = function(id) return id == 107 end}
CORRUPTION = {flameId = 109}
DUNGEON = {isMap = function(item) return item.id == 108 end}
SCRAP = {pickupTime = 90, pickupRange = 4}
CONST_ANI_SMALLHOLY = 38

local tiles, missiles = {}, 0
local function key(x, y, z) return x .. ":" .. y .. ":" .. z end
function Position(x, y, z)
	return {x = x, y = y, z = z, sendDistanceEffect = function() missiles = missiles + 1 end}
end
function Tile(position)
	local items = tiles[key(position.x, position.y, position.z)]
	return items and {getItems = function() return items end} or nil
end
local nextLoot = 0
local function dropLoot(owner, x, y, id, rarity)
	nextLoot = nextLoot + 1
	local item = {id = id, rarity = rarity, lootId = nextLoot}
	item.getId = function() return id end
	item.getCustomAttribute = function(_, name) return name == "lootId" and item.lootId or nil end
	local k = key(x, y, 7)
	tiles[k] = tiles[k] or {}
	table.insert(tiles[k], item)
	PETS.onLootPlaced(owner.guid, item.lootId, {x = x, y = y, z = 7})
	return item
end
local function lootPlayer(id, guid, access)
	local p = newPlayer(id, access)
	p.guid, p.pos, p.bag, p.room = guid, {x = 100, y = 100, z = 7}, {}, 100
	p.getGuid = function() return guid end
	p.getPosition = function() return p.pos end
	p.pickupLoot = function(_, item)
		if #p.bag >= p.room then
			return false, "There is no room in your backpack."
		end
		p.bag[#p.bag + 1] = item
		for _, items in pairs(tiles) do
			for i = #items, 1, -1 do
				if items[i] == item then table.remove(items, i) end
			end
		end
		return true
	end
	players[guid] = p -- Player(guid) w silniku znajduje gracza takze po guid
	return p
end
local function has(p, item)
	for _, entry in ipairs(p.bag) do
		if entry == item then return true end
	end
	return false
end

-- ustawienia domyslne i widok dla okna
local cara = lootPlayer(10, 1010)
local view = PETS.autolootView(cara)
check("autoloot domyslnie wlaczony", view.enabled == true)
eq(view.minRarity, 0, "domyslny prog: Common")
eq(#view.kinds, 8, "8 rodzajow przedmiotow")
eq(#view.rarities, 6, "6 stopni rzadkosci")
eq(view.rarities[3].name, "Rare", "nazwy rzadkosci z RARITY.tiers")
eq(view.range, 4, "zasieg 4 kratki")
local defaultsOk = true
for _, kind in ipairs(view.kinds) do defaultsOk = defaultsOk and (kind.on == (kind.key ~= "other")) end
check("domyslnie wszystkie rodzaje poza Others", defaultsOk)
eq(view.kinds[8].name, "Others", "ostatni rodzaj to Others")
for _, kind in ipairs(view.kinds) do
	check("nazwa rodzaju " .. kind.key .. " miesci sie w kolumnie okna", #kind.name <= 12)
end
request(cara, {action = "list"})
check("lista dla klienta niesie ustawienia autoloota", type(last(cara).autoloot) == "table" and #last(cara).autoloot.kinds == 8)

-- rodzaje przedmiotow
local function kindOf(id) local item = {id = id, getId = function() return id end}; return PETS.lootKind(item) end
eq(kindOf(100), "weapons", "bron"); eq(kindOf(101), "armors", "zbroja"); eq(kindOf(102), "shields", "tarcza")
eq(kindOf(103), "jewellery", "bizuteria"); eq(kindOf(104), "flasks", "flaszka z rzadkoscia")
eq(kindOf(105), "flasks", "mikstura bez rzadkosci"); eq(kindOf(106), "crafting", "gem")
eq(kindOf(107), "crafting", "narzedzie socketow"); eq(kindOf(109), "crafting", "corrupted flame")
eq(kindOf(108), "maps", "mapa"); eq(kindOf(999), "other", "reszta")

-- Others (jedzenie, trofea i reszta spoza rodzajow): domyslnie zostaje na ziemi, po zaznaczeniu jest podnoszone
do
	local eve = lootPlayer(12, 1012)
	PETS.grant(eve, 1); PETS.set(eve, 1)
	local junk, potionForEve = dropLoot(eve, 101, 100, 999, nil), dropLoot(eve, 101, 101, 105, nil)
	run(600)
	check("Others domyslnie wylaczone: smiec zostaje", not has(eve, junk))
	check("reszta rodzajow domyslnie wlaczona", has(eve, potionForEve))
	request(eve, {action = "autoloot", kinds = {"flasks", "other"}})
	run(600)
	check("Others zaznaczone: smiec podniesiony", has(eve, junk))
	request(eve, {action = "autoloot", kinds = {"weapons", "armors", "shields", "jewellery", "flasks", "crafting", "maps"}})
	local junk2 = dropLoot(eve, 101, 100, 999, nil)
	run(600)
	check("Others odznaczone: smiec zostaje", not has(eve, junk2))
	PETS.loot[1012] = nil
	tiles = {}
	players[1012] = nil
end

-- bez peta nic nie podnosi, tylko czeka; po zalozeniu peta lapie loot juz lezacy
local missilesBefore = missiles
local sword = dropLoot(cara, 102, 100, 100, 0)
run(600)
check("bez peta loot zostaje na ziemi", not has(cara, sword))
check("wpis czeka", PETS.loot[1010] ~= nil and #PETS.loot[1010] == 1)
PETS.grant(cara, 1)
PETS.set(cara, 1)
run(2100)
check("po zalozeniu peta lezacy loot zostaje podniesiony", has(cara, sword))
check("lista pusta - petla staje", PETS.loot[1010] == nil)
eq(missiles - missilesBefore, 1, "efekt lotu z kratki lootu do gracza")
local before = #events
run(5000)
eq(#events, before, "bez lootu nie ma zaplanowanych sprawdzen")

-- zasieg: 5 kratek czeka, po podejsciu podnosi
local far = dropLoot(cara, 105, 100, 101, 0)
run(600)
check("5 kratek: za daleko", not has(cara, far))
cara.pos = {x = 101, y = 100, z = 7}
run(600)
check("4 kratki: podniesione", has(cara, far))
cara.pos = {x = 100, y = 100, z = 7}
local otherFloor = dropLoot(cara, 100, 100, 101, 0)
tiles[key(100, 100, 7)] = {}
tiles[key(100, 100, 8)] = {otherFloor}
PETS.loot[1010][1].z = 8
run(600)
check("inne pietro: nie podnosi", not has(cara, otherFloor))
PETS.loot[1010] = nil

-- prog rzadkosci: tylko wyposazenie i flaszki
request(cara, {action = "autoloot", enabled = true, minRarity = 2, kinds = {"weapons", "armors", "shields", "jewellery", "flasks", "crafting", "maps", "other"}})
eq(cara.storage[PETS.autoloot.storageMinRarity], 2, "prog zapisany")
local common, rare, gem, flaskCommon, potion = dropLoot(cara, 101, 100, 100, 0), dropLoot(cara, 101, 101, 100, 2),
	dropLoot(cara, 99, 100, 106, nil), dropLoot(cara, 99, 101, 104, 0), dropLoot(cara, 99, 99, 105, nil)
run(1100)
check("prog Rare: zwykly miecz zostaje", not has(cara, common))
check("prog Rare: rzadki miecz podniesiony", has(cara, rare))
check("prog nie dotyczy gemow", has(cara, gem))
check("prog dotyczy flaszek z rzadkoscia", not has(cara, flaskCommon))
check("mikstura bez rzadkosci idzie wedlug rodzaju", has(cara, potion))
-- zmiana ustawien lapie loot juz lezacy
request(cara, {action = "autoloot", minRarity = 0})
run(1100)
check("po obnizeniu progu zwykly miecz i flaszka podniesione", has(cara, common) and has(cara, flaskCommon))

-- rodzaje: tylko flaszki
request(cara, {action = "autoloot", kinds = {"flasks", "nonsense", 5}})
eq(cara.storage[PETS.autoloot.storageKinds], 16, "maska: same flaszki, smieci pominiete")
local armor, flask2 = dropLoot(cara, 100, 101, 101, 3), dropLoot(cara, 100, 99, 104, 0)
run(600)
check("rodzaje: zbroja zostaje", not has(cara, armor))
check("rodzaje: flaszka podniesiona", has(cara, flask2))
request(cara, {action = "autoloot", kinds = {}})
eq(cara.storage[PETS.autoloot.storageKinds], 0, "pusta lista = nic")
local nothing = dropLoot(cara, 100, 102, 104, 0)
run(600)
check("zadnych rodzajow: nic nie podnosi", not has(cara, nothing))
request(cara, {action = "autoloot", kinds = {"weapons", "armors", "shields", "jewellery", "flasks", "crafting", "maps", "other"}})
run(600)
check("wszystkie rodzaje wracaja", has(cara, armor) and has(cara, nothing))

-- wylaczenie
request(cara, {action = "autoloot", enabled = false})
local off = dropLoot(cara, 100, 101, 100, 0)
run(4100)
check("wylaczony autoloot nie podnosi", not has(cara, off))
request(cara, {action = "autoloot", enabled = true})
run(2100)
check("po wlaczeniu podnosi", has(cara, off))

-- zle wartosci nie psuja ustawien
request(cara, {action = "autoloot", minRarity = 9, enabled = "yes", kinds = "all"})
eq(cara.storage[PETS.autoloot.storageMinRarity], 0, "zly prog pominiety")
eq(cara.storage[PETS.autoloot.storageEnabled], 1, "zle enabled pominiete")
eq(cara.storage[PETS.autoloot.storageKinds], 255, "zle kinds pominiete")

-- brak miejsca: zostaje na ziemi, kolejna proba dopiero po przerwie; najwyzej 3 na sprawdzenie
cara.room = #cara.bag
local full = dropLoot(cara, 100, 101, 100, 0)
run(600)
check("brak miejsca: loot zostaje", not has(cara, full))
cara.room = 100
run(600)
check("przerwa po nieudanej probie", not has(cara, full))
run(2000)
check("po przerwie podniesiony", has(cara, full))
local batch = {}
for i = 1, 5 do batch[i] = dropLoot(cara, 100, 101, 105, nil) end
run(500)
local got = 0
for i = 1, 5 do if has(cara, batch[i]) then got = got + 1 end end
eq(got, 3, "najwyzej 3 przedmioty na jedno sprawdzenie")
run(500)
got = 0
for i = 1, 5 do if has(cara, batch[i]) then got = got + 1 end end
eq(got, 5, "reszta w nastepnym")

-- podniesiony recznie albo wygasly: wpis znika
local manual = dropLoot(cara, 100, 101, 100, 0)
tiles[key(100, 101, 7)] = {}
run(600)
check("przedmiotu juz nie ma - wpis usuniety", PETS.loot[1010] == nil)
request(cara, {action = "autoloot", enabled = false})
dropLoot(cara, 100, 101, 100, 0)
run(89000)
check("przed czasem wpis jeszcze jest", PETS.loot[1010] ~= nil)
run(3000)
check("po SCRAP.pickupTime wpis znika", PETS.loot[1010] == nil)
tiles = {}

-- cudzy loot i loot bez wlasciciela
local dave = lootPlayer(11, 1011)
PETS.grant(dave, 2); PETS.set(dave, 2)
request(cara, {action = "autoloot", enabled = true})
local daves = dropLoot(dave, 100, 101, 100, 0)
run(600)
check("pet podnosi tylko loot swojego wlasciciela", has(dave, daves) and not has(cara, daves))
PETS.onLootPlaced(0, 999, {x = 100, y = 100, z = 7})
check("loot bez wlasciciela nie trafia do rejestru", PETS.loot[0] == nil)

-- wlasciciel poza gra: wpisy sprzataja sie same
local ghost = dropLoot(dave, 100, 101, 100, 0)
players[1011] = nil
run(95000)
check("gracz offline: wpisy wygasaja", PETS.loot[1011] == nil)
check("gracz offline: nic nie podniesione", not has(dave, ghost))

print(string.format("pets: %d sprawdzen, %d bledow", passed + failed, failed))
os.exit(failed == 0 and 0 or 1)
