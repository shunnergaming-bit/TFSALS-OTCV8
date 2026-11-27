-- Strangling Briars (Warden, id 1107) - 5x5 wokol towarzysza: oplatanie i obrazenia co sekunde.
-- Logika i liczby: RANGER.casts[1107], RANGER.values[1107] (lib/core/spells_ranger.lua, notes/28-czary-ranger.md).
function onCastSpell(creature, variant)
	return RANGER.castSpell(1107, creature, variant)
end
