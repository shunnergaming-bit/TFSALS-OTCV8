-- Ukonczenie startowych zadan z data/XML/quests.xml.
--
-- Kazda z trzech misji konczy sie przy storage = 2, a serwer umial je tylko ZACZAC
-- (storage = 1 przy logowaniu albo w dialogu QUEST NPC) - nic nigdy nie ustawialo
-- dwojki, wiec dotarcie we wskazane miejsce nie konczylo zadania. Opis misji mowi
-- "idz za strzalka do pozycji X", wiec warunkiem jest wejscie w poblize tej pozycji.
--
-- Pozycje sa te same, co w opisach misji w quests.xml - zmieniac razem.
local RADIUS = 2

local quests = {
	{storage = 1001, name = "The Beggining", position = Position(4134, 2948, 6)},
	{storage = 1002, name = "Leave the City", position = Position(4133, 3066, 6)},
	{storage = 1003, name = "The Begging 2", position = Position(4133, 3066, 6)},
}

-- Dwa zadania koncza sie w tym samym miejscu, wiec zbieramy je per kratka.
local byTile = {}
local event = MoveEvent()

for _, quest in ipairs(quests) do
	for dx = -RADIUS, RADIUS do
		for dy = -RADIUS, RADIUS do
			local x, y, z = quest.position.x + dx, quest.position.y + dy, quest.position.z
			local key = x .. ":" .. y .. ":" .. z
			if not byTile[key] then
				byTile[key] = {}
				event:position(Position(x, y, z))
			end
			table.insert(byTile[key], quest)
		end
	end
end

function event.onStepIn(creature, item, position, fromPosition)
	local player = creature:getPlayer()
	if not player then
		return true
	end

	for _, quest in ipairs(byTile[position.x .. ":" .. position.y .. ":" .. position.z] or {}) do
		-- tylko zadanie w toku: nie zaczete (-1) i ukonczone (2) zostaja bez zmian
		if player:getStorageValue(quest.storage) == 1 then
			player:setStorageValue(quest.storage, 2)
			player:sendTextMessage(MESSAGE_EVENT_ADVANCE, string.format("Quest completed: %s.", quest.name))
		end
	end
	return true
end

event:type("stepin")
event:register()
