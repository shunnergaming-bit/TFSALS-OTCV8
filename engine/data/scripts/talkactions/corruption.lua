-- Korupcja - komendy GM (do testow).
--
--   /corrupt flame [ilosc]   daje corrupted flame
--   /corrupt <wynik>         korumpuje pierwszy przedmiot z plecaka wymuszonym wynikiem:
--                            untouched, implicit, empower, sockets, ruin
--   /corrupt random          ... losowym wynikiem (jak flame)
--   /corrupt clear           zdejmuje znacznik i implicit (zmienionych afiksow nie cofa)
--   /corrupt info            surowe atrybuty pierwszego przedmiotu z plecaka

local function firstBackpackItem(player)
	local backpack = player:getSlotItem(CONST_SLOT_BACKPACK)
	local container = backpack and backpack:isContainer() and backpack:getContainer()
	return container and container:getItem(0) or nil
end

local OUTCOMES = {untouched = true, implicit = true, empower = true, sockets = true, ruin = true}

local talk = TalkAction("/corrupt")

function talk.onSay(player, words, param)
	if not player:getGroup():getAccess() then
		return true
	end

	local args = {}
	for word in param:gmatch("%S+") do
		args[#args + 1] = word:lower()
	end
	local command = args[1] or ""

	if command == "flame" then
		local count = math.max(1, math.min(100, tonumber(args[2]) or 1))
		local item = Game.createItem(CORRUPTION.flameId, count)
		if item and player:addItemEx(item) ~= RETURNVALUE_NOERROR then
			item:remove()
			player:sendCancelMessage("No room for the item.")
		end
		return false
	end

	if not (OUTCOMES[command] or command == "random" or command == "clear" or command == "info") then
		player:sendCancelMessage("Usage: /corrupt <flame|random|untouched|implicit|empower|sockets|ruin|clear|info>")
		return false
	end

	local item = firstBackpackItem(player)
	if not item then
		player:sendCancelMessage("Put the item in the first slot of your backpack.")
		return false
	end

	if command == "info" then
		player:sendTextMessage(MESSAGE_INFO_DESCR, string.format("corrupted=%s corruption=%s affixes=%s mods=%s",
			tostring(item:getCustomAttribute(CORRUPTION.attribute)),
			tostring(item:getCustomAttribute(CORRUPTION.implicitAttribute)),
			tostring(item:getCustomAttribute("affixes")),
			tostring(item:getAttribute("mods"))))
		return false
	end

	if command == "clear" then
		CORRUPTION.clear(item)
		SOCKETS.refreshTooltips(player)
		player:sendTextMessage(MESSAGE_INFO_DESCR, "Corruption removed.")
		return false
	end

	if not CORRUPTION.canCorrupt(item) then
		player:sendCancelMessage("This item cannot be corrupted (or is already corrupted).")
		return false
	end

	local outcome = CORRUPTION.corrupt(item, command ~= "random" and command or nil)
	SOCKETS.refreshTooltips(player)
	local lines = CORRUPTION.lines(item)
	player:sendTextMessage(MESSAGE_INFO_DESCR, string.format("%s: %s%s", item:getName(), outcome,
		lines and (" (" .. lines[1] .. ")") or ""))
	return false
end

-- silnik wymaga tez konta GOD, tak jak przy /i (audyt 26.11.2026, znalezisko 05-06)
talk:access(true)
talk:accountType(ACCOUNT_TYPE_GOD)
talk:separator(" ")
talk:register()
