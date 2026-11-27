-- Shrapnel Charge (Saboteur, id 1407) - ladunek kierunkowy pod soba: wrog w stozku (5 kratek) odpala odlamki w calym stozku.
-- Logika i liczby: SHADOW.handlers[1407] / SHADOW.values[1407] (lib/core/spells_shadow.lua).
function onCastSpell(creature, variant)
	return SHADOW.cast(creature, variant, 1407)
end
