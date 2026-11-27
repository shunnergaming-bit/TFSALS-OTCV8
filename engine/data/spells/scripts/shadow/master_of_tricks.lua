-- Master of Tricks (Trickster, id 1512) - czar ostateczny: Guile sie nie zuzywa, kazdy czar zostawia iluzje, unik.
-- Logika i liczby: SHADOW.handlers[1512] / SHADOW.values[1512] (lib/core/spells_shadow.lua).
function onCastSpell(creature, variant)
	return SHADOW.cast(creature, variant, 1512)
end
