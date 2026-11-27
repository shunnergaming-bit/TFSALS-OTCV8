-- Holy Fire (Zealot, id 2704) - kula swietego ognia w cel (3x3 wokol niego): obrazenia z broni
-- i Intelligence plus procent zuzytej Retribution (zuzywa czwarta czesc licznika). 0.5 s ladowania.
local SPELL_ID = 2704

local combat = Combat()
combat:setParameter(COMBAT_PARAM_TYPE, COMBAT_HOLYDAMAGE)
combat:setParameter(COMBAT_PARAM_EFFECT, CONST_ME_HOLYAREA)
combat:setParameter(COMBAT_PARAM_DISTANCEEFFECT, CONST_ANI_SMALLHOLY)
combat:setArea(createCombatArea(AREA_SQUARE1X1))

local released = {}

function onGetFormulaValues(player)
	return PRIEST.damage(player, SPELL_ID, "damage", released[player:getId()] or 0)
end

combat:setCallback(CALLBACK_PARAM_LEVELMAGICVALUE, "onGetFormulaValues")

local CAST = {spell = "Holy Fire", time = 500}

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return CASTING.start(player, CAST, variant, function(caster, var)
		local target = Creature(var:getNumber())
		if not target then
			return false
		end
		local id = caster:getId()
		local spent = PRIEST.spendRetribution(caster, PRIEST.holyFireSpend)
		released[id] = spent * PRIEST.value(caster, SPELL_ID, "retribution") / 100
		local ok = combat:execute(caster, Variant(target:getPosition()))
		released[id] = nil
		return ok
	end)
end
