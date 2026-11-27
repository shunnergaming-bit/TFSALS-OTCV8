-- Ricochet (Deadeye, id 1006) - lancuch od wroga do wroga; Weak Point dodaje odbicie.
-- Logika i liczby: RANGER.casts[1006], RANGER.values[1006] (lib/core/spells_ranger.lua, notes/28-czary-ranger.md).
function onCastSpell(creature, variant)
	return RANGER.castSpell(1006, creature, variant)
end
