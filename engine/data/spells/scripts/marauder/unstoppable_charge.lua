-- Unstoppable Charge (Juggernaut, id 110) - szarza do celu (do 5 kratek), bez spowolnien: X% obrazen
-- broni + czesc armoru (jak Crushing Blow) i Y% wrogom wokol celu. Zuzywa wszystkie ladunki
-- Endurance (+Z% obrazen za kazdy), potem daje jeden.
local SPELL_ID = 110

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	local target = Creature(variant:getNumber())
	if not target or target:isRemoved() then
		return false
	end
	local from, to = player:getPosition(), target:getPosition()
	if from.z ~= to.z or math.max(math.abs(from.x - to.x), math.abs(from.y - to.y)) > MARAUDER.charge.range then
		player:sendCancelMessage("Your target is too far away.")
		return false
	end
	player:removeCondition(CONDITION_PARALYZE)
	if math.max(math.abs(from.x - to.x), math.abs(from.y - to.y)) > 1 then
		local landing = MARAUDER.landingNear(player, target)
		if not landing then
			player:sendCancelMessage("There is no room to charge there.")
			return false
		end
		from:sendMagicEffect(CONST_ME_POFF)
		player:teleportTo(landing, true)
	end

	local charges = MARAUDER.consumeEndurance(player)
	local bonus = 1 + charges * MARAUDER.value(player, SPELL_ID, "perCharge") / 100
	local armour = MARAUDER.armourOf(player)
	local minimum, maximum = MARAUDER.damage(player, SPELL_ID, "physical", armour * MARAUDER.value(player, 101, "armour") / 100)
	MARAUDER.hit(player, target, COMBAT_PHYSICALDAMAGE, math.floor(minimum * bonus), math.floor(maximum * bonus), CONST_ME_GROUNDSHAKER)

	local aMin, aMax = MARAUDER.damageOf(player, SPELL_ID, "around", "physical")
	for _, enemy in ipairs(PROFESSION_SPELLS.enemiesAround(player, target:getPosition(), 1, 1)) do
		if enemy:getId() ~= target:getId() then
			MARAUDER.hit(player, enemy, COMBAT_PHYSICALDAMAGE, math.floor(aMin * bonus), math.floor(aMax * bonus), CONST_ME_HITAREA)
		end
	end
	MARAUDER.addEndurance(player, 1)
	return true
end
