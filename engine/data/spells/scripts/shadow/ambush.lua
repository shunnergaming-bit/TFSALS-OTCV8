-- Ambush (Assassin, id 1304) - tylko z Hidden: Sneak Attack z premia do obrazen krytycznych; zabicie celu zostawia w Hidden.
-- Logika i liczby: SHADOW.handlers[1304] / SHADOW.values[1304] (lib/core/spells_shadow.lua).
function onCastSpell(creature, variant)
	return SHADOW.cast(creature, variant, 1304)
end
