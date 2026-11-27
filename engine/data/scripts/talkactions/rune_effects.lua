-- Efekty runiczne (notes/24-efekty-runiczne.md) - komendy GM (konto GOD).
--
--   /runes [gracz]                 lista efektow; z nazwa gracza: ktore ma odblokowane
--   /addrune gracz, id|nazwa|all   odblokowuje efekt (all = wszystkie)
--   /removerune gracz, id|nazwa|all
--   /rune id|nazwa|0               zaklada efekt sobie (0 = zdejmuje)

local function isGod(player)
	return player:getGroup():getAccess() and player:getAccountType() >= ACCOUNT_TYPE_GOD
end

-- Silnik sprzed efektow runicznych nie zna pola lookRuneEffect - komenda ma to powiedziec wprost.
local function engineReady(player)
	if RUNE_EFFECTS and player:getOutfit().lookRuneEffect ~= nil then
		return true
	end
	player:sendCancelMessage("Rune effects are not available in this server build.")
	return false
end

local function allIds()
	local ids = {}
	for id in pairs(RUNE_EFFECTS.definitions) do
		ids[#ids + 1] = id
	end
	table.sort(ids)
	return ids
end

local list = TalkAction("/runes")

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

	local lines = {}
	for _, id in ipairs(allIds()) do
		local line = string.format("%d: %s", id, RUNE_EFFECTS.definitions[id].name)
		if target then
			line = line .. (RUNE_EFFECTS.has(target, id) and " [unlocked]" or "")
		end
		lines[#lines + 1] = line
	end
	player:sendTextMessage(MESSAGE_STATUS_CONSOLE_BLUE, (target and (target:getName() .. " - rune effects:\n") or "Rune effects:\n") .. table.concat(lines, "\n"))
	return false
end

list:separator(" ")
list:register()

-- Wspolna czesc /addrune i /removerune: gracz + lista id.
local function resolve(player, words, param)
	local split = param:splitTrimmed(",")
	if not split[2] then
		player:sendCancelMessage(string.format("Usage: %s <player>, <id, name or all>", words))
		return nil
	end
	local target = Player(split[1])
	if not target then
		player:sendCancelMessage("A player with that name is not online.")
		return nil
	end
	if split[2]:lower() == "all" then
		return target, allIds()
	end
	local id = RUNE_EFFECTS.find(split[2])
	if not id then
		player:sendCancelMessage("There is no rune effect with that id or name. See /runes.")
		return nil
	end
	return target, {id}
end

local add = TalkAction("/addrune")

function add.onSay(player, words, param)
	if not isGod(player) then
		return true
	end
	if not engineReady(player) then
		return false
	end
	local target, ids = resolve(player, words, param)
	if not target then
		return false
	end
	for _, id in ipairs(ids) do
		RUNE_EFFECTS.grant(target, id)
	end
	player:sendTextMessage(MESSAGE_STATUS_CONSOLE_BLUE, string.format("%s: unlocked %d rune effect(s).", target:getName(), #ids))
	return false
end

add:separator(" ")
add:register()

local remove = TalkAction("/removerune")

function remove.onSay(player, words, param)
	if not isGod(player) then
		return true
	end
	if not engineReady(player) then
		return false
	end
	local target, ids = resolve(player, words, param)
	if not target then
		return false
	end
	for _, id in ipairs(ids) do
		RUNE_EFFECTS.revoke(target, id)
	end
	player:sendTextMessage(MESSAGE_STATUS_CONSOLE_BLUE, string.format("%s: removed %d rune effect(s).", target:getName(), #ids))
	return false
end

remove:separator(" ")
remove:register()

local wear = TalkAction("/rune")

function wear.onSay(player, words, param)
	if not isGod(player) then
		return true
	end
	if not engineReady(player) then
		return false
	end
	local id = param == "0" and 0 or RUNE_EFFECTS.find(param)
	if not id then
		player:sendCancelMessage("Usage: /rune <id or name>, /rune 0 to take it off. See /runes.")
		return false
	end
	RUNE_EFFECTS.wear(player, id)
	player:sendTextMessage(MESSAGE_STATUS_CONSOLE_BLUE, id == 0 and "Rune effect removed." or ("Rune effect: " .. RUNE_EFFECTS.definitions[id].name))
	return false
end

wear:separator(" ")
wear:register()
