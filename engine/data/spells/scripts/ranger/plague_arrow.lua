-- Plague Arrow (Pathfinder, id 1209) - strzala z zaraza, ktora rozsiewa stosy.
-- Logika i liczby: RANGER.casts[1209], RANGER.values[1209] (lib/core/spells_ranger.lua, notes/28-czary-ranger.md).
function onCastSpell(creature, variant)
	return RANGER.castSpell(1209, creature, variant)
end
