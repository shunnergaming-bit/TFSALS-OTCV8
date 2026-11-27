-- Split Arrow (Deadeye, id 1003) - strzala rozszczepia sie na odlamki do innych wrogow.
-- Logika i liczby: RANGER.casts[1003], RANGER.values[1003] (lib/core/spells_ranger.lua, notes/28-czary-ranger.md).
function onCastSpell(creature, variant)
	return RANGER.castSpell(1003, creature, variant)
end
