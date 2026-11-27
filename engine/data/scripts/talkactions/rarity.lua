-- System rzadkosci - komendy GM.
--
--   /rarity <itemId> [stopien] [ilvl]   tworzy przedmiot i losuje mu afiksy
--   /rarity roll [stopien] [ilvl]       przelosowuje pierwszy przedmiot z plecaka
--   /rarity clear                       zdejmuje rzadkosc z pierwszego przedmiotu w plecaku
--   /rarity info                        wypisuje surowe atrybuty tego przedmiotu
--
-- Stopien: liczba 0-5 albo nazwa (common, magic, rare, legendary, unique, mythic).
-- Bez stopnia losujemy go po wagach dropu.
--
-- Przedmiot bierzemy z plecaka, nie ze slotu. Bonusy zalozonej sztuki sa doliczane do
-- gracza przy zakladaniu i odejmowane przy zdejmowaniu - podmiana afiksow w locie
-- rozjechalaby ten bilans na stale (RARITY.canModify w data/lib/core/rarity.lua).

-- Pierwszy przedmiot z plecaka gracza.
local function firstBackpackItem(player)
	local backpack = player:getSlotItem(CONST_SLOT_BACKPACK)
	local container = backpack and backpack:isContainer() and backpack:getContainer()
	if not container then
		return nil
	end
	return container:getItem(0)
end

local function parseTier(text)
	if not text or text == "" then
		return nil
	end
	local number = tonumber(text)
	if number then
		return RARITY.tiers[number] and number or nil
	end
	return RARITY.tierByKey(text:lower())
end

local function report(player, item)
	local rarity = RARITY.describe(item)
	player:sendTextMessage(MESSAGE_INFO_DESCR, string.format("%s [%s, ilvl %d]",
		item:getName(), rarity.name, rarity.ilvl))
	for _, line in ipairs(rarity.lines) do
		player:sendTextMessage(MESSAGE_INFO_DESCR, "  " .. line)
	end
end

local talk = TalkAction("/rarity")

function talk.onSay(player, words, param)
	if not player:getGroup():getAccess() then
		return true
	end

	local args = {}
	for word in param:gmatch("%S+") do
		args[#args + 1] = word
	end

	local command = (args[1] or ""):lower()

	if command == "clear" or command == "info" or command == "roll" then
		local item = firstBackpackItem(player)
		if not item then
			player:sendCancelMessage("Put the item in the first slot of your backpack.")
			return false
		end

		if command == "info" then
			player:sendTextMessage(MESSAGE_INFO_DESCR, string.format(
				"rarity=%s mods=%s affixes=%s ilvl=%s",
				tostring(item:getAttribute("rarity")),
				tostring(item:getAttribute("mods")),
				tostring(item:getCustomAttribute("affixes")),
				tostring(item:getCustomAttribute("ilvl"))))
			return false
		end

		if command == "clear" then
			if not RARITY.canModify(item) then
				player:sendCancelMessage("Fixed unique items and worn items cannot be modified.")
				return false
			end
			RARITY.clear(item)
			player:sendTextMessage(MESSAGE_INFO_DESCR, "Rarity cleared.")
			return false
		end

		if not RARITY.canModify(item) then
			player:sendCancelMessage("Fixed unique items and worn items cannot be modified.")
			return false
		end

		RARITY.clear(item)
		RARITY.roll(item, tonumber(args[3]) or 30, parseTier(args[2]))
		report(player, item)
		return false
	end

	local itemId = tonumber(args[1])
	if not itemId then
		player:sendCancelMessage("Usage: /rarity <itemId|roll|clear|info> [tier] [ilvl]")
		return false
	end

	local item = Game.createItem(itemId, 1)
	if not item then
		player:sendCancelMessage("No such item.")
		return false
	end

	RARITY.roll(item, tonumber(args[3]) or 30, parseTier(args[2]))

	if player:addItemEx(item) ~= RETURNVALUE_NOERROR then
		player:sendCancelMessage("No room for the item.")
		return false
	end

	report(player, item)
	return false
end

-- silnik wymaga tez konta GOD, tak jak przy /i (audyt 26.11.2026, znalezisko 05-06)
talk:access(true)
talk:accountType(ACCOUNT_TYPE_GOD)
talk:separator(" ")
talk:register()
