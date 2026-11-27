-- Bear Trap (Saboteur, id 1402) - pulapka pod soba: pierwszy wrog unieruchomiony (ROOT) i ranny.
-- Logika i liczby: SHADOW.handlers[1402] / SHADOW.values[1402] (lib/core/spells_shadow.lua).
function onCastSpell(creature, variant)
	return SHADOW.cast(creature, variant, 1402)
end
