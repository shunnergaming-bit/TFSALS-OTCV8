-- Omen Bolt (Oracle, id 2601; w drzewku jeszcze jako "Foresight") - notes/28-czary-priest.md.
-- Pocisk losu w cel; po trafieniu szansa na ladunek Foresight (nastepne trafienie w gracza chybia).
local SPELL_ID = 2601

local combat = Combat()
combat:setParameter(COMBAT_PARAM_TYPE, COMBAT_HOLYDAMAGE)
combat:setParameter(COMBAT_PARAM_EFFECT, CONST_ME_PURPLEENERGY)
combat:setParameter(COMBAT_PARAM_DISTANCEEFFECT, CONST_ANI_ENERGYBALL)

function onGetFormulaValues(player)
	return PRIEST.damage(player, SPELL_ID, "damage")
end

combat:setCallback(CALLBACK_PARAM_LEVELMAGICVALUE, "onGetFormulaValues")

local CAST = {spell = "Omen Bolt", time = 400}

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return combat:execute(creature, variant)
	end
	return CASTING.start(player, CAST, variant, function(caster, var)
		if not combat:execute(caster, var) then
			return false
		end
		if math.random(100) <= PRIEST.value(caster, SPELL_ID, "chance") then
			PRIEST.addForesight(caster, 1)
		end
		return true
	end)
end
