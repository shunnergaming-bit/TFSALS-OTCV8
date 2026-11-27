-- Sklep w grze. Okno Shop klienta (modules/game_shop, modul stock OTCv8) rozmawia z serwerem
-- extended opcodem 201 w JSON-ie. Oferta: shop_offers.lua. Opis i decyzje: notes/26-sklep.md.
--
-- Waluta to punkty konta: accounts.premium_points (ta sama kolumna, ktora pokazuje panel
-- admina MyAAC). Historia i dowod pobrania punktow: tabela shop_history (migracja 35).
--
-- Kolejnosc zakupu jest stala - ta sama zasada co w data/scripts/lib/znote_shop.lua:
--   1. sprawdzenia, ktore moga odmowic bez skutkow (oferta, "juz to masz", saldo),
--   2. rezerwacja: wiersz w shop_history ze stanem RESERVED,
--   3. pobranie punktow JEDNYM zapytaniem razem ze zmiana stanu na CHARGED. db.query nie
--      mowi, ile wierszy zmienil, wiec dowodem pobrania jest stan wiersza odczytany po nim,
--   4. wydanie. Przedmioty ida droga ZnoteShop.deliverItems: plecak, potem skrzynka (inbox),
--      nigdy ziemia,
--   5. gdy wydanie zawiedzie: zwrot punktow tym samym sposobem (stan REFUNDED).
-- Wiersz, ktory zostal w stanie CHARGED, to zakup oplacony i niewydany (np. serwer padl
-- w polowie) - do recznego rozliczenia przez admina.

GAME_SHOP = {
	opcode = 201,          -- narzucony przez modul klienta (SHOP_EXTENTED_OPCODE w game_shop/shop.lua)
	chunkBytes = 5000,     -- jak CREED_CHUNK_BYTES: string powyzej 8192 B nie dochodzi do klienta
	buyInterval = 2,       -- sekundy miedzy zakupami jednej postaci
	initInterval = 1,      -- sekundy miedzy odpowiedziami na otwarcie okna
	historyInterval = 5,   -- sekundy miedzy odczytami historii
	historyLimit = 50,     -- tyle ostatnich zakupow widzi gracz
	maxCost = 100000,      -- gorna granica ceny jednej oferty
	maxItemCount = 100,    -- gorna granica sztuk w jednej ofercie
	buyUrl = "",           -- adres pod przyciskiem "Buy points" (http...); pusty = bez przycisku
	offersFile = "data/lib/core/shop_offers.lua", -- oferta: zakladki, przedmioty, ceny

	STATE_RESERVED = 0,    -- wiersz zalozony, punkty nietkniete
	STATE_CHARGED = 1,     -- punkty pobrane, wydanie w toku
	STATE_DELIVERED = 2,   -- wydane
	STATE_REFUNDED = 3,    -- wydanie zawiodlo, punkty oddane
}

-- Stan w pamieci. Przy /reload global plik wykonuje sie od nowa i katalog buduje sie ponownie.
local state = {
	catalog = nil,
	lastBuy = {},      -- guid -> os.time() ostatniego zakupu
	lastInit = {},     -- guid -> os.time() ostatniej odpowiedzi na "init"
	lastHistory = {},  -- guid -> os.time() ostatniej historii
}

local function log(message)
	print("[Shop] " .. message)
end

local function isInteger(value, min, max)
	return type(value) == "number" and value == math.floor(value) and value >= min and value <= max
end

-- true, gdy od poprzedniej prosby tej postaci minelo za malo czasu; inaczej zapamietuje
-- te prosbe. Zegar cofniety przez system nie blokuje gracza (now < last przepuszczamy).
local function tooSoon(times, guid, interval)
	local now, last = os.time(), times[guid]
	if last and now >= last and now - last < interval then
		return true
	end
	times[guid] = now
	return false
end

-- Outfit dla UICreature w kliencie: sam looktype, bez kolorow i dodatkow.
local function outfitView(looktype, rotating)
	return {type = looktype, auxType = 0, head = 0, body = 0, legs = 0, feet = 0, addons = 0, mount = 0,
		rotating = rotating or nil}
