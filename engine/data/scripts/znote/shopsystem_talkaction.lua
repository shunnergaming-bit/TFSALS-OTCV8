local talkaction = TalkAction("!shop")

-- Realizacja zamowien siedzi w data/scripts/lib/znote_shop.lua - ta sama, ktorej
-- uzywa automat (shopsystem_globalevent.lua).
function talkaction.onSay(player)
	local storage = 54073 -- Make sure to select non-used storage. This is used to prevent SQL load attacks.
	local cooldown = 15 -- in seconds.

	if player:getStorageValue(storage) > os.time() then
		player:sendTextMessage(MESSAGE_STATUS_CONSOLE_BLUE, "Can only be executed once every " .. cooldown .. " seconds. Remaining cooldown: " .. player:getStorageValue(storage) - os.time())
		return false
	end
	player:setStorageValue(storage, os.time() + cooldown)

	local orderQuery = db.storeQuery("SELECT " .. ZnoteShop.orderColumns
		.. " FROM `znote_shop_orders` AS `shop` WHERE `shop`.`account_id` = " .. player:getAccountId())
	if orderQuery == false then
		player:sendTextMessage(MESSAGE_STATUS_CONSOLE_BLUE, "You have no orders.")
		return false
	end

	-- Najpierw cala lista, potem realizacja: process() sam pyta baze.
	local orders = {}
	repeat
		orders[#orders + 1] = ZnoteShop.readOrder(orderQuery)
	until not result.next(orderQuery)
	result.free(orderQuery)

	local served = false
	for _, order in ipairs(orders) do
		if ZnoteShop.process(player, order) ~= "ignored" then
			served = true
		end
	end

	if not served then
		player:sendTextMessage(MESSAGE_STATUS_CONSOLE_BLUE, "You have no orders to process in-game.")
	end
	return false
end

talkaction:register()
