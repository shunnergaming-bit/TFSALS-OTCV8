local traps = {
	[1510] = { -- strange slits
		transformTo = 1511,
		damage = {-60, -60}
	},
	[1513] = { -- spikes
		damage = {-60, -60}
	},
	[2579] = { -- trap
		transformTo = 2578,
		damage = {-30, -30}
	},
	[4208] = { -- jungle maw
		transformTo = 4209,
		percent = 5, -- 5% maksymalnego hp wchodzacego
		type = COMBAT_EARTHDAMAGE
	},
	[25331] = { -- lava (walkable)
		damage = {-500, -500},
		type = COMBAT_FIREDAMAGE
	}
}

function onStepIn(creature, item, position, fromPosition)
	local trap = traps[item.itemid]
	if not trap then
		return true
	end

	-- postacie z dostepem (gamemaster/god) nie obrywaja, pulapka i tak reaguje
	local player = creature:getPlayer()
	local immune = player and player:getGroup():getAccess()

	if not immune and (creature:isMonster() or creature:isPlayer()) then
		local min, max
		if trap.percent then
			local value = -math.max(1, math.floor(creature:getMaxHealth() * trap.percent / 100))
			min, max = value, value
		else
			min, max = trap.damage[1], trap.damage[2]
		end
		doTargetCombat(0, creature, trap.type or COMBAT_PHYSICALDAMAGE, min, max, CONST_ME_NONE, true, false, false)
	end

	if trap.transformTo then
		item:transform(trap.transformTo)
	end
	return true
end

function onStepOut(creature, item, position, fromPosition)
	item:transform(item.itemid - 1)
	return true
end

function onRemoveItem(item, tile, position)
	local itemPosition = item:getPosition()
	if itemPosition:getDistance(position) > 0 then
		item:transform(item.itemid - 1)
		itemPosition:sendMagicEffect(CONST_ME_POFF)
	end
	return true
end
