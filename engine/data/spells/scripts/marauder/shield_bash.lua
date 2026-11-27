-- Shield Bash (Juggernaut, id 103) - cios wrecz, ktory ogluszy cel (daze: 50% wolniej, 30% mniej
-- obrazen - PROFESSION_SPELLS.weaken dziala na obrazenia od kazdego). Z tarcza: +1 s i ladunek Endurance.
local SPELL_ID = 103

local combat = Combat()
combat:setParameter(COMBAT_PARAM_TYPE, COMBAT_PHYSICALDAMAGE)
combat:setParameter(COMBAT_PARAM_EFFECT, CONST_ME_BLOCKHIT)
combat:setParameter(COMBAT_PARAM_BLOCKARMOR, true)

function onGetFormulaValues(player)
	return MARAUDER.damage(player, SPELL_ID, "physical")
end

combat:setCallback(CALLBACK_PARAM_LEVELMAGICVALUE, "onGetFormulaValues")

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return combat:execute(creature, variant)
	end
	local target = Creature(variant:getNumber())
	if not combat:execute(player, variant) then
		return false
	end
	local shield = MARAUDER.hasShield(player)
	if target and not target:isRemoved() then
		local seconds = MARAUDER.value(player, SPELL_ID, "daze") + (shield and MARAUDER.daze.shieldBonusSeconds or 0)
		local ms = math.floor(seconds * 1000)
		MARAUDER.slow(target, MARAUDER.daze.slowPercent, ms)
		PROFESSION_SPELLS.weaken(target, "daze", MARAUDER.daze.weakenPercent, ms)
		target:getPosition():sendMagicEffect(CONST_ME_STUN)
		local minimum, maximum = MARAUDER.damage(player, SPELL_ID, "physical")
		MARAUDER.colossusSplash(player, target, COMBAT_PHYSICALDAMAGE, minimum, maximum)
	end
	if shield then
		MARAUDER.addEndurance(player, 1)
	end
	return true
end
