-- Explosive Arsenal (Saboteur, id 1410) - celownik do 6 kratek: rozrzuca 3-6 min wokol punktu (poza limitem, 15 s).
-- Logika i liczby: SHADOW.handlers[1410] / SHADOW.values[1410] (lib/core/spells_shadow.lua).
function onCastSpell(creature, variant)
	return SHADOW.cast(creature, variant, 1410)
end
