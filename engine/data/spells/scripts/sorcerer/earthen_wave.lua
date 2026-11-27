-- Earthen Wave (Elementalist, id 1904) - fala ziemi 4x3 przed postacia.
-- Logika i liczby: SORCERER.actions[1904] i SORCERER.values[1904] w lib/core/spells_sorcerer.lua.
function onCastSpell(creature, variant)
	return SORCERER.onCast(1904, creature, variant)
end
