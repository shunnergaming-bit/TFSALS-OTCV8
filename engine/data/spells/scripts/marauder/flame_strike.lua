-- Flame Strike (Chieftain, id 201) - cios wrecz plonaca bronia: obrazenia z broni i Strength jako
-- ogien, szansa na Ignite (podpalenie: 40% trafienia w 4 s). Liczby: MARAUDER.values[201].
local SPELL_ID = 201

local combat = Combat()
combat:setParameter(COMBAT_PARAM_TYPE, COMBAT_FIREDAMAGE)
combat:setParameter(COMBAT_PARAM_EFFECT, CONST_ME_FIREATTACK)

function onGetFormulaValues(player)
	return MARAUDER.damage(player, SPELL_ID, "fire")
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
	-- Infernal Cry: nastepny Flame Strike albo Molten Strike podpala zawsze.
	local sure = MARAUDER.state.sureIgnite[player:getId()]
	MARAUDER.state.sureIgnite[player:getId()] = nil
	if target and (sure or math.random(100) <= MARAUDER.value(player, SPELL_ID, "ignite")) then
		local minimum, maximum = MARAUDER.damage(player, SPELL_ID, "fire")
		MARAUDER.ignite(player, target, -(minimum + maximum) / 2)
	end
	return true
end
