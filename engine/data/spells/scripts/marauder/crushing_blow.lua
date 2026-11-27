-- Crushing Blow (Juggernaut, id 101) - cios wrecz: obrazenia z broni i Strength plus czesc armoru
-- postaci, szansa na ladunek Endurance. Liczby: MARAUDER.values[101] (lib/core/spells_marauder.lua).
local SPELL_ID = 101

local combat = Combat()
combat:setParameter(COMBAT_PARAM_TYPE, COMBAT_PHYSICALDAMAGE)
combat:setParameter(COMBAT_PARAM_EFFECT, CONST_ME_GROUNDSHAKER)
combat:setParameter(COMBAT_PARAM_BLOCKARMOR, true)

function onGetFormulaValues(player)
	local armour = MARAUDER.armourOf(player)
	return MARAUDER.damage(player, SPELL_ID, "physical", armour * MARAUDER.value(player, SPELL_ID, "armour") / 100)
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
	local target = Creature(variant:getNumber())
	if target then
		local armour = MARAUDER.armourOf(player)
		local minimum, maximum = MARAUDER.damage(player, SPELL_ID, "physical", armour * MARAUDER.value(player, SPELL_ID, "armour") / 100)
		MARAUDER.colossusSplash(player, target, COMBAT_PHYSICALDAMAGE, minimum, maximum)
	end
	if math.random(100) <= MARAUDER.value(player, SPELL_ID, "charge") then
		MARAUDER.addEndurance(player, 1)
	end
	return true
end
