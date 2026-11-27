-- Toxic Arrow (Pathfinder, id 1201) - strzala ze stosami trucizny.
-- Logika i liczby: RANGER.casts[1201], RANGER.values[1201] (lib/core/spells_ranger.lua, notes/28-czary-ranger.md).
function onCastSpell(creature, variant)
	return RANGER.castSpell(1201, creature, variant)
end
