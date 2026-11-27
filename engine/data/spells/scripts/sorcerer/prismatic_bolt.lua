-- Prismatic Bolt (Elementalist, id 1901) - atak w cel, zywiol po kolei (ogien, blyskawica, ziemia), Rezonans/reakcja.
-- Logika i liczby: SORCERER.actions[1901] i SORCERER.values[1901] w lib/core/spells_sorcerer.lua.
function onCastSpell(creature, variant)
	return SORCERER.onCast(1901, creature, variant)
end