end

-- === rodzaje ofert ===
-- validate(offer)        tekst bledu definicji albo nil; wolane raz, przy budowie katalogu
-- view(offer)            pola, po ktorych klient rysuje oferte (type = item | image | outfit)
-- check(player, offer)   przed pobraniem punktow: true albo false i komunikat dla gracza
-- deliver(player, offer) po pobraniu punktow: true (i opcjonalny dopisek) albo false
GAME_SHOP.kinds = {}

GAME_SHOP.kinds.item = {
	validate = function(offer)
		if not isInteger(offer.itemId, 1, 65535) then
			return "itemId must be an item id"
		end
		if not isInteger(offer.count, 1, GAME_SHOP.maxItemCount) then
			return "count must be 1.." .. GAME_SHOP.maxItemCount
		end
		if ItemType(offer.itemId):getId() == 0 then
			return "unknown item " .. offer.itemId
		end
		return nil
	end,
	view = function(offer)
		return {type = "item", item = ItemType(offer.itemId):getClientId(), count = offer.count}
	end,
	check = function()
		-- Wydawanie przedmiotow siedzi w data/scripts/lib/znote_shop.lua. Bez niego (np. po
		-- przeladowaniu samych bibliotek) nie sprzedajemy, zamiast wydawac inna droga.
		if type(rawget(_G, "ZnoteShop")) ~= "table" or type(ZnoteShop.deliverItems) ~= "function" then
			return false, "Items cannot be delivered right now. Please try again later."
		end
		return true
	end,
	deliver = function(player, offer)
		local delivered, toInbox = ZnoteShop.deliverItems(player, offer.itemId, offer.count)
		if not delivered then
			return false
		end
		if toInbox and toInbox > 0 then
			return true, "There was no room to carry everything, so part of it is waiting in your inbox."
		end
		return true
	end,
}

GAME_SHOP.kinds.runeeffect = {
	validate = function(offer)
		local effects = rawget(_G, "RUNE_EFFECTS")
		if type(effects) ~= "table" or type(effects.definitions) ~= "table" then
			return "RUNE_EFFECTS is not loaded"
		end
		if not isInteger(offer.effect, 1, effects.maxId or 999) or not effects.definitions[offer.effect] then
			return "unknown rune effect " .. tostring(offer.effect)
		end
		if type(offer.image) ~= "string" or not offer.image:match("^[%w_%-]+$") then
			return "image must be a file name from data/images/runeeffects without .png"
		end
		return nil
	end,
	view = function(offer)
		return {type = "image", image = "/images/runeeffects/" .. offer.image}
	end,
	check = function(player, offer)
		-- Storage, a nie RUNE_EFFECTS.has: konto z dostepem "ma" wszystkie efekty bez kupowania.
		if player:getStorageValue(RUNE_EFFECTS.storageUnlockBase + offer.effect) > 0 then
			return false, "You already own this rune effect."
		end
		return true
	end,
	deliver = function(player, offer)
		return RUNE_EFFECTS.grant(player, offer.effect) == true
	end,
}

GAME_SHOP.kinds.mount = {
	validate = function(offer)
		if not isInteger(offer.mount, 1, 65535) or not isInteger(offer.looktype, 1, 65535) then
			return "mount and looktype must be ids"
		end
		for _, mount in ipairs(Game.getMounts()) do
			if mount.id == offer.mount then
				if mount.clientId ~= offer.looktype then
					return string.format("mount %d has clientid %d, not %d", offer.mount, mount.clientId, offer.looktype)
				end
				return nil
			end
		end
		return "unknown mount " .. offer.mount
	end,
	view = function(offer)
		return {type = "outfit", outfit = outfitView(offer.looktype, true)}
	end,
	check = function(player, offer)
		-- Wszystkie mounty w mounts.xml sa premium, a Player::hasMount bez premium zwraca
		-- false takze dla oswojonego mounta. Bez tego warunku gracz kupilby cos, czego nie
		-- uzyje, i moglby kupic to drugi raz.
		if not player:isPremium() then
			return false, "Mounts can only be ridden with a Premium Account. Get Premium first."
		end
		if player:hasMount(offer.mount) then
			return false, "You already have this mount."
		end
		return true
	end,
	deliver = function(player, offer)
		return player:addMount(offer.mount) == true
	end,
}

