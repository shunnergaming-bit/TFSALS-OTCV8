-- Prismatic Shield (Elementalist, id 1908) - bariera 12 s, reakcje dodaja warstwy.
-- Logika i liczby: SORCERER.actions[1908] i SORCERER.values[1908] w lib/core/spells_sorcerer.lua.
function onCastSpell(creature, variant)
	return SORCERER.onCast(1908, creature, variant)
end
