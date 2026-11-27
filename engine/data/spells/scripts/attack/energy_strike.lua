local combat = Combat()
combat:setParameter(COMBAT_PARAM_TYPE, COMBAT_ENERGYDAMAGE)
combat:setParameter(COMBAT_PARAM_EFFECT, CONST_ME_ENERGYAREA)
combat:setParameter(COMBAT_PARAM_DISTANCEEFFECT, CONST_ANI_ENERGY)

function onGetFormulaValues(player)
	return SPELL_DAMAGE.values(player, "intelligence", "lightning")
end

combat:setCallback(CALLBACK_PARAM_LEVELMAGICVALUE, "onGetFormulaValues")

-- Pierwszy czar z czasem rzucania (data/lib/core/casting.lua): przez 2 s gracz stoi
-- z pierscieniem ladowania nad glowa, dopiero potem leci pocisk. Krok przerywa czar
-- i oddaje mane razem z cooldownem.
local CAST = {
	spell = "Energy Strike",  -- nazwa musi zgadzac sie z wpisem w spells.xml
	time = 2000
}

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return combat:execute(creature, variant)
	end

	return CASTING.start(player, CAST, variant, function(caster, var)
		return combat:execute(caster, var)
	end)
end