GAME_SHOP.kinds.pet = {
	validate = function(offer)
		local pets = rawget(_G, "PETS")
		if type(pets) ~= "table" or type(pets.definitions) ~= "table" then
			return "PETS is not loaded"
		end
		if not isInteger(offer.pet, 1, pets.maxId or 999) or not pets.definitions[offer.pet] then
			return "unknown pet " .. tostring(offer.pet)
		end
		return nil
	end,
	view = function(offer)
		return {type = "outfit", outfit = outfitView(PETS.definitions[offer.pet].looktype)}
	end,
	check = function(player, offer)
		-- Storage, a nie PETS.has: konto z dostepem "ma" wszystkie pety bez kupowania.
		if player:getStorageValue(PETS.storageUnlockBase + offer.pet) > 0 then
			return false, "You already own this pet."
		end
		return true
	end,
	deliver = function(player, offer)
		return PETS.grant(player, offer.pet) == true
	end,
}

GAME_SHOP.kinds.premium = {
	validate = function(offer)
		if not isInteger(offer.days, 1, 365) then
			return "days must be 1..365"
		end
		if not isInteger(offer.icon, 1, 65535) or ItemType(offer.icon):getId() == 0 then
			return "icon must be an item id"
		end
		return nil
	end,
	view = function(offer)
		return {type = "item", item = ItemType(offer.icon):getClientId(), count = 1}
	end,
	check = function()
		return true
	end,
	deliver = function(player, offer)
		-- Dni dochodza do trwajacego premium, a nie zastepuja go. Silnik zapisuje date od razu.
		local base = math.max(os.time(), player:getPremiumEndsAt())
		player:setPremiumEndsAt(base + offer.days * 86400)
		return true
	end,
}

-- === katalog ===

local function iconView(icon)
	if type(icon) ~= "table" then
		return nil
	end
	if icon.item ~= nil then
		if not isInteger(icon.item, 1, 65535) or ItemType(icon.item):getId() == 0 then
			return nil
		end
		return {type = "item", item = ItemType(icon.item):getClientId(), count = 1}
	end
	if icon.image ~= nil then
		if type(icon.image) ~= "string" or icon.image == "" then
			return nil
		end
		return {type = "image", image = icon.image}
	end
	if icon.looktype ~= nil then
		if not isInteger(icon.looktype, 1, 65535) then
			return nil
		end
		return {type = "outfit", outfit = outfitView(icon.looktype)}
	end
	return nil
end

-- Tekst bledu definicji oferty albo nil.
local function offerProblem(offer, known)
	if type(offer) ~= "table" then
		return "not a table"
	end
	if type(offer.id) ~= "string" or #offer.id < 1 or #offer.id > 64 or not offer.id:match("^[a-z0-9%-]+$") then
		return "id must be 1..64 characters of a-z, 0-9 and -"
	end
	if known[offer.id] then
		return "duplicate id"
	end
	if type(offer.title) ~= "string" or #offer.title < 1 or #offer.title > 100 then
		return "title must be 1..100 characters"
	end
	if type(offer.description) ~= "string" or #offer.description > 255 then
		return "description must be a text of at most 255 characters"
	end
	if not isInteger(offer.cost, 1, GAME_SHOP.maxCost) then
		return "cost must be a whole number 1.." .. GAME_SHOP.maxCost
	end
	local kind = GAME_SHOP.kinds[offer.kind]
	if not kind then
		return "unknown kind " .. tostring(offer.kind)
	end
	local ok, reason = pcall(kind.validate, offer)
	if not ok then
		return "validation failed: " .. tostring(reason)
	end
	return reason
