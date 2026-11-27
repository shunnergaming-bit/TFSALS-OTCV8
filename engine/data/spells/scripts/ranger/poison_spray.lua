-- Poison Spray (Pathfinder, id 1207) - stozek 3 kratek, stosy wedlug liczby trafionych.
-- Logika i liczby: RANGER.casts[1207], RANGER.values[1207] (lib/core/spells_ranger.lua, notes/28-czary-ranger.md).
function onCastSpell(creature, variant)
	return RANGER.castSpell(1207, creature, variant)
end
