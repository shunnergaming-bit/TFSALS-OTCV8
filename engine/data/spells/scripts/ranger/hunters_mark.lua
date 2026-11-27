-- Hunter's Mark (Deadeye, id 1002) - znak lowcy: Weak Point teraz i co 4 s, leczenie za zjedzone.
-- Logika i liczby: RANGER.casts[1002], RANGER.values[1002] (lib/core/spells_ranger.lua, notes/28-czary-ranger.md).
function onCastSpell(creature, variant)
	return RANGER.castSpell(1002, creature, variant)
end
