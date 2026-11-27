-- Blink (Trickster, id 1503) - skok na kratke z celownikiem (3-5 kratek), powidok na starym miejscu; CD z punktow.
-- Logika i liczby: SHADOW.handlers[1503] / SHADOW.values[1503] (lib/core/spells_shadow.lua).
function onCastSpell(creature, variant)
	return SHADOW.cast(creature, variant, 1503)
end
