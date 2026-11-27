-- Rage Strike (Berserker, id 301) - cios wrecz: obrazenia z broni i Strength (z premia z Rage),
-- daje 2-4 Rage. Liczby: MARAUDER.values[301], Rage: MARAUDER.rage.
local SPELL_ID = 301

local combat = Combat()
combat:setParameter(COMBAT_PARAM_TYPE, COMBAT_PHYSICALDAMAGE)
combat:setParameter(COMBAT_PARAM_EFFECT, CONST_ME_DRAWBLOOD)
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
	if not combat:execute(player, variant) then
		return false
	end
	MARAUDER.addRage(player, MARAUDER.value(player, SPELL_ID, "rage"))
	return true
end
