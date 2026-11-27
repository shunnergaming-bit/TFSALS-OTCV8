-- Zdarzenia towarzysza Wardena (lib/core/spells_ranger.lua): rejestruje je RANGER.summonCompanion tylko
-- na tym jednym potworze. Nature's Ward zmniejsza otrzymane obrazenia, Heart of the Forest nie pozwala
-- mu zginac, a smierc zabiera 10% Growth i blokuje przywolanie na 30 s.

local health = CreatureEvent("RangerCompanionHealth")

function health.onHealthChange(creature, attacker, primaryDamage, primaryType, secondaryDamage, secondaryType, origin)
	if not RANGER then
		return primaryDamage, primaryType, secondaryDamage, secondaryType
	end
	return RANGER.companionHealthChange(creature, attacker, primaryDamage, primaryType, secondaryDamage, secondaryType, origin)
end

health:register()

local death = CreatureEvent("RangerCompanionDeath")

function death.onDeath(creature)
	if RANGER then
		RANGER.companionDeath(creature)
	end
	return true
end

death:register()
