local globalevent = GlobalEvent("ShopSystemGlobal")

-- Realizacja zamowien siedzi w data/scripts/lib/znote_shop.lua - ta sama, ktorej
-- uzywa komenda !shop (shopsystem_talkaction.lua).
function globalevent.onThink(...)
	local shopTypes = {ZnoteShop.TYPE_ITEM, ZnoteShop.TYPE_OUTFIT, ZnoteShop.TYPE_HOUSE}
	-- If game support mount orders
	if Game.getClientVersion().min >= 870 then
		table.insert(shopTypes, ZnoteShop.TYPE_MOUNT)
	end

	local orderQuery = db.storeQuery([[
		SELECT
			MIN(`po`.`player_id`) AS `player_id`,
			]] .. ZnoteShop.orderColumns .. [[
		FROM `players_online` AS `po`
		INNER JOIN `players` AS `p`
			ON `po`.`player_id` = `p`.`id`
		INNER JOIN `znote_shop_orders` AS `shop`
			ON `p`.`account_id` = `shop`.`account_id`
		WHERE `shop`.`type` IN(]] .. table.concat(shopTypes, ",") .. [[)
		GROUP BY `shop`.`id`
	]])
	if orderQuery == false then
		return true
	end

	-- Najpierw cala lista, potem realizacja: process() sam pyta baze.
	local orders = {}
	repeat
		local order = ZnoteShop.readOrder(orderQuery)
		order.playerId = result.getNumber(orderQuery, "player_id")
		orders[#orders + 1] = order
	until not result.next(orderQuery)
	result.free(orderQuery)

	for _, order in ipairs(orders) do
		local player = Player(order.playerId)
		if player then
			local tile = Tile(player:getPosition())
			if tile and tile:hasFlag(TILESTATE_PROTECTIONZONE) then
				ZnoteShop.process(player, order)
			else
				player:sendTextMessage(MESSAGE_INFO_DESCR, "You have a pending shop order, please enter protection zone.")
			end
		end
	end
	return true
end

globalevent:interval(30000)
globalevent:register()
