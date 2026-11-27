-- Realizacja zamowien ze sklepu ZnoteAAC po stronie serwera gry: jedna sciezka dla
-- automatu (globalevent co 30 s) i dla komendy !shop.
--
-- Wczesniej oba skrypty mialy wlasne kopie tej logiki i obie robily to samo zle:
--   * `DELETE` zlecenia szedl bez sprawdzenia wyniku, a produkt byl wydawany zawsze -
--     przy odmowie bazy zlecenie zostawalo i przedmiot wychodzil ponownie co 30 sekund;
--   * `player:addItem` z domyslnym canDropOnMap = true kladl zakup na ZIEMI, gdy gracz
--     nie mial miejsca, a zlecenie i tak znikalo jako odebrane;
--   * automat liczyl wolne sloty wzorem floor(count / 100) + 1 (100 sztuk = "2 sloty").
--
-- Kolejnosc jest teraz stala: (1) sprawdzenia, ktore moga odmowic bez skutkow,
-- (2) zajecie zlecenia - DELETE musi sie udac, (3) wydanie droga, ktora nie upuszcza
-- na mape, (4) gdyby wydanie mimo wszystko zawiodlo - zlecenie wraca do tabeli.

ZnoteShop = {}

ZnoteShop.TYPE_ITEM = 1
ZnoteShop.TYPE_OUTFIT = 5
ZnoteShop.TYPE_MOUNT = 6
ZnoteShop.TYPE_HOUSE = 7

ZnoteShop.typeNames = {
	"itemids",
	"pending premium (skip)",
	"pending gender change (skip)",
	"pending character name change (skip)",
	"Outfit and addons",
	"Mounts",
	"Instant house purchase"
}

-- Pola zlecenia potrzebne do realizacji i do ewentualnego odtworzenia wiersza.
ZnoteShop.orderColumns = "`shop`.`id`, `shop`.`account_id`, `shop`.`type`, `shop`.`itemid`, `shop`.`count`, `shop`.`time`"

function ZnoteShop.readOrder(resultId)
	return {
		id = result.getNumber(resultId, "id"),
		accountId = result.getNumber(resultId, "account_id"),
		type = result.getNumber(resultId, "type"),
		itemId = result.getNumber(resultId, "itemid"),
		count = result.getNumber(resultId, "count"),
		time = result.getNumber(resultId, "time"),
	}
end

local function log(message)
	print("[Znote shop] " .. message)
end

-- Zajmuje zlecenie. true tylko wtedy, gdy baza potwierdzila usuniecie wiersza.
local function claim(order)
	return db.query("DELETE FROM `znote_shop_orders` WHERE `id` = " .. order.id) ~= false
end

-- Wydanie zawiodlo juz po zajeciu zlecenia: wiersz wraca, zeby zakup nie przepadl.
local function restore(order, reason)
	local restored = db.query(string.format(
		"INSERT INTO `znote_shop_orders` (`id`, `account_id`, `type`, `itemid`, `count`, `time`) VALUES (%d, %d, %d, %d, %d, %d)",
		order.id, order.accountId, order.type, order.itemId, order.count, order.time)) ~= false
	log(string.format("order %d (%s) %s", order.id, reason,
		restored and "returned to the queue" or "COULD NOT BE RESTORED - account " .. order.accountId
			.. " is owed type " .. order.type .. " item " .. order.itemId .. " x" .. order.count))
end

