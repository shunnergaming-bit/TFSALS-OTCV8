-- Remote Mine (Saboteur, id 1405) - mina z celownikiem: wybuch 3x3 po 4 s albo (z Detonation) na rozkaz.
-- Logika i liczby: SHADOW.handlers[1405] / SHADOW.values[1405] (lib/core/spells_shadow.lua).
function onCastSpell(creature, variant)
	return SHADOW.cast(creature, variant, 1405)
end
