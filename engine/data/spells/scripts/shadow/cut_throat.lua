-- Cut Throat (Assassin, id 1309) - cios z premia do krytyka; krytyk chowa gracza w Hidden na chwile.
-- Logika i liczby: SHADOW.handlers[1309] / SHADOW.values[1309] (lib/core/spells_shadow.lua).
function onCastSpell(creature, variant)
	return SHADOW.cast(creature, variant, 1309)
end
