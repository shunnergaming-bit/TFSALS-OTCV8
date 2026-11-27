-- Concussion Mine (Saboteur, id 1408) - mina z celownikiem: wybuch 3x3 i oszolomienie (utrata celu, zataczanie sie).
-- Logika i liczby: SHADOW.handlers[1408] / SHADOW.values[1408] (lib/core/spells_shadow.lua).
function onCastSpell(creature, variant)
	return SHADOW.cast(creature, variant, 1408)
end