end

-- Sprawdza oferte i buduje: liste zakladek dla klienta (client), oferty w tej samej
-- kolejnosci (offers[zakladka][pozycja]) i indeks po kluczu (byId). Bledny wpis jest
-- pomijany i opisany w problems - zla oferta nie moze polozyc serwera ani calego sklepu.
function GAME_SHOP.build(source)
	local catalog = {client = {}, offers = {}, byId = {}, problems = {}}
	local function problem(text)
		catalog.problems[#catalog.problems + 1] = text
	end
	if type(source) ~= "table" then
		problem("the offer list (GAME_SHOP_OFFERS) is missing")
		return catalog
	end

	for sourceIndex, category in ipairs(source) do
		local label = "category #" .. sourceIndex
		local okIcon, icon = pcall(iconView, type(category) == "table" and category.icon or nil)
		if type(category) ~= "table" or type(category.name) ~= "string" or category.name == "" then
			problem(label .. ": no name")
		elseif not okIcon or not icon then
			problem(label .. " (" .. category.name .. "): bad icon")
		elseif type(category.offers) ~= "table" then
			problem(label .. " (" .. category.name .. "): no offers")
		else
			local views, offers = {}, {}
			for offerIndex, offer in ipairs(category.offers) do
				local reason = offerProblem(offer, catalog.byId)
				local view
				if not reason then
					local okView, built = pcall(GAME_SHOP.kinds[offer.kind].view, offer)
					if okView and type(built) == "table" then
						view = built
					else
						reason = "cannot be shown: " .. tostring(built)
					end
				end
				if reason then
					problem(string.format("%s, offer #%d (%s): %s", category.name, offerIndex,
						type(offer) == "table" and tostring(offer.id) or "?", reason))
				else
					view.id, view.cost, view.title, view.description = offer.id, offer.cost, offer.title, offer.description
					views[#views + 1] = view
					offers[#offers + 1] = offer
					catalog.byId[offer.id] = {offer = offer, view = view}
				end
			end

			if #offers == 0 then
				problem(label .. " (" .. category.name .. "): no valid offers")
			else
				icon.name = category.name
				icon.offers = views
				catalog.client[#catalog.client + 1] = icon
				catalog.offers[#catalog.offers + 1] = offers
			end
		end
	end
	return catalog
end

-- Wczytuje plik oferty. Plik jest edytowany recznie, wiec literowka w nim nie moze polozyc
-- bibliotek serwera: blad trafia do logu, a sklep zostaje przy poprzedniej ofercie (po
-- /reload global) albo jest pusty (po restarcie). Zwraca true, gdy plik sie wczytal.
function GAME_SHOP.loadOffers()
	state.catalog = nil
	local ok, reason = pcall(dofile, GAME_SHOP.offersFile)
	if not ok then
		log("the offer file could not be loaded (" .. tostring(reason) .. ") - "
			.. (type(rawget(_G, "GAME_SHOP_OFFERS")) == "table" and "keeping the previous offer" or "the shop is empty"))
	end
	return ok
end

-- Katalog buduje sie przy pierwszej prosbie (wtedy sa juz przedmioty, mounty i RUNE_EFFECTS).
function GAME_SHOP.getCatalog()
	if not state.catalog then
		state.catalog = GAME_SHOP.build(rawget(_G, "GAME_SHOP_OFFERS"))
		for _, text in ipairs(state.catalog.problems) do
			log("offer skipped - " .. text)
		end
	end
	return state.catalog
end

-- === wysylka do klienta ===

-- Klient sklada JSON z kawalkow: "S" poczatek, "P" srodek, "E" koniec; wiadomosc bez
-- takiego znaku na poczatku (JSON zaczyna sie od "{") jest cala (gamelib/protocolgame.lua).
function GAME_SHOP.send(player, action, data, status)
	local buffer = json.encode({action = action, data = data, status = status})
	local limit = GAME_SHOP.chunkBytes
	if #buffer <= limit then
		player:sendExtendedOpcode(GAME_SHOP.opcode, buffer)
		return
	end

	local parts = {}
	for offset = 1, #buffer, limit do
		parts[#parts + 1] = buffer:sub(offset, offset + limit - 1)
	end
	for index, part in ipairs(parts) do
		local prefix = index == 1 and "S" or (index == #parts and "E" or "P")
		player:sendExtendedOpcode(GAME_SHOP.opcode, prefix .. part)
	end
end

-- Saldo punktow konta albo nil, gdy baza nie odpowiedziala.
function GAME_SHOP.getPoints(accountId)
	local resultId = db.storeQuery("SELECT `premium_points` FROM `accounts` WHERE `id` = " .. accountId)
	if resultId == false then
		return nil
	end
	local points = result.getNumber(resultId, "premium_points")
	result.free(resultId)
	return points
end

function GAME_SHOP.status(player)
	return {points = GAME_SHOP.getPoints(player:getAccountId()) or 0, buyUrl = GAME_SHOP.buyUrl}
end

function GAME_SHOP.message(player, title, text, withStatus)
	GAME_SHOP.send(player, "message", {title = title, msg = text}, withStatus and GAME_SHOP.status(player) or nil)
end

function GAME_SHOP.sendCatalog(player)
	GAME_SHOP.send(player, "categories", GAME_SHOP.getCatalog().client, GAME_SHOP.status(player))
end

-- === zamowienia (tabela shop_history) ===

local function readOrder(orderId)
	local resultId = db.storeQuery("SELECT `account_id`, `offer`, `cost`, `state` FROM `shop_history` WHERE `id` = " .. orderId)
	if resultId == false then
		return nil
	end
	local order = {
		accountId = result.getNumber(resultId, "account_id"),
		offer = result.getString(resultId, "offer"),
		cost = result.getNumber(resultId, "cost"),
		state = result.getNumber(resultId, "state"),
	}
	result.free(resultId)
	return order
end

local function orderState(orderId)
	local order = readOrder(orderId)
	return order and order.state or nil
end

-- Zaklada wiersz zamowienia. Zwraca jego id albo nil, gdy sie nie udalo (np. brak tabeli).
local function reserve(player, offer)
	local accountId = player:getAccountId()
	local inserted = db.query(string.format(
		"INSERT INTO `shop_history` (`account_id`, `player_id`, `offer`, `title`, `cost`, `state`, `time`) VALUES (%d, %d, %s, %s, %d, %d, %d)",
		accountId, player:getGuid(), db.escapeString(offer.id), db.escapeString(offer.title), offer.cost,
		GAME_SHOP.STATE_RESERVED, os.time()))
	if inserted == false then
		return nil
	end

	local orderId = db.lastInsertId()
	if not isInteger(orderId, 1, 2147483647) then
		return nil
	end
	-- lastInsertId dotyczy calego polaczenia: upewniamy sie, ze to nasz wiersz.
	local order = readOrder(orderId)
	if not order or order.accountId ~= accountId or order.offer ~= offer.id or order.cost ~= offer.cost
		or order.state ~= GAME_SHOP.STATE_RESERVED then
		return nil
	end
	return orderId
end

-- Pobiera punkty i oznacza wiersz jednym zapytaniem (jedna transakcja InnoDB): albo oba,
-- albo nic. Zwraca stan wiersza po zapytaniu (CHARGED = punkty zeszly) albo nil.
local function charge(orderId)
	db.query(string.format(
		"UPDATE `accounts` AS `a` INNER JOIN `shop_history` AS `h` ON `h`.`account_id` = `a`.`id` "
		.. "SET `a`.`premium_points` = `a`.`premium_points` - `h`.`cost`, `h`.`state` = %d "
		.. "WHERE `h`.`id` = %d AND `h`.`state` = %d AND `h`.`cost` > 0 AND `a`.`premium_points` >= `h`.`cost`",
		GAME_SHOP.STATE_CHARGED, orderId, GAME_SHOP.STATE_RESERVED))
	return orderState(orderId)
end

-- Oddaje punkty za zamowienie, ktorego nie dalo sie wydac. true tylko po potwierdzeniu.
local function refund(orderId)
	db.query(string.format(
		"UPDATE `accounts` AS `a` INNER JOIN `shop_history` AS `h` ON `h`.`account_id` = `a`.`id` "
		.. "SET `a`.`premium_points` = `a`.`premium_points` + `h`.`cost`, `h`.`state` = %d "
		.. "WHERE `h`.`id` = %d AND `h`.`state` = %d",
		GAME_SHOP.STATE_REFUNDED, orderId, GAME_SHOP.STATE_CHARGED))
	return orderState(orderId) == GAME_SHOP.STATE_REFUNDED
end

-- Usuwa rezerwacje, za ktora nie pobrano punktow. Oplaconego wiersza nie ruszy.
local function release(orderId)
	db.query(string.format("DELETE FROM `shop_history` WHERE `id` = %d AND `state` = %d",
		orderId, GAME_SHOP.STATE_RESERVED))
end

local function finish(orderId)
	return db.query(string.format("UPDATE `shop_history` SET `state` = %d WHERE `id` = %d AND `state` = %d",
		GAME_SHOP.STATE_DELIVERED, orderId, GAME_SHOP.STATE_CHARGED)) ~= false
end

-- === zakup ===

function GAME_SHOP.buy(player, data)
	if type(data) ~= "table" then
		return
	end

	if tooSoon(state.lastBuy, player:getGuid(), GAME_SHOP.buyInterval) then
		GAME_SHOP.message(player, "Shop", "Please wait a moment before your next purchase.")
		return
	end

	-- Klient wskazuje oferte pozycja na liscie, ktora dostal. Klucz, nazwa i cena musza sie
	-- zgadzac z biezaca oferta - inaczej okno pokazuje stara liste i gracz kupilby co innego.
	local offers = GAME_SHOP.getCatalog().offers[tonumber(data.category) or 0]
	local offer = offers and offers[tonumber(data.offer) or 0]
	if not offer or data.id ~= offer.id or data.title ~= offer.title or tonumber(data.cost) ~= offer.cost then
		GAME_SHOP.sendCatalog(player)
		GAME_SHOP.message(player, "Shop", "This offer has changed. The shop has been refreshed - please try again.")
		return
	end

	local kind = GAME_SHOP.kinds[offer.kind]
	local allowed, reason = kind.check(player, offer)
	if not allowed then
		GAME_SHOP.message(player, "Shop", reason or "You cannot buy this right now.")
		return
	end

	local accountId = player:getAccountId()
	local points = GAME_SHOP.getPoints(accountId)
	if not points then
		GAME_SHOP.message(player, "Shop", "The shop is temporarily unavailable. Please try again later.")
		return
	end
	if points < offer.cost then
		GAME_SHOP.message(player, "Shop", string.format("You need %d more points to buy %s.",
			offer.cost - points, offer.title), true)
		return
	end

	local orderId = reserve(player, offer)
	if not orderId then
		log(string.format("%s (account %d): could not reserve an order for %s - is the shop_history table there?",
			player:getName(), accountId, offer.id))
		GAME_SHOP.message(player, "Shop", "The shop is temporarily unavailable. Please try again later.")
		return
	end

	local orderStateNow = charge(orderId)
	if orderStateNow == nil then
		orderStateNow = orderState(orderId) -- drugi odczyt, zanim uznamy stan za nieznany
	end
	if orderStateNow ~= GAME_SHOP.STATE_CHARGED then
		if orderStateNow == GAME_SHOP.STATE_RESERVED then
			-- punkty nie zeszly: saldo zmienilo sie miedzy sprawdzeniem a pobraniem
			release(orderId)
			GAME_SHOP.message(player, "Shop", string.format("You do not have enough points to buy %s.", offer.title), true)
		else
			log(string.format("order %d (%s, account %d, %s, %d points): state UNKNOWN after charging - nothing was delivered, check the row by hand",
				orderId, player:getName(), accountId, offer.id, offer.cost))
			GAME_SHOP.message(player, "Shop", string.format(
				"Your purchase could not be confirmed. If points were taken, contact the staff and quote order #%d.", orderId))
		end
		return
	end

	local ok, delivered, note = pcall(kind.deliver, player, offer)
	if not ok or not delivered then
		local refunded = refund(orderId)
		log(string.format("order %d (%s, account %d, %s): delivery failed%s - %s", orderId, player:getName(),
			accountId, offer.id, ok and "" or (" with an error: " .. tostring(delivered)),
			refunded and (offer.cost .. " points returned")
				or ("POINTS COULD NOT BE RETURNED - the account is owed " .. offer.cost .. " points")))
		if refunded then
			GAME_SHOP.message(player, "Shop", string.format("%s could not be delivered, so your %d points have been returned.",
				offer.title, offer.cost), true)
		else
			GAME_SHOP.message(player, "Shop", string.format(
				"%s could not be delivered and the points could not be returned automatically. Contact the staff and quote order #%d.",
				offer.title, orderId), true)
		end
		return
	end

	if not finish(orderId) then
		log(string.format("order %d was delivered, but its row could not be marked as delivered", orderId))
	end
	-- Punkty zeszly w bazie od razu, a plecak, storage i mounty zapisuja sie dopiero przy
	-- zapisie postaci. Zapis teraz, zeby awaria serwera nie zabrala zakupu.
	player:save()
	log(string.format("%s (account %d) bought %s for %d points (order %d)", player:getName(), accountId,
		offer.id, offer.cost, orderId))
	GAME_SHOP.message(player, "Purchase complete", string.format("You bought %s for %d points.%s",
		offer.title, offer.cost, note and (" " .. note) or ""), true)
end

-- === historia ===

function GAME_SHOP.sendHistory(player)
	if tooSoon(state.lastHistory, player:getGuid(), GAME_SHOP.historyInterval) then
		return -- klient pokazuje wtedy liste, ktora juz ma
	end

	local catalog = GAME_SHOP.getCatalog()
	local history = {}
	local resultId = db.storeQuery(string.format(
		"SELECT `offer`, `title`, `cost`, `time` FROM `shop_history` WHERE `account_id` = %d AND `state` = %d ORDER BY `id` DESC LIMIT %d",
		player:getAccountId(), GAME_SHOP.STATE_DELIVERED, GAME_SHOP.historyLimit))
	if resultId ~= false then
		repeat
			-- obrazek z biezacej oferty, jesli jeszcze istnieje; nazwa i cena z dnia zakupu
			local entry = {type = "image", image = ""}
			local known = catalog.byId[result.getString(resultId, "offer")]
			if known then
				entry = {}
				for key, value in pairs(known.view) do
					entry[key] = value
				end
			end
			entry.title = result.getString(resultId, "title")
			entry.cost = result.getNumber(resultId, "cost")
			entry.description = "Bought on " .. os.date("%Y-%m-%d %H:%M", result.getNumber(resultId, "time")) .. "."
			history[#history + 1] = entry
		until not result.next(resultId)
		result.free(resultId)
	end
	GAME_SHOP.send(player, "history", history)
end

-- === opcode ===

function GAME_SHOP.handleOpcode(player, buffer)
	local ok, request = pcall(json.decode, buffer)
	if not ok or type(request) ~= "table" then
		return
	end

	local action = request.action
	if action == "init" then
		-- Klient prosi przy wejsciu do gry i przy kazdym otwarciu okna.
		if tooSoon(state.lastInit, player:getGuid(), GAME_SHOP.initInterval) then
			return
		end
		GAME_SHOP.sendCatalog(player)
	elseif action == "buy" then
		GAME_SHOP.buy(player, request.data)
	elseif action == "history" then
		GAME_SHOP.sendHistory(player)
	end
end

GAME_SHOP.loadOffers()
