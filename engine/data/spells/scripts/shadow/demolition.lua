-- Demolition (Saboteur, id 1412) - czar ostateczny: ladunek z odliczaniem 3-2-1, wybuch 7x7 i wszystkie ladunki w 8 kratkach.
-- Logika i liczby: SHADOW.handlers[1412] / SHADOW.values[1412] (lib/core/spells_shadow.lua).
function onCastSpell(creature, variant)
	return SHADOW.cast(creature, variant, 1412)
end
