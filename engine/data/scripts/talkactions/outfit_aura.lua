-- Aury outfitu (kosmetyczne, notes/22-aury-i-sztandary.md) - komendy GM do testow.
-- Nie mylic z AURAS z lib/core/auras.lua: tamto to czary przelaczane (np. Holy Aura).
--
--   /auras [gracz]                lista aur z auras.xml; z nazwa gracza: ktore ma dostepne
--   /addaura gracz, id|nazwa      odblokowuje aure
--   /removeaura gracz, id|nazwa   zabiera aure (i zdejmuje ja, jesli jest noszona)

local function isGod(player)
	return player:getGroup():getAccess() and player:getAccountType() >= ACCOUNT_TYPE_GOD
end

-- Silnik sprzed wdrozenia aur nie ma tych funkcji - komenda ma to powiedziec wprost,
-- zamiast sypac bledem Lua w konsoli serwera.
local function engineReady(player)
	if Game.getAuras and Player.addAura then
		return true
	end
	player:sendCancelMessage("Outfit auras are not available in this server build.")
	return false
end

local function findAura(key)
	local id = tonumber(key)
	local name = key:lower()
	for _, aura in ipairs(Game.getAuras()) do
		if (id and aura.id == id) or (not id and aura.name:lower() == name) then
			return aura
		end
	end
	return nil
end

-- Wspolna czesc /addaura i /removeaura: parametry, gracz, aura.
local function resolve(player, words, param)
	local split = param:splitTrimmed(",")
	if not split[2] then
		player:sendCancelMessage(string.format("Usage: %s <player>, <aura id or name>", words))
		return nil
	end

	local target = Player(split[1])
	if not target then
		player:sendCancelMessage("A player with that name is not online.")
		return nil
	end

	local aura = findAura(split[2])
	if not aura then
		player:sendCancelMessage("There is no such aura in auras.xml. Use /auras to list them.")
		return nil
	end

	return target, aura
end

local list = TalkAction("/auras")

function list.onSay(player, words, param)
	if not isGod(player) then
		return true
	end
	if not engineReady(player) then
		return false
	end

	local target = nil
	if param ~= "" then
		target = Player(param)
		if not target then
			player:sendCancelMessage("A player with that name is not online.")
			return false
		end
	end

	local auras = Game.getAuras()
	if #auras == 0 then
		player:sendTextMessage(MESSAGE_STATUS_CONSOLE_BLUE, "No auras are defined in auras.xml.")
		return false
	end

	for _, aura in ipairs(auras) do
		local line = string.format("%d: %s (looktype %d%s)", aura.id, aura.name, aura.clientId,
			aura.premium and ", premium" or "")
		if target then
			line = line .. (target:hasAura(aura.id) and " - available" or " - locked")
		end
		player:sendTextMessage(MESSAGE_STATUS_CONSOLE_BLUE, line)
	end
	return false
end

list:separator(" ")
list:register()

local add = TalkAction("/addaura")

function add.onSay(player, words, param)
	if not isGod(player) then
		return true
	end
	if not engineReady(player) then
		return false
	end

	local target, aura = resolve(player, words, param)
	if not target then
		return false
	end

	if target:addAura(aura.id) then
		player:sendTextMessage(MESSAGE_INFO_DESCR, string.format("%s received the aura %s.", target:getName(), aura.name))
		target:sendTextMessage(MESSAGE_INFO_DESCR, string.format("You have unlocked the aura %s.", aura.name))
	else
		player:sendCancelMessage(string.format("%s already has the aura %s.", target:getName(), aura.name))
	end
	return false
end

add:separator(" ")
add:register()

local remove = TalkAction("/removeaura")

function remove.onSay(player, words, param)
	if not isGod(player) then
		return true
	end
	if not engineReady(player) then
		return false
	end

	local target, aura = resolve(player, words, param)
	if not target then
		return false
	end

	if target:removeAura(aura.id) then
		player:sendTextMessage(MESSAGE_INFO_DESCR, string.format("%s lost the aura %s.", target:getName(), aura.name))
	else
		player:sendCancelMessage(string.format("%s does not have the aura %s unlocked.", target:getName(), aura.name))
	end
	return false
end

remove:separator(" ")
remove:register()
