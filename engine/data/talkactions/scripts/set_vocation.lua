-- /vocation <nick>, <id wokacji>
-- Potrzebne do testow drzewka Creed - bez tego nie da sie postaci nadac wokacji.
-- Lista id siedzi w data/XML/vocations.xml (1-8 to wokacje bazowe, 9-32 podklasy).

function onSay(player, words, param)
	if not player:getGroup():getAccess() then
		return true
	end

	if player:getAccountType() < ACCOUNT_TYPE_GOD then
		return false
	end

	local split = param:splitTrimmed(",")
	local target = Player(split[1] or "")
	if not target then
		player:sendCancelMessage("That player is not online.")
		return false
	end

	local vocationId = tonumber(split[2])
	if not vocationId then
		player:sendCancelMessage("Give a vocation id, e.g. /vocation " .. target:getName() .. ", 1")
		return false
	end

	local vocation = Vocation(vocationId)
	if not vocation then
		player:sendCancelMessage("There is no vocation with id " .. vocationId .. ".")
		return false
	end

	target:setVocation(vocation)
	target:applyCreed()
	target:sendCreedState()
	target:sendSkillPointsState()

	player:sendTextMessage(MESSAGE_INFO_DESCR,
		string.format("%s is now a %s (id %d).", target:getName(), vocation:getName(), vocationId))
	return false
end
