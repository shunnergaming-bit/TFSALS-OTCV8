-- Zealous Strike (Zealot, id 2701) - cios wrecz swietym ogniem: obrazenia z broni i Intelligence
-- (dzis z rozdzki - magiczna bron wrecz dojdzie z przedmiotami) plus czesc zgromadzonej
-- Retribution. Licznik nie schodzi.
local SPELL_ID = 2701

local combat = Combat()
combat:setParameter(COMBAT_PARAM_TYPE, COMBAT_HOLYDAMAGE)
combat:setParameter(COMBAT_PARAM_EFFECT, CONST_ME_HOLYAREA)

function onGetFormulaValues(player)
	local flat = PRIEST.retributionOf(player) * PRIEST.value(player, SPELL_ID, "retribution") / 100
	return PRIEST.damage(player, SPELL_ID, "damage", flat)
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
	PRIEST.tellRetribution(player)
	return true
end
