-- Teleport na 4116, 3200, 6 (prosba usera 24.11.2026, notes/29-npc-i-spawny.md).
-- NA RAZIE przenosi gracza do swiatyni jego miasta - tam, gdzie komenda /t. DOCELOWO ma to byc
-- wejscie na exp: wtedy wystarczy podmienic cel w destinationFor.
local POSITION = Position(4116, 3200, 6)
local FORCEFIELD = 1387 -- "magic forcefield": sam wyglad, przedmiot nie ma wlasnego celu

local function destinationFor(player)
	return player:getTown():getTemplePosition()
end

local teleport = MoveEvent()
teleport:type("stepin")

function teleport.onStepIn(creature, item, position, fromPosition)
	local player = creature:getPlayer()
	if not player then
		return true
	end
	local destination = destinationFor(player)
	position:sendMagicEffect(CONST_ME_TELEPORT)
	player:teleportTo(destination)
	destination:sendMagicEffect(CONST_ME_TELEPORT)
	return true
end

teleport:position(POSITION)
teleport:register()

-- Na mapie moze nie byc w tym miejscu zadnego portalu: przy starcie serwera stawiamy jego wyglad,
-- jesli go tam nie ma (przedmiot nie zapisuje sie w mapie, wiec robimy to przy kazdym starcie).
local startup = GlobalEvent("ExpTeleportStartup")

function startup.onStartup()
	local tile = Tile(POSITION)
	if not tile then
		print("[exp_teleport] brak kratki " .. POSITION.x .. ", " .. POSITION.y .. ", " .. POSITION.z .. " - teleport nie zadziala")
		return true
	end
	if not tile:getItemById(FORCEFIELD) then
		Game.createItem(FORCEFIELD, 1, POSITION)
	end
	return true
end

startup:register()
