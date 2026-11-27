-- Power Shot (Deadeye, id 1001) - ciezka strzala; z Weak Pointem mocniej i zwrot many.
-- Logika i liczby: RANGER.casts[1001], RANGER.values[1001] (lib/core/spells_ranger.lua, notes/28-czary-ranger.md).
function onCastSpell(creature, variant)
	return RANGER.castSpell(1001, creature, variant)
end
