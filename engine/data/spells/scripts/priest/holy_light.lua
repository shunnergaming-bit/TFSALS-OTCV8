-- Holy Light (Seraph, id 2501) - notes/28-czary-priest.md.
-- Promien swietego swiatla w cel (obrazenia z rozdzki i Intelligence), potem swiatlo leczy
-- najbardziej rannego sojusznika w 5 kratkach (albo rzucajacego). Nadmiar leczenia idzie w Halo.
local SPELL_ID = 2501

local combat = Combat()
combat:setParameter(COMBAT_PARAM_TYPE, COMBAT_HOLYDAMAGE)
combat:setParameter(COMBAT_PARAM_EFFECT, CONST_ME_HOLYDAMAGE)
combat:setParameter(COMBAT_PARAM_DISTANCEEFFECT, CONST_ANI_HOLY)

function onGetFormulaValues(player)
	return PRIEST.damage(player, SPELL_ID, "damage")
end

combat:setCallback(CALLBACK_PARAM_LEVELMAGICVALUE, "onGetFormulaValues")

local CAST = {spell = "Holy Light", time = 400}

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return combat:execute(creature, variant)
	end
	return CASTING.start(player, CAST, variant, function(caster, var)
		if not combat:execute(caster, var) then
			return false
		end
		local ally = PRIEST.mostInjured(caster, PRIEST.allyRange)
		local amount = ally:getMaxHealth() * PRIEST.value(caster, SPELL_ID, "heal") / 100
		PRIEST.heal(caster, ally, amount)
		return true
	end)
end
