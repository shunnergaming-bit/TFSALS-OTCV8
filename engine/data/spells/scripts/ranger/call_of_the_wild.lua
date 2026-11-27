-- Call of the Wild (Warden, id 1102) - przywolanie stalego towarzysza (1 s).
-- Logika i liczby: RANGER.casts[1102], RANGER.values[1102] (lib/core/spells_ranger.lua, notes/28-czary-ranger.md).
function onCastSpell(creature, variant)
	return RANGER.castSpell(1102, creature, variant)
end