-- Kladzie zakup w plecaku, a gdy nie ma miejsca albo udzwigu - w skrzynce (inbox).
-- Nigdy na ziemi. Zwraca true i liczbe sztuk, ktore trafily do skrzynki, albo false.
local function deliverItems(player, itemId, count)
	local itemType = ItemType(itemId)
	if itemType:getId() == 0 or count < 1 then
		return false
	end

	-- Stos idzie po 100, przedmiot z ladunkami jako jedna sztuka o danym subtype,
	-- reszta po jednej sztuce.
	local parts = {}
	if itemType:isStackable() then
		local remaining = count
		while remaining > 0 do
			local part = math.min(100, remaining)
			parts[#parts + 1] = part
			remaining = remaining - part
		end
	elseif itemType:hasSubType() then
		parts[1] = count
	else
		for _ = 1, count do
			parts[#parts + 1] = 1
		end
	end

	local inbox = player:getInbox()
	local delivered, toInbox = {}, 0
	for _, part in ipairs(parts) do
		local item = Game.createItem(itemId, part)
		local placed = false
		if item then
			if player:addItemEx(item, false) == RETURNVALUE_NOERROR then
				placed = true
			elseif inbox and inbox:addItemEx(item, INDEX_WHEREEVER, FLAG_NOLIMIT) == RETURNVALUE_NOERROR then
				placed = true
				toInbox = toInbox + 1
			else
				item:remove()
			end
		end

		if not placed then
			-- wszystko albo nic: cofamy to, co juz weszlo
			for _, previous in ipairs(delivered) do
				previous:remove()
			end
			return false
		end
		delivered[#delivered + 1] = item
	end
	return true, toInbox
end

-- Ta sama droga wydaje zakupy ze sklepu w grze (data/lib/core/shop.lua, okno Shop klienta),
-- zeby "plecak, potem skrzynka, nigdy ziemia" bylo napisane tylko raz.
ZnoteShop.deliverItems = deliverItems

-- Realizuje jedno zlecenie dla gracza bedacego w grze.
-- Zwraca "delivered", "skipped" (nic nie zrobiono, zlecenie zostaje) albo "ignored"
-- (typ obslugiwany przez strone, nie przez gre).
function ZnoteShop.process(player, order)
	if order.type == ZnoteShop.TYPE_ITEM then
		local itemType = ItemType(order.itemId)
		if itemType:getId() == 0 or order.count < 1 then
			log(string.format("order %d has an unknown item %d or count %d", order.id, order.itemId, order.count))
			return "skipped"
		end
		if not claim(order) then
			log(string.format("order %d could not be claimed (database refused the DELETE)", order.id))
			return "skipped"
		end

		local delivered, toInbox = deliverItems(player, order.itemId, order.count)
		if not delivered then
			restore(order, "item delivery failed")
			player:sendTextMessage(MESSAGE_STATUS_WARNING, "Your shop order could not be delivered right now. It will be retried.")
			return "skipped"
		end

		player:sendTextMessage(MESSAGE_INFO_DESCR, string.format("Congratulations! You have received %dx %s!%s",
			order.count, itemType:getName(),
			toInbox > 0 and " There was no room to carry everything, so part of it is waiting in your inbox." or ""))
		log(string.format("[%s] received %dx %s (order %d)", player:getName(), order.count, itemType:getName(), order.id))
		return "delivered"
	end

	if order.type == ZnoteShop.TYPE_OUTFIT then
		-- itemid niesie jeden albo dwa looktype'y (meski * 1000 + zenski), count to addon
		local itemId = order.itemId
		local outfits = {}
		if itemId > 1000 then
			local first = math.floor(itemId / 1000)
			outfits[#outfits + 1] = first
			itemId = itemId - first * 1000
		end
		outfits[#outfits + 1] = itemId

		local missing = {}
		for _, outfitId in ipairs(outfits) do
			if not player:hasOutfit(outfitId, order.count) then
				missing[#missing + 1] = outfitId
			end
		end
		if #missing == 0 then
			player:sendTextMessage(MESSAGE_STATUS_WARNING, "You already have this outfit and addon!")
			return "skipped"
		end
		if not claim(order) then
			log(string.format("order %d could not be claimed (database refused the DELETE)", order.id))
			return "skipped"
		end

		for _, outfitId in ipairs(missing) do
			player:addOutfit(outfitId)
			player:addOutfitAddon(outfitId, order.count)
		end
		player:sendTextMessage(MESSAGE_INFO_DESCR, "Congratulations! You have received a new outfit!")
		log(string.format("[%s] received outfit %s with addon %d (order %d)", player:getName(),
			table.concat(missing, "/"), order.count, order.id))
		return "delivered"
	end

	if order.type == ZnoteShop.TYPE_MOUNT then
		if Game.getClientVersion().min < 870 then
			return "ignored"
		end
		if player:hasMount(order.itemId) then
			player:sendTextMessage(MESSAGE_STATUS_WARNING, "You already have this mount!")
			return "skipped"
		end
		if not claim(order) then
			log(string.format("order %d could not be claimed (database refused the DELETE)", order.id))
			return "skipped"
		end
		if not player:addMount(order.itemId) then
			restore(order, "mount " .. order.itemId .. " could not be added")
			return "skipped"
		end
		player:sendTextMessage(MESSAGE_INFO_DESCR, "Congratulations! You have received a new mount!")
		log(string.format("[%s] received mount %d (order %d)", player:getName(), order.itemId, order.id))
		return "delivered"
	end

	if order.type == ZnoteShop.TYPE_HOUSE then
		-- count to guid kupujacego: zalogowana postac nie musi byc ta, ktora kupila dom
		local house = House(order.itemId)
		if not house then
			log(string.format("order %d: house %d does not exist", order.id, order.itemId))
			return "skipped"
		end
		local buyerQuery = db.storeQuery("SELECT `name` FROM `players` WHERE `id` = " .. order.count .. " LIMIT 1")
		if buyerQuery == false then
			log(string.format("order %d: buyer with id %d does not exist", order.id, order.count))
			return "skipped"
		end
		local buyerName = result.getString(buyerQuery, "name")
		result.free(buyerQuery)

		if not claim(order) then
			log(string.format("order %d could not be claimed (database refused the DELETE)", order.id))
			return "skipped"
		end
		house:setOwnerGuid(order.count)
		player:sendTextMessage(MESSAGE_INFO_DESCR, "You have successfully bought the house " .. house:getName()
			.. " on " .. buyerName .. ", be sure to have the money for the rent in the bank.")
		log(string.format("[%s] received house %s (order %d)", buyerName, house:getName(), order.id))
		return "delivered"
	end

	-- Typy 2-4 (premium, zmiana plci, zmiana imienia) realizuje strona.
	-- Wlasne typy (8+) dopisuje sie tutaj.
	return "ignored"
end
