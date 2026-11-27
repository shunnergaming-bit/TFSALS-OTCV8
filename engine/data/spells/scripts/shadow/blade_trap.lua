-- Blade Trap (Saboteur, id 1401) - pulapka z celownikiem (do 5 kratek): ostrza 3x3, uzbraja sie ponownie 1-2 razy.
-- Logika i liczby: SHADOW.handlers[1401] / SHADOW.values[1401] (lib/core/spells_shadow.lua).
function onCastSpell(creature, variant)
	return SHADOW.cast(creature, variant, 1401)
end
