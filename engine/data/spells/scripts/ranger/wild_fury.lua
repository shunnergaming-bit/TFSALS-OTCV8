-- Wild Fury (Warden, id 1110) - 8 s: trafienia z luku = skok i ugryzienie towarzysza.
-- Logika i liczby: RANGER.casts[1110], RANGER.values[1110] (lib/core/spells_ranger.lua, notes/28-czary-ranger.md).
function onCastSpell(creature, variant)
	return RANGER.castSpell(1110, creature, variant)
end
