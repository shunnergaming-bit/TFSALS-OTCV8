-- Okno dialogu NPC (klient: modules/game_questlog, opcode 67, akcja "say"). Kazda wypowiedz NPC
-- skierowana do gracza idzie tez do okna nad czatem - dla wszystkich NPC, obecnych i przyszlych
-- (prosba usera 24.11.2026), bez zmian w ich skryptach: zaczepione sa selfSay i opoznione wypowiedzi.
-- Slowa w {klamrach} klient pokazuje jako klikalne odpowiedzi.
-- NPC z wlasnym oknem (QUEST NPC) wylacza to parametrem <parameter key="dialog_window" value="custom" />.
NPC_DIALOG = NPC_DIALOG or {}
NPC_DIALOG.opcode = 67
NPC_DIALOG.maxText = 1000      -- znaki; dluzszy tekst jest ucinany (limit pakietu to 8192 B)
NPC_DIALOG.closeDelay = 2500   -- ms: po pozegnaniu okno gasnie z opoznieniem, zeby dalo sie je przeczytac

-- Czy NPC, w ktorego kontekscie teraz dziala skrypt, ma wlasne okno. Wolac tylko w kontekscie NPC
-- (nie z addEvent) - getNpcParameter czyta parametry biezacego NPC.
function NPC_DIALOG.custom()
	local ok, value = pcall(getNpcParameter, "dialog_window")
	return ok and value == "custom"
end

function NPC_DIALOG.push(npcName, playerId, text)
	local player = playerId and Player(playerId)
	if not player or type(text) ~= "string" or text == "" then
		return
	end
	if #text > NPC_DIALOG.maxText then
		text = text:sub(1, NPC_DIALOG.maxText)
	end
	player:sendExtendedOpcode(NPC_DIALOG.opcode, json.encode({action = "say", npc = npcName, text = text}))
end

function NPC_DIALOG.close(playerId)
	local player = playerId and Player(playerId)
	if player then
		player:sendExtendedOpcode(NPC_DIALOG.opcode, json.encode({action = "close", kind = "npc", delay = NPC_DIALOG.closeDelay}))
	end
end

-- selfSay rejestruje silnik (NpcScriptInterface::luaActionSay); owijamy je raz, takze po /reload npc.
NPC_DIALOG.rawSelfSay = NPC_DIALOG.rawSelfSay or selfSay
function selfSay(message, cid, publicize)
	if cid and not NPC_DIALOG.custom() then
		local npc = Npc()
		NPC_DIALOG.push(npc and npc:getName() or "NPC", cid, message)
	end
	return NPC_DIALOG.rawSelfSay(message, cid, publicize)
end

-- Including the Advanced NPC System
dofile('data/npc/lib/npcsystem/npcsystem.lua')

function msgcontains(message, keyword)
	local message, keyword = message:lower(), keyword:lower()
	if message == keyword then
		return true
	end

	return message:find(keyword) and not message:find('(%w+)' .. keyword)
end

function doNpcSellItem(cid, itemid, amount, subType, ignoreCap, inBackpacks, backpack)
	local amount = amount or 1
	local subType = subType or 0
	if ItemType(itemid):isStackable() then
		local stuff
		if inBackpacks then
			stuff = Game.createItem(backpack, 1)
			stuff:addItem(itemid, math.min(ITEM_STACK_SIZE, amount))
		else
			stuff = Game.createItem(itemid, math.min(ITEM_STACK_SIZE, amount))
		end
		return Player(cid):addItemEx(stuff, ignoreCap) ~= RETURNVALUE_NOERROR and 0 or amount, 0
	end

	local a = 0
	if inBackpacks then
		local container, b = Game.createItem(backpack, 1), 1
		for i = 1, amount do
			local item = container:addItem(itemid, subType)
			if table.contains({(ItemType(backpack):getCapacity() * b), amount}, i) then
				if Player(cid):addItemEx(container, ignoreCap) ~= RETURNVALUE_NOERROR then
					b = b - 1
					break
				end

				a = i
				if amount > i then
					container = Game.createItem(backpack, 1)
					b = b + 1
				end
			end
		end
		return a, b
	end

	for i = 1, amount do -- normal method for non-stackable items
		local item = Game.createItem(itemid, subType)
		if Player(cid):addItemEx(item, ignoreCap) ~= RETURNVALUE_NOERROR then
			break
		end
		a = i
	end
	return a, 0
end

local func = function(cid, text, type, e, pcid)
	if Player(pcid):isPlayer() then
		local creature = Creature(cid)
		creature:say(text, type, false, pcid, creature:getPosition())
		if not e.customDialog then
			NPC_DIALOG.push(creature:getName(), pcid, text)
		end
		e.done = true
	end
end

function doCreatureSayWithDelay(cid, text, type, delay, e, pcid)
	if Player(pcid):isPlayer() then
		e.done = false
		e.customDialog = NPC_DIALOG.custom() -- kontekst NPC jest tylko tutaj, nie w addEvent
		e.event = addEvent(func, delay < 1 and 1000 or delay, cid, text, type, e, pcid)
	end
end

function doPlayerSellItem(cid, itemid, count, cost)
	local player = Player(cid)
	if player:removeItem(itemid, count) then
		if not player:addMoney(cost) then
			error('Could not add money to ' .. player:getName() .. '(' .. cost .. 'gp)')
		end
		return true
	end
	return false
end

function doPlayerBuyItemContainer(cid, containerid, itemid, count, cost, charges)
	local player = Player(cid)
	if not player:removeTotalMoney(cost) then
		return false
	end

	for i = 1, count do
		local container = Game.createItem(containerid, 1)
		for x = 1, ItemType(containerid):getCapacity() do
			container:addItem(itemid, charges)
		end

		if player:addItemEx(container, true) ~= RETURNVALUE_NOERROR then
			return false
		end
	end
	return true
end

function getCount(string)
	local b, e = string:find("%d+")
	if not b then
		return -1
	end
	local count = tonumber(string:sub(b, e))
	if count > 2 ^ 32 - 1 then
		print("Warning: Casting value to 32bit to prevent crash\n" .. debug.traceback())
	end
	return b and e and math.min(2 ^ 32 - 1, count) or -1
end

function isValidMoney(money)
	return isNumber(money) and money > 0
end

function getMoneyCount(string)
	local b, e = string:find("%d+")
	if not b then
		return -1
	end
	local count = tonumber(string:sub(b, e))
	if count > 2 ^ 32 - 1 then
		print("Warning: Casting value to 32bit to prevent crash\n" .. debug.traceback())
	end
	local money = b and e and math.min(2 ^ 32 - 1, count) or -1
	if isValidMoney(money) then
		return money
	end
	return -1
end

function getMoneyWeight(money)
	local weight, currencyItems = 0, Game.getCurrencyItems()
	for index = #currencyItems, 1, -1 do
		local currency = currencyItems[index]
		local worth = currency:getWorth()
		local currencyCoins = math.floor(money / worth)
		if currencyCoins > 0 then
			money = money - (currencyCoins * worth)
			weight = weight + currency:getWeight(currencyCoins)
		end
	end
	return weight
end
