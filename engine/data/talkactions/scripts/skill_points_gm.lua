-- /skillpoints <nick>          - pokazuje stan punktow
-- /skillpoints <nick>, 20      - ustawia liczbe wolnych punktow
-- /skillpoints <nick>, reset   - cofa wszystkie wydane punkty do puli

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

	if split[2] then
		if split[2]:lower() == "reset" then
			local refunded = target:resetSkillPoints()
			player:sendTextMessage(MESSAGE_INFO_DESCR,
				string.format("%s: %d points refunded.", target:getName(), refunded))
		else
			local amount = tonumber(split[2])
			if not amount then
				player:sendCancelMessage("Give a number of points or 'reset'.")
				return false
			end
			target:setSkillPoints(math.floor(amount))
		end
	end

	local lines = {string.format("%s - free points: %d", target:getName(), target:getSkillPoints())}
	for _, stat in ipairs(SKILL_POINTS.stats) do
		lines[#lines + 1] = string.format("  %s: %d points", stat.name, target:getSpentSkillPoints(stat))
	end
	player:sendTextMessage(MESSAGE_INFO_DESCR, table.concat(lines, "\n"))
	return false
end
