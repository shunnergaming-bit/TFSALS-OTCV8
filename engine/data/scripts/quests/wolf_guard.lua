-- Misja straznika przejscia (lib/core/wolf_guard.lua): licznik zabitych wilkow i blokada kratek.

local kill = CreatureEvent("WolfGuardKill")

function kill.onKill(creature, target)
	local player = creature:getPlayer()
	if player and WOLF_GUARD then
		WOLF_GUARD.onKill(player, target)
	end
	return true
end

kill:register()

local login = CreatureEvent("WolfGuardLogin")

function login.onLogin(player)
	player:registerEvent("WolfGuardKill")
	return true
end

login:register()

-- Kratki przejscia: kto nie ukonczyl misji, wraca tam, skad przyszedl.
local gate = MoveEvent()
gate:type("stepin")

function gate.onStepIn(creature, item, position, fromPosition)
	local player = creature:getPlayer()
	if not player or WOLF_GUARD.mayPass(player) then
		return true
	end
	player:teleportTo(fromPosition, true)
	player:sendCancelMessage(WOLF_GUARD.blockedMessage)
	return false
end

for _, tile in ipairs(WOLF_GUARD.gate) do
	gate:position(Position(tile.x, tile.y, tile.z))
end
gate:register()
