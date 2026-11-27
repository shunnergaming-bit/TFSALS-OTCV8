-- Fire Trap (Saboteur, id 1403) - pulapka-ladunek z celownikiem: wybuch ognia 3x3, odpala lancuch.
-- Logika i liczby: SHADOW.handlers[1403] / SHADOW.values[1403] (lib/core/spells_shadow.lua).
function onCastSpell(creature, variant)
	return SHADOW.cast(creature, variant, 1403)
end
