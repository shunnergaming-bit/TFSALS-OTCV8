-- Cheap Shot (Trickster, id 1504) - cios + premia za kazdy Guile; zuzywa caly Guile.
-- Logika i liczby: SHADOW.handlers[1504] / SHADOW.values[1504] (lib/core/spells_shadow.lua).
function onCastSpell(creature, variant)
	return SHADOW.cast(creature, variant, 1504)
end
