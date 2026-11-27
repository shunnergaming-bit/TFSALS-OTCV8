local premiumTile = MoveEvent()
premiumTile:type("stepin")

function premiumTile.onStepIn(creature, item, position, fromPosition)
	local player = creature:getPlayer()
	if not player or player:isPremium() then
		return true
	end

	player:teleportTo(fromPosition, true)
	player:sendCancelMessage("You need a premium account to enter this area.")
	return false
end

premiumTile:position(Position(4065, 3010, 3))
premiumTile:register()
