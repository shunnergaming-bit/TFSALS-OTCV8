-- Swift Stride (Pathfinder, id 1204) - odskok od celu i strzala ze stosem trucizny.
-- Logika i liczby: RANGER.casts[1204], RANGER.values[1204] (lib/core/spells_ranger.lua, notes/28-czary-ranger.md).
function onCastSpell(creature, variant)
	return RANGER.castSpell(1204, creature, variant)
end
