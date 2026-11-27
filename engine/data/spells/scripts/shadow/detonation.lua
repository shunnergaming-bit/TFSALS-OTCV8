-- Detonation (Saboteur, id 1406) - odpala wszystkie ladunki w 8 kratkach; kazdy silniejszy za kazdy inny.
-- Logika i liczby: SHADOW.handlers[1406] / SHADOW.values[1406] (lib/core/spells_shadow.lua).
function onCastSpell(creature, variant)
	return SHADOW.cast(creature, variant, 1406)
end
