-- Spirit Bear (Warden, id 1109) - towarzysz jako Spirit Bear.
-- Logika i liczby: RANGER.casts[1109], RANGER.values[1109] (lib/core/spells_ranger.lua, notes/28-czary-ranger.md).
function onCastSpell(creature, variant)
	return RANGER.castSpell(1109, creature, variant)
end
