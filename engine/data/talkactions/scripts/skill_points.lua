-- !points               - pokazuje wolne punkty i staty
-- !points attack speed  - wrzuca 1 punkt w attack speed
-- !points as, 5         - wrzuca 5 punktow
-- !points reset         - cofa wszystkie wydane punkty (o ile SKILL_POINTS.allowSelfReset)

local function sendOverview(player)
	local lines = {string.format("Free points: %d.", player:getSkillPoints())}
	for _, stat in ipairs(SKILL_POINTS.stats) do
		local spent = player:getSpentSkillPoints(stat)
		local max = SKILL_POINTS.getMaxPoints(stat, player)
		local line = max and string.format("%s: %d/%d points", stat.name, spent, max)
			or string.format("%s: %d points", stat.name, spent)
		if stat.describe then
			line = line .. " -> " .. stat:describe(player, spent)
		end
		lines[#lines + 1] = line
	end

	lines[#lines + 1] = "Spend them with: !points <stat>, <amount>"
	player:sendTextMessage(MESSAGE_INFO_DESCR, table.concat(lines, "\n"))
end

function onSay(player, words, param)
	param = param:trim()
	if param == "" then
		sendOverview(player)
		return false
	end

	if param:lower() == "reset" then
		local allowed, reason = player:canResetSkillPoints()
		if not allowed then
			player:sendCancelMessage(reason)
			return false
		end

		local refunded = player:resetSkillPoints()
		player:sendTextMessage(MESSAGE_INFO_DESCR,
			string.format("You get back %d points. Free: %d.", refunded, player:getSkillPoints()))
		return false
	end

	local split = param:splitTrimmed(",")
	local stat = SKILL_POINTS.findStat(split[1])
	if not stat then
		player:sendCancelMessage(string.format("There is no '%s' stat. Type !points to see the list.", split[1]))
		return false
	end

	local amount = tonumber(split[2]) or 1
	local spent, reason = player:spendSkillPoints(stat, math.floor(amount))
	if spent < 1 then
		player:sendCancelMessage(reason or "Could not spend the points.")
		return false
	end

	local total = player:getSpentSkillPoints(stat)
	player:sendTextMessage(MESSAGE_INFO_DESCR, string.format("%s: +%d points (%d in total). %s Free points: %d.",
		stat.name, spent, total, stat.describe and stat:describe(player, total) or "", player:getSkillPoints()))
	return false
end
