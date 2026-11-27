-- Test sklepu w grze (data/lib/core/shop.lua + shop_offers.lua) na atrapach gracza i bazy.
-- Uruchamianie z katalogu serwera:  lua5.4 tests/shop.lua
--
-- Sprawdza: CALA prawdziwa oferte (przedmioty z items.xml, mounty z mounts.xml, efekty
-- z runeeffects.lua, obrazki w kliencie), wiadomosci dla okna Shop skladane tak jak w
-- kliencie (kawalki S/P/E), kolejnosc zakupu (rezerwacja -> pobranie punktow -> wydanie),
-- zwrot po nieudanym wydaniu, odmowy bez skutkow, limity i historie.
--
-- Atrapy silnika, bazy i gracza: tests/shop_mocks.lua (wspolne z tests/shop_client.lua).

json = dofile("data/lib/compat/json.lua") or json

local CLIENT_DATA = "../client/otcv8-dev-master/data"
local M = dofile("tests/shop_mocks.lua")
local accounts, history, fail, queries, created, clientIds = M.accounts, M.history, M.fail, M.queries, M.created, M.clientIds
local newPlayer = M.newPlayer

-- === prawdziwy kod klienta od wiadomosci JSON ===
-- modules/gamelib/protocolgame.lua sklada odpowiedzi serwera z kawalkow (S poczatek,
-- P srodek, E koniec, inne = calosc) i koduje prosby klienta. Test uzywa tego pliku, a nie
-- wlasnej kopii, zeby sprawdzac to, co naprawde zrobi klient.
ProtocolGame = {}
dofile("../client/otcv8-dev-master/modules/gamelib/protocolgame.lua")
local SHOP_OPCODE = 201 -- SHOP_EXTENTED_OPCODE z modules/game_shop/shop.lua
local receiver -- gracz, do ktorego wlasnie idzie wiadomosc
ProtocolGame.registerExtendedJSONOpcode(SHOP_OPCODE, function(_, _, message)
	-- jak onExtendedJSONOpcode w game_shop: bez action i data wiadomosc jest odrzucana
	assert(message.action and message.data, "klient odrzuca wiadomosc bez action i data")
	receiver.shop[#receiver.shop + 1] = message
end)
M.onSend = function(player, opcode, buffer)
	if opcode ~= SHOP_OPCODE then return end -- np. 72: lista efektow runicznych
	receiver = player
	ProtocolGame.onExtendedOpcode(nil, opcode, buffer)
end

dofile("data/lib/core/runeeffects.lua")
dofile("data/lib/core/pets.lua")
dofile("data/scripts/lib/znote_shop.lua")
dofile("data/lib/core/shop.lua") -- oferte (shop_offers.lua) wczytuje sam

-- === narzedzia testu ===
local passed, failed = 0, 0
local function check(label, condition)
	if condition then
		passed = passed + 1
	else
		failed = failed + 1
		print("FAIL: " .. label)
	end
end

-- Wysyla prosbe tak jak klient i oddaje wiadomosci, ktore przyszly w odpowiedzi.
local function request(player, action, data)
	M.advance(10) -- kazda prosba po limitach czasowych, chyba ze test chce inaczej
	local before = #player.shop
	-- prosba zakodowana kodem klienta (sendAction w game_shop wola sendExtendedJSONOpcode)
	ProtocolGame.sendExtendedJSONOpcode({sendExtendedOpcode = function(_, opcode, buffer)
		assert(opcode == GAME_SHOP.opcode, "klient i serwer musza miec ten sam numer opcode")
		GAME_SHOP.handleOpcode(player, buffer)
	end}, SHOP_OPCODE, {action = action, data = data or {}})
	local received = {}
	for index = before + 1, #player.shop do
		received[#received + 1] = player.shop[index]
	end
	return received
end

-- Otwiera okno i znajduje oferte po kluczu; zwraca to, co klient wyslalby w "buy".
local function pick(player, offerId)
	local received = request(player, "init")
	for categoryIndex, category in ipairs(received[1].data) do
		for offerIndex, offer in ipairs(category.offers) do
			if offer.id == offerId then
				return {category = categoryIndex, offer = offerIndex, title = offer.title, cost = offer.cost, id = offer.id}, offer
			end
		end
	end
	error("brak oferty " .. offerId)
end

local function buy(player, offerId)
	local selection = pick(player, offerId)
	return request(player, "buy", selection)
end

local function ordersOf(accountId)
	local rows = {}
	for _, row in ipairs(history) do
		if row.account_id == accountId then rows[#rows + 1] = row end
	end
	return rows
end

local function fileExists(path)
	local file = io.open(path)
	if file then file:close() return true end
	return false
end

-- === 1. prawdziwa oferta ===
local catalog = GAME_SHOP.getCatalog()
for _, text in ipairs(catalog.problems) do
	print("  problem w ofercie: " .. text)
end
check("oferta bez bledow", #catalog.problems == 0)
check("sa zakladki", #catalog.client >= 1 and #catalog.client == #GAME_SHOP_OFFERS)

local totalOffers, seen = 0, {}
print("Oferta sklepu:")
for categoryIndex, category in ipairs(GAME_SHOP_OFFERS) do
	local low, high = math.huge, 0
	for _, offer in ipairs(category.offers) do
		totalOffers = totalOffers + 1
		check("klucz " .. tostring(offer.id) .. " jest unikalny", not seen[offer.id])
		seen[offer.id] = true
		check("oferta " .. tostring(offer.id) .. " trafila do katalogu", catalog.byId[offer.id] ~= nil)
		low, high = math.min(low, offer.cost), math.max(high, offer.cost)
		if offer.kind == "runeeffect" then
			check("obrazek efektu " .. offer.id .. " jest w kliencie",
				fileExists(CLIENT_DATA .. "/images/runeeffects/" .. offer.image .. ".png"))
			check("efekt " .. offer.id .. " ma nazwe z runeeffects.lua",
				RUNE_EFFECTS.definitions[offer.effect].name == offer.title)
		elseif offer.kind == "pet" then
			check("pet " .. offer.id .. " ma nazwe z pets.lua", PETS.definitions[offer.pet].name == offer.title)
		elseif offer.kind == "item" then
			check("przedmiot " .. offer.id .. " jest z wlasnej grafiki projektu", clientIds[offer.itemId] ~= nil)
		end
	end
	if category.icon.image then
		check("obrazek zakladki " .. category.name .. " jest w kliencie", fileExists(CLIENT_DATA .. category.icon.image .. ".png"))
	end
	check("zakladka " .. category.name .. " ma komplet ofert",
		catalog.offers[categoryIndex] and #catalog.offers[categoryIndex] == #category.offers)
	print(string.format("  %-13s %2d ofert, %d-%d pkt", category.name, #category.offers, low, high))
end
print(string.format("  razem %d ofert w %d zakladkach", totalOffers, #GAME_SHOP_OFFERS))

-- === 2. otwarcie okna ===
accounts[1] = {premium_points = 500}
local alice = newPlayer({account = 1, name = "Alice"})
local opened = request(alice, "init")
check("init: jedna wiadomosc categories", #opened == 1 and opened[1].action == "categories")
check("init: wszystkie zakladki", #opened[1].data == #GAME_SHOP_OFFERS)
check("init: saldo konta", opened[1].status and opened[1].status.points == 500)
check("init: bez przycisku Buy points", opened[1].status.buyUrl == "")
local firstCategory = opened[1].data[1]
check("zakladka Crafting z ikona przedmiotu",
	firstCategory.name == "Crafting" and firstCategory.type == "item" and firstCategory.item == 55141)
local chiselView = firstCategory.offers[1]
check("oferta ma to, czego potrzebuje okno", chiselView.type == "item" and chiselView.item == 55141 and chiselView.count == 1
	and chiselView.title == "Socket Chisel" and chiselView.cost == 40 and chiselView.id == "crafting-chisel-1"
	and type(chiselView.description) == "string")
local mountsCategory = opened[1].data[3]
check("zakladka Mounts rysuje stwora", mountsCategory.type == "outfit" and mountsCategory.outfit.type == 368)
check("oferta mounta rysuje stwora", mountsCategory.offers[1].type == "outfit" and mountsCategory.offers[1].outfit.type == 368
	and mountsCategory.offers[1].outfit.rotating == true)
check("zakladka Pets rysuje peta", opened[1].data[4].name == "Pets" and opened[1].data[4].type == "outfit"
	and opened[1].data[4].outfit.type == 10643 and opened[1].data[4].offers[1].type == "outfit"
	and opened[1].data[4].offers[1].outfit.type == 10643)
-- zakladka Rune Effects wycofana 25.11.2026; sam rodzaj oferty zostaje w shop.lua
check("rodzaj runeeffect dalej przyjmuje poprawna oferte",
	GAME_SHOP.kinds.runeeffect.validate({effect = 1, image = "1"}) == nil)
for _, category in ipairs(opened[1].data) do
	check("nie ma zakladki Rune Effects", category.name ~= "Rune Effects")
end
do
	-- katalog jest wiekszy niz jeden kawalek: sprawdzamy, ze naprawde szedl w czesciach
	local raw = #json.encode({action = "categories", data = catalog.client, status = {points = 500, buyUrl = ""}})
	check("katalog wymaga dzielenia (" .. raw .. " B)", raw > GAME_SHOP.chunkBytes)
end
M.advance(10)
local before = #alice.shop
GAME_SHOP.handleOpcode(alice, json.encode({action = "init", data = {}}))
GAME_SHOP.handleOpcode(alice, json.encode({action = "init", data = {}}))
check("init: druga prosba w tej samej sekundzie bez odpowiedzi", #alice.shop - before == 1)
-- zegar cofniety przez system nie moze zablokowac sklepu
M.advance(-3600)
before = #alice.shop
GAME_SHOP.handleOpcode(alice, json.encode({action = "init", data = {}}))
check("init: cofniety zegar nie blokuje", #alice.shop - before == 1)
M.advance(3600)

-- === 3. zwykly zakup przedmiotu ===
local bought = buy(alice, "crafting-chisel-5")
check("zakup: komunikat o sukcesie", #bought == 1 and bought[1].action == "message"
	and bought[1].data.title == "Purchase complete" and bought[1].data.msg == "You bought 5x Socket Chisel for 180 points.")
check("zakup: nowe saldo w odpowiedzi", bought[1].status.points == 320)
check("zakup: punkty zeszly raz", accounts[1].premium_points == 320)
check("zakup: jeden stos 5 dlut w plecaku", #alice.backpack == 1 and alice.backpack[1].id == 60150 and alice.backpack[1].count == 5)
check("zakup: nic w skrzynce", #alice.inboxItems == 0)
local aliceOrders = ordersOf(1)
check("zakup: wiersz historii w stanie DELIVERED", #aliceOrders == 1 and aliceOrders[1].state == GAME_SHOP.STATE_DELIVERED
	and aliceOrders[1].offer == "crafting-chisel-5" and aliceOrders[1].cost == 180 and aliceOrders[1].player_id == alice.guid)
check("zakup: postac zapisana", alice.saves == 1)

-- kolejnosc zapytan: rezerwacja przed pobraniem, pobranie przed oznaczeniem wydania
do
	local insertAt, chargeAt, finishAt
	for index, sql in ipairs(queries) do
		if sql:find("^INSERT INTO `shop_history`") then insertAt = insertAt or index end
		if sql:find("`premium_points` %- `h`") then chargeAt = chargeAt or index end
		if sql:find("^UPDATE `shop_history` SET `state`") then finishAt = finishAt or index end
	end
	check("kolejnosc: rezerwacja, pobranie, oznaczenie", insertAt and chargeAt and finishAt and insertAt < chargeAt and chargeAt < finishAt)
end

-- === 4. za malo punktow ===
accounts[2] = {premium_points = 30}
local bob = newPlayer({account = 2, name = "Bob"})
local poor = buy(bob, "crafting-chisel-1")
check("za malo: komunikat z brakujaca kwota", #poor == 1 and poor[1].data.msg == "You need 10 more points to buy Socket Chisel.")
check("za malo: saldo bez zmian", accounts[2].premium_points == 30 and poor[1].status.points == 30)
check("za malo: nic nie wydano", #bob.backpack == 0 and #bob.inboxItems == 0)
check("za malo: zadnego wiersza", #ordersOf(2) == 0)

-- === 5. nieaktualna oferta ===
for label, change in pairs({
	["inna cena"] = function(selection) selection.cost = 1 end,
	["inna nazwa"] = function(selection) selection.title = "Free Stuff" end,
	["inny klucz"] = function(selection) selection.id = "gem-ruby-flawless" end,
	["zla pozycja"] = function(selection) selection.offer = 99 end,
	["zla zakladka"] = function(selection) selection.category = "x" end,
}) do
	local selection = pick(alice, "crafting-flame-1")
	change(selection)
	local stale = request(alice, "buy", selection)
	check("nieaktualna oferta (" .. label .. "): odswiezenie i komunikat", #stale == 2 and stale[1].action == "categories"
		and stale[2].action == "message" and stale[2].data.msg:find("offer has changed", 1, true) ~= nil)
end
check("nieaktualna oferta: saldo i plecak bez zmian", accounts[1].premium_points == 320 and #alice.backpack == 1)

-- === 6. pelny plecak -> skrzynka ===
alice.backpackFull = true
local toInbox = buy(alice, "crafting-flame-1")
check("pelny plecak: zakup w skrzynce", #alice.inboxItems == 1 and alice.inboxItems[1].id == 60233 and #alice.backpack == 1)
check("pelny plecak: komunikat mowi o skrzynce", toInbox[1].data.msg:find("waiting in your inbox", 1, true) ~= nil)
check("pelny plecak: punkty zeszly", accounts[1].premium_points == 270)

-- === 7. wydanie niemozliwe -> zwrot ===
alice.inboxClosed = true
local createdBefore = #created
local undelivered = buy(alice, "crafting-remover-1")
check("zwrot: komunikat o zwrocie", undelivered[1].data.msg == "Gem Remover could not be delivered, so your 25 points have been returned.")
check("zwrot: saldo jak przed zakupem", accounts[1].premium_points == 270 and undelivered[1].status.points == 270)
check("zwrot: nic nie przybylo", #alice.inboxItems == 1 and #alice.backpack == 1)
check("zwrot: stworzony przedmiot usuniety", created[#created].removed == true and #created == createdBefore + 1)
do
	local rows = ordersOf(1)
	check("zwrot: wiersz w stanie REFUNDED", rows[#rows].state == GAME_SHOP.STATE_REFUNDED and rows[#rows].offer == "crafting-remover-1")
end
alice.backpackFull, alice.inboxClosed = false, false

-- zwrot, ktorego baza nie przyjela: gracz dostaje numer zamowienia, wiersz zostaje CHARGED
alice.backpackFull, alice.inboxClosed, fail.refund = true, true, true
local owed = buy(alice, "crafting-remover-1")
check("nieudany zwrot: komunikat z numerem zamowienia", owed[1].data.msg:find("quote order #%d+") ~= nil)
do
	local rows = ordersOf(1)
	check("nieudany zwrot: wiersz zostaje CHARGED do recznego rozliczenia", rows[#rows].state == GAME_SHOP.STATE_CHARGED)
	check("nieudany zwrot: punkty pobrane", accounts[1].premium_points == 245)
end
alice.backpackFull, alice.inboxClosed, fail.refund = false, false, nil

-- blad w trakcie wydawania -> tez zwrot
local originalDeliver = GAME_SHOP.kinds.item.deliver
GAME_SHOP.kinds.item.deliver = function() error("boom") end
local crashed = buy(alice, "crafting-chisel-1")
GAME_SHOP.kinds.item.deliver = originalDeliver
check("blad wydania: zwrot punktow", accounts[1].premium_points == 245
	and crashed[1].data.msg:find("have been returned", 1, true) ~= nil)

-- === 8. saldo zmienia sie miedzy sprawdzeniem a pobraniem ===
fail.afterInsert = function() accounts[1].premium_points = 10 end
local raced = buy(alice, "crafting-chisel-1")
fail.afterInsert = nil
check("wyscig: odmowa", raced[1].data.msg == "You do not have enough points to buy Socket Chisel.")
check("wyscig: punkty nietkniete, saldo nie ujemne", accounts[1].premium_points == 10)
do
	local reserved = 0
	for _, row in ipairs(history) do
		if row.state == GAME_SHOP.STATE_RESERVED then reserved = reserved + 1 end
	end
	check("wyscig: rezerwacja usunieta", reserved == 0)
end
accounts[1].premium_points = 1000

-- === 9. awarie bazy ===
local backpackBefore = #alice.backpack
fail.insert = true
local noTable = buy(alice, "crafting-chisel-1")
fail.insert = nil
check("brak tabeli: sklep niedostepny, bez pobrania", noTable[1].data.msg:find("temporarily unavailable", 1, true) ~= nil
	and accounts[1].premium_points == 1000 and #alice.backpack == backpackBefore)

fail.points = true
local noPoints = buy(alice, "crafting-chisel-1")
fail.points = nil
check("brak odczytu salda: sklep niedostepny", noPoints[#noPoints].data.msg:find("temporarily unavailable", 1, true) ~= nil
	and accounts[1].premium_points == 1000 and #alice.backpack == backpackBefore)

-- stan po pobraniu nie daje sie odczytac dwa razy: nic nie wydajemy, wiersz zostaje CHARGED
do
	local selection = pick(alice, "crafting-chisel-1")
	M.advance(10)
	local seenBefore = #alice.shop
	local originalQuery = db.query
	db.query = function(sql)
		local outcome = originalQuery(sql)
		if sql:find("`premium_points` %- `h`") then fail.orderReads = 2 end
		return outcome
	end
	GAME_SHOP.handleOpcode(alice, json.encode({action = "buy", data = selection}))
	db.query = originalQuery
	fail.orderReads = nil
	local message = alice.shop[#alice.shop]
	check("stan nieznany: komunikat z numerem zamowienia", #alice.shop == seenBefore + 1
		and message.data.msg:find("could not be confirmed", 1, true) ~= nil and message.data.msg:find("#%d+") ~= nil)
	check("stan nieznany: nic nie wydano", #alice.backpack == backpackBefore)
	local rows = ordersOf(1)
	check("stan nieznany: wiersz CHARGED zostaje jako slad", rows[#rows].state == GAME_SHOP.STATE_CHARGED)
end

-- jeden nieudany odczyt stanu: drugi odczyt wystarcza i zakup dochodzi do skutku
do
	local pointsBefore = accounts[1].premium_points
	local selection = pick(alice, "crafting-chisel-1")
	M.advance(10)
	local originalQuery = db.query
	db.query = function(sql)
		local outcome = originalQuery(sql)
		if sql:find("`premium_points` %- `h`") then fail.orderReads = 1 end
		return outcome
	end
	GAME_SHOP.handleOpcode(alice, json.encode({action = "buy", data = selection}))
	db.query = originalQuery
	fail.orderReads = nil
	check("jeden zly odczyt: zakup dokonczony", alice.shop[#alice.shop].data.title == "Purchase complete"
		and accounts[1].premium_points == pointsBefore - 40 and #alice.backpack == backpackBefore + 1)
end

-- wydane, ale wiersza nie udalo sie oznaczyc: gracz ma zakup, wiersz zostaje CHARGED
fail.finish = true
local unmarked = buy(alice, "crafting-chisel-1")
fail.finish = nil
check("nieoznaczone wydanie: gracz dostal zakup", unmarked[1].data.title == "Purchase complete")

-- brak sciezki wydawania przedmiotow: odmowa przed pobraniem punktow
do
	local pointsBefore, deliverItems = accounts[1].premium_points, ZnoteShop.deliverItems
	ZnoteShop.deliverItems = nil
	local refused = buy(alice, "crafting-chisel-1")
	ZnoteShop.deliverItems = deliverItems
	check("brak ZnoteShop.deliverItems: odmowa bez pobrania",
		refused[1].data.msg:find("cannot be delivered right now", 1, true) ~= nil and accounts[1].premium_points == pointsBefore)
end

-- === 10. pet (do 25.11.2026 w tym miejscu byl efekt runiczny) ===
accounts[3] = {premium_points = 350}
local carol = newPlayer({account = 3, name = "Carol"})
local effect = buy(carol, "pet-dusk-bat")
check("pet: kupiony i odblokowany", effect[1].data.title == "Purchase complete"
	and carol.storage[PETS.storageUnlockBase + 3] == 1 and accounts[3].premium_points == 200)
local effectAgain = buy(carol, "pet-dusk-bat")
check("pet: drugi raz odmowa bez pobrania", effectAgain[1].data.msg == "You already own this pet."
	and accounts[3].premium_points == 200)

-- === 11. mount ===
local mountNoPremium = buy(carol, "mount-war-bear")
check("mount bez premium: odmowa bez pobrania", mountNoPremium[1].data.msg:find("Premium Account", 1, true) ~= nil
	and accounts[3].premium_points == 200 and next(carol.mounts) == nil)

-- === 12. premium ===
accounts[3].premium_points = 1000
local startClock = M.now()
local premium = buy(carol, "account-premium-30")
check("premium: 30 dni od teraz", premium[1].data.title == "Purchase complete"
	and carol.premiumEndsAt >= startClock + 30 * 86400 and carol.premiumEndsAt <= M.now() + 30 * 86400)
local firstEnd = carol.premiumEndsAt
buy(carol, "account-premium-30")
check("premium: kolejne 30 dni dochodzi do trwajacego", carol.premiumEndsAt == firstEnd + 30 * 86400)
check("premium: pobrane dwa razy po 150", accounts[3].premium_points == 700)

local mount = buy(carol, "mount-war-bear")
check("mount z premium: kupiony", mount[1].data.title == "Purchase complete" and carol.mounts[3] == true
	and accounts[3].premium_points == 500)
local mountAgain = buy(carol, "mount-war-bear")
check("mount: drugi raz odmowa bez pobrania", mountAgain[1].data.msg == "You already have this mount."
	and accounts[3].premium_points == 500)

-- === 13. limit czestotliwosci zakupow ===
do
	local selection = pick(carol, "crafting-chisel-1")
	M.advance(10)
	local seenBefore, pointsBefore = #carol.shop, accounts[3].premium_points
	GAME_SHOP.handleOpcode(carol, json.encode({action = "buy", data = selection}))
	GAME_SHOP.handleOpcode(carol, json.encode({action = "buy", data = selection}))
	check("limit: pierwszy zakup przeszedl, drugi w tej samej sekundzie odbity", #carol.shop == seenBefore + 2
		and carol.shop[seenBefore + 1].data.title == "Purchase complete"
		and carol.shop[seenBefore + 2].data.msg == "Please wait a moment before your next purchase."
		and accounts[3].premium_points == pointsBefore - 40)
end

-- === 14. historia ===
local historyReply = request(carol, "history")
check("historia: jedna wiadomosc", #historyReply == 1 and historyReply[1].action == "history")
do
	local list = historyReply[1].data
	local delivered = 0
	for _, row in ipairs(ordersOf(3)) do
		if row.state == GAME_SHOP.STATE_DELIVERED then delivered = delivered + 1 end
	end
	check("historia: tylko wydane zakupy konta", #list == delivered and delivered == 5)
	check("historia: najnowszy pierwszy, z obrazkiem oferty", list[1].title == "Socket Chisel" and list[1].type == "item"
		and list[1].item == 55141 and list[1].cost == 40 and list[1].description:find("^Bought on %d%d%d%d%-%d%d%-%d%d") ~= nil)
	check("historia: mount i pet maja swoje obrazki", list[2].type == "outfit" and list[#list].type == "outfit"
		and list[#list].outfit.type == 10647)
end
M.advance(-10)
check("historia: zbyt czesta prosba bez odpowiedzi", #request(carol, "history") == 0)
M.advance(10)
-- wycofana oferta zostaje w historii bez obrazka
M.addOrder({account_id = 3, player_id = carol.guid, offer = "old-offer", title = "Old Thing",
	cost = 7, state = GAME_SHOP.STATE_DELIVERED, time = M.now()})
local withOld = request(carol, "history")
check("historia: wycofana oferta bez obrazka", withOld[1].data[1].title == "Old Thing" and withOld[1].data[1].type == "image"
	and withOld[1].data[1].image == "")
-- pusta historia tez jest poprawna wiadomoscia dla klienta
accounts[4] = {premium_points = 0}
local dave = newPlayer({account = 4, name = "Dave"})
local empty = request(dave, "history")
check("historia: pusta lista", #empty == 1 and #empty[1].data == 0)

-- === 15. smieci od klienta ===
do
	local seenBefore = #dave.shop
	M.advance(10)
	GAME_SHOP.handleOpcode(dave, "to nie jest json")
	GAME_SHOP.handleOpcode(dave, "S{\"action\":\"init\"")
	GAME_SHOP.handleOpcode(dave, json.encode({action = "buy"}))
	GAME_SHOP.handleOpcode(dave, json.encode({action = "buy", data = "x"}))
	GAME_SHOP.handleOpcode(dave, json.encode({action = "steal", data = {}}))
	GAME_SHOP.handleOpcode(dave, json.encode({1, 2, 3}))
	check("smieci: brak odpowiedzi i brak bledu", #dave.shop == seenBefore)
end

-- konto z dostepem "ma" kazdy mount, wiec sklep mu go nie sprzeda
accounts[5] = {premium_points = 500}
local gm = newPlayer({account = 5, name = "GM", access = true, premium = true})
local gmMount = buy(gm, "mount-draptor")
check("GM: mount odmowiony bez pobrania", gmMount[1].data.msg == "You already have this mount." and accounts[5].premium_points == 500)
local gmEffect = buy(gm, "pet-little-star")
check("GM: peta da sie kupic (liczy sie storage)", gmEffect[1].data.title == "Purchase complete"
	and accounts[5].premium_points == 350)

-- === 16. bledna oferta nie psuje sklepu ===
do
	local built = GAME_SHOP.build({
		{name = "Good", icon = {item = 60150}, offers = {
			{id = "ok-1", kind = "item", itemId = 60150, count = 1, cost = 10, title = "Fine", description = ""},
			{id = "ok-1", kind = "item", itemId = 60150, count = 1, cost = 10, title = "Duplicate", description = ""},
			{id = "Bad Id", kind = "item", itemId = 60150, count = 1, cost = 10, title = "Bad id", description = ""},
			{id = "free", kind = "item", itemId = 60150, count = 1, cost = 0, title = "Free", description = ""},
			{id = "half", kind = "item", itemId = 60150, count = 1, cost = 1.5, title = "Half", description = ""},
			{id = "ghost", kind = "item", itemId = 59999, count = 1, cost = 10, title = "No such item", description = ""},
			{id = "heap", kind = "item", itemId = 60150, count = 5000, cost = 10, title = "Too many", description = ""},
			{id = "magic", kind = "wish", cost = 10, title = "Unknown kind", description = ""},
			{id = "fx", kind = "runeeffect", effect = 500, image = "1", cost = 10, title = "No such effect", description = ""},
			{id = "fx-path", kind = "runeeffect", effect = 1, image = "../x", cost = 10, title = "Bad image", description = ""},
			{id = "horse", kind = "mount", mount = 1, looktype = 999, cost = 10, title = "Wrong looktype", description = ""},
			{id = "horse-2", kind = "mount", mount = 60000, looktype = 368, cost = 10, title = "No such mount", description = ""},
			{id = "vip", kind = "premium", days = 0, icon = 16101, cost = 10, title = "No days", description = ""},
			"not a table",
			{id = "ok-2", kind = "premium", days = 7, icon = 16101, cost = 10, title = "Week", description = ""},
		}},
		{name = "Empty", icon = {item = 60150}, offers = {}},
		{name = "No icon", offers = {{id = "x", kind = "item", itemId = 60150, count = 1, cost = 1, title = "X", description = ""}}},
		"not a table",
	})
	check("bledna oferta: zostaja tylko poprawne wpisy", #built.client == 1 and #built.client[1].offers == 2
		and built.client[1].offers[1].id == "ok-1" and built.client[1].offers[2].id == "ok-2")
	check("bledna oferta: pozycje dla klienta i serwera sa te same", #built.offers == 1 and built.offers[1][2].id == "ok-2")
	check("bledna oferta: kazdy problem opisany", #built.problems == 16)
	check("brak listy ofert: pusty sklep zamiast bledu", #GAME_SHOP.build(nil).client == 0)
end

-- zepsuty plik oferty: blad w logu, sklep zostaje przy poprzedniej ofercie
do
	local goodFile = GAME_SHOP.offersFile
	GAME_SHOP.offersFile = "tests/no-such-offer-file.lua"
	check("zepsuty plik oferty: loadOffers zwraca false", GAME_SHOP.loadOffers() == false)
	check("zepsuty plik oferty: poprzednia oferta dalej dziala", #GAME_SHOP.getCatalog().client == #GAME_SHOP_OFFERS
		and #GAME_SHOP.getCatalog().problems == 0)
	GAME_SHOP.offersFile = goodFile
	check("dobry plik oferty: loadOffers zwraca true", GAME_SHOP.loadOffers() == true)
end

-- === 17. podsumowanie stanu bazy ===
do
	local reserved = 0
	for _, row in ipairs(history) do
		if row.state == GAME_SHOP.STATE_RESERVED then reserved = reserved + 1 end
	end
	check("na koncu nie zostala zadna wiszaca rezerwacja", reserved == 0)
	for id, account in pairs(accounts) do
		check("saldo konta " .. id .. " nie jest ujemne", account.premium_points >= 0)
	end
end

print(string.format("shop: %d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
