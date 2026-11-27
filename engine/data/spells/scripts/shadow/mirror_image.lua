-- Mirror Image (Trickster, id 1502) - 1-3 iluzje gracza; potwory losuja miedzy nim a iluzjami.
-- Logika i liczby: SHADOW.handlers[1502] / SHADOW.values[1502] (lib/core/spells_shadow.lua).
function onCastSpell(creature, variant)
	return SHADOW.cast(creature, variant, 1502)
end
