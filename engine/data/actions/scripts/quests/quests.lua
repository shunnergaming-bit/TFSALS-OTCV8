local annihilatorReward = {1990, 2400, 2431, 2494}

-- Wydaje nagrode do ekwipunku/plecaka, nigdy na ziemie (trzeci argument addItem).
-- Zwraca true dopiero, gdy nagroda - razem z zawartoscia pudelka - naprawde trafila
-- do gracza. Storage "odebrane" byl wczesniej ustawiany bez patrzenia na wynik, wiec
-- brak miejsca zamykal skrzynie na zawsze bez nagrody.
local function giveReward(player, itemId)
	local reward = player:addItem(itemId, 1, false)
	if not reward then
		return false
	end

	if itemId == 1990 then
		-- pudelko z prezentem z Annihilatora: w srodku mis
		if not reward:addItem(2326, 1) then
			reward:remove()
			return false
		end
	end
	return true
end

function onUse(player, item, fromPosition, target, toPosition, isHotkey)
	if item.uid <= 1250 or item.uid >= 30000 then
		return false
	end

	local itemType = ItemType(item.uid)
	if itemType:getId() == 0 then
		return false
	end

	local isAnnihilator = table.contains(annihilatorReward, item.uid)
	local storage = isAnnihilator and PlayerStorageKeys.annihilatorReward or item.uid
	if player:getStorageValue(storage) ~= -1 then
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "It is empty.")
		return true
	end

	local itemWeight = itemType:getWeight()
	if player:getFreeCapacity() < itemWeight then
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, 'You have found a ' .. itemType:getName() .. ' weighing ' .. itemWeight .. ' oz it\'s too heavy.')
		return true
	end

	if not giveReward(player, item.uid) then
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, 'You have found a ' .. itemType:getName() .. ', but you have no room to take it.')
		return true
	end

	player:sendTextMessage(MESSAGE_EVENT_ADVANCE, 'You have found a ' .. itemType:getName() .. '.')
	player:setStorageValue(storage, 1)
	if isAnnihilator then
		player:addAchievement("Annihilator")
	end
	return true
end
