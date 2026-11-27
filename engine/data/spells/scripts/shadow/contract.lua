-- Contract (Assassin, id 1306) - znacznik na potworze na 20 s; jego smierc (od kogokolwiek) daje Hidden, zycie, mane i krotszy CD Vanish.
-- Logika i liczby: SHADOW.handlers[1306] / SHADOW.values[1306] (lib/core/spells_shadow.lua).
function onCastSpell(creature, variant)
	return SHADOW.cast(creature, variant, 1306)
end
