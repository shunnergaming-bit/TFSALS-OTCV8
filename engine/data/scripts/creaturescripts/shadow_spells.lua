-- Haki smierci dla czarow Shadowa (lib/core/spells_shadow.lua). Rejestrowane na konkretnych
-- stworach przez SHADOW: cel Contract, iluzje Trickstera, Field Workshop. Haki obrazen, zabic
-- i logowania sa wspolne (creaturescripts/profession_spells.lua).

local contract = CreatureEvent("ShadowContractDeath")

function contract.onDeath(creature)
	if SHADOW then
		SHADOW.onMarkedDeath(creature)
	end
	return true
end

contract:register()

local illusion = CreatureEvent("ShadowIllusionDeath")

function illusion.onDeath(creature)
	if SHADOW then
		SHADOW.onIllusionDeath(creature)
	end
	return true
end

illusion:register()

local workshop = CreatureEvent("ShadowWorkshopDeath")

function workshop.onDeath(creature)
	if SHADOW then
		SHADOW.onWorkshopDeath(creature)
	end
	return true
end

workshop:register()
