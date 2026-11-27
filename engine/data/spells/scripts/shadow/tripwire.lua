-- Tripwire (Saboteur, id 1404) - linka od gracza do kratki (do 5): przeciecie rani wszystkich na linii, kotwice wybuchaja.
-- Logika i liczby: SHADOW.handlers[1404] / SHADOW.values[1404] (lib/core/spells_shadow.lua).
function onCastSpell(creature, variant)
	return SHADOW.cast(creature, variant, 1404)
end
