function onSay(player, words, param)
	if not player:getGroup():getAccess() or player:getAccountType() < ACCOUNT_TYPE_GOD then
		player:sendCancelMessage("The /m command requires a staff character and a GOD account.")
		return false
	end

	local name = (param or ""):match("^%s*(.-)%s*$")
	-- Accept both /m Dragon Lord and /m "Dragon Lord".
	if name:sub(1, 1) == '"' and name:sub(-1) == '"' then
		name = name:sub(2, -2):match("^%s*(.-)%s*$")
	end
	if name == "" then
		player:sendCancelMessage("Usage: /m <monster name>. Example: /m Orshabaal")
		return false
	end
	if not MonsterType(name) then
		player:sendCancelMessage("Unknown monster: " .. name .. ". Example: /m Orshabaal")
		return false
	end

	local position = player:getPosition()
	local tile = Tile(position)
	if tile and tile:hasFlag(TILESTATE_PROTECTIONZONE) then
		player:sendCancelMessage("You are in a protection zone. Leave the protection zone, then use /m " .. name .. ".")
		return false
	end
	local monster = Game.createMonster(name, position, true, false)
	if monster then
		position:sendMagicEffect(CONST_ME_MAGIC_RED)
	else
		player:sendCancelMessage("Could not summon " .. name .. ". Try an open area with free tiles nearby.")
		position:sendMagicEffect(CONST_ME_POFF)
	end
	return false
end
