-- Blokada kratek pilnowanych przez straznikow z lib/core/gate_guards.lua.

for _, guard in pairs(GATE_GUARDS.list) do
	local gate = MoveEvent()
	gate:type("stepin")

	function gate.onStepIn(creature, item, position, fromPosition)
		local player = creature:getPlayer()
		if not player or GATE_GUARDS.mayPass(player, guard) then
			return true
		end
		player:teleportTo(fromPosition, true)
		player:sendCancelMessage(guard.blockedMessage)
		return false
	end

	for _, tile in ipairs(guard.tiles) do
		gate:position(Position(tile.x, tile.y, tile.z))
	end
	gate:register()
end
