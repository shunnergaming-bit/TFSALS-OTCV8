-- Sockety i gemy - komendy GM (do testow).
--
--   /gem <rodzaj> [stopien] [ilosc]   daje gemy: ruby, sapphire, emerald, topaz, amethyst,
--                                     diamond; stopien 1-3 albo chipped/polished/flawless
--   /gem all [ilosc]                  po jednym stosie kazdego gema w kazdym stopniu
--   /gem chisel [ilosc]               socket chisel
--   /gem remover [ilosc]              gem remover
--   /gem sockets <0-3>                ustawia liczbe socketow pierwszego przedmiotu z plecaka
--                                     (pusty socket dochodzi na koncu, nadmiar gemow przepada)
--   /gem info                         surowe atrybuty pierwszego przedmiotu z plecaka
--
-- Przedmiot bierzemy z plecaka, nie ze slotu - zalozonych sztuk nie wolno zmieniac
-- (patrz komentarz na poczatku data/lib/core/sockets.lua).

local function firstBackpackItem(player)
	local backpack = player:getSlotItem(CONST_SLOT_BACKPACK)
	local container = backpack and backpack:isContainer() and backpack:getContainer()
	if not container then
		return nil
	end
	return container:getItem(0)
end

local function parseTier(text)
	local number = tonumber(text)
	if number then
		return SOCKETS.tiers[number] and number or nil
	end
	for tier, data in pairs(SOCKETS.tiers) do
		if data.key == text then
			return tier
		end
	end
	return nil
end

local function give(player, id, count)
	count = math.max(1, math.min(100, count or 1))
	local item = Game.createItem(id, count)
	if not item then
		return false
	end
	if player:addItemEx(item) ~= RETURNVALUE_NOERROR then
		item:remove()
		player:sendCancelMessage("No room for the item.")
		return false
	end
	return true
end

local talk = TalkAction("/gem")

function talk.onSay(player, words, param)
	if not player:getGroup():getAccess() then
		return true
	end

	local args = {}
	for word in param:gmatch("%S+") do
		args[#args + 1] = word:lower()
	end
	local command = args[1] or ""

	if command == "info" or command == "sockets" then
		local item = firstBackpackItem(player)
		if not item then
			player:sendCancelMessage("Put the item in the first slot of your backpack.")
			return false
		end
		if command == "info" then
			player:sendTextMessage(MESSAGE_INFO_DESCR, string.format(
				"sockets=%s (max %d, can=%s) mods=%s",
				tostring(item:getCustomAttribute(SOCKETS.attribute)),
				SOCKETS.maxSockets(ItemType(item:getId())),
				tostring(SOCKETS.canSocket(item)),
				tostring(item:getAttribute("mods"))))
			return false
		end
		local count = tonumber(args[2])
		if not count or count < 0 or count > SOCKETS.maxPerItem then
			player:sendCancelMessage("Usage: /gem sockets <0-3>")
			return false
		end
		if not SOCKETS.canSocket(item) or RARITY.isEquipped(item) then
			player:sendCancelMessage("This item cannot have sockets.")
			return false
		end
		local entries = SOCKETS.read(item)
		while #entries > count do
			table.remove(entries)
		end
		while #entries < count do
			entries[#entries + 1] = {empty = true}
		end
		SOCKETS.write(item, entries)
		SOCKETS.refreshTooltips(player)
		player:sendTextMessage(MESSAGE_INFO_DESCR, string.format("%s: %d sockets.", item:getName(), count))
		return false
	end

	if command == "chisel" then
		give(player, SOCKETS.chiselId, tonumber(args[2]))
		return false
	end
	if command == "remover" then
		give(player, SOCKETS.removerId, tonumber(args[2]))
		return false
	end
	if command == "all" then
		for _, gem in ipairs(SOCKETS.gems) do
			for _, id in ipairs(gem.ids) do
				give(player, id, tonumber(args[2]))
			end
		end
		return false
	end

	local gem = SOCKETS.gemByKey(command)
	if not gem then
		player:sendCancelMessage("Usage: /gem <ruby|sapphire|emerald|topaz|amethyst|diamond|all|chisel|remover|sockets|info> [tier] [count]")
		return false
	end
	local tier = args[2] and parseTier(args[2]) or 1
	if not tier then
		player:sendCancelMessage("Tier: 1-3 or chipped, polished, flawless.")
		return false
	end
	give(player, gem.ids[tier], tonumber(args[3]))
	return false
end

-- silnik wymaga tez konta GOD, tak jak przy /i (audyt 26.11.2026, znalezisko 05-06)
talk:access(true)
talk:accountType(ACCOUNT_TYPE_GOD)
talk:separator(" ")
talk:register()
