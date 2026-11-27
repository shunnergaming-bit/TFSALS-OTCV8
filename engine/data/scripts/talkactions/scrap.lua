-- Zlom: !scrap pokazuje saldo. Dla GM: /scrap <ilosc> dodaje zlom sobie,
-- /loot [ilosc] sypie testowy loot wokol gracza (etykiety + wygasanie).

local balance = TalkAction("!scrap")

function balance.onSay(player, words, param)
	player:sendTextMessage(MESSAGE_INFO_DESCR, string.format("You have %d scrap.", player:getScrap()))
	return false
end

balance:register()

local give = TalkAction("/scrap")

function give.onSay(player, words, param)
	if not player:getGroup():getAccess() then
		return true
	end
	local amount = tonumber(param)
	if not amount then
		player:sendCancelMessage("Usage: /scrap <amount>")
		return false
	end
	player:addScrap(amount)
	player:sendTextMessage(MESSAGE_INFO_DESCR, string.format("Scrap: %+d (you have %d).", amount, player:getScrap()))
	return false
end

-- silnik wymaga tez konta GOD, tak jak przy /i (audyt 26.11.2026, znalezisko 05-06)
give:access(true)
give:accountType(ACCOUNT_TYPE_GOD)
give:separator(" ")
give:register()

local loot = TalkAction("/loot")

function loot.onSay(player, words, param)
	if not player:getGroup():getAccess() then
		return true
	end
	local amount = math.min(50, math.max(1, tonumber(param) or 8))
	local dropped = SCRAP.dropTestLoot(player, amount)
	player:sendTextMessage(MESSAGE_INFO_DESCR,
		string.format("Test loot (%d): %s. Scrapped in %d s.", #dropped,
			#dropped > 0 and table.concat(dropped, ", ") or "nothing", SCRAP.pickupTime))
	return false
end

-- silnik wymaga tez konta GOD, tak jak przy /i (audyt 26.11.2026, znalezisko 05-06)
loot:access(true)
loot:accountType(ACCOUNT_TYPE_GOD)
loot:separator(" ")
loot:register()
