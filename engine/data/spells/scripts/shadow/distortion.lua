-- Distortion (Trickster, id 1508) - aura (rezerwacja 20% many): unik przy iluzji w 3 kratkach, dluzsze iluzje.
-- Logika i liczby: SHADOW.handlers[1508] / SHADOW.values[1508] (lib/core/spells_shadow.lua).
function onCastSpell(creature, variant)
	return SHADOW.cast(creature, variant, 1508)
end
