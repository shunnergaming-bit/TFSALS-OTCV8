-- Twin Fangs (Assassin, id 1303) - dwa ciosy z osobnym krytykiem; dwa krytyki = nastepny atak w 4 s to Sneak Attack.
-- Logika i liczby: SHADOW.handlers[1303] / SHADOW.values[1303] (lib/core/spells_shadow.lua).
function onCastSpell(creature, variant)
	return SHADOW.cast(creature, variant, 1303)
end
