-- Piercing Shot (Deadeye, id 1004) - linia 7 kratek przez wszystkich wrogow (0.4 s).
-- Logika i liczby: RANGER.casts[1004], RANGER.values[1004] (lib/core/spells_ranger.lua, notes/28-czary-ranger.md).
function onCastSpell(creature, variant)
	return RANGER.castSpell(1004, creature, variant)
end
