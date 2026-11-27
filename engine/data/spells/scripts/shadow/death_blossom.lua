-- Death Blossom (Assassin, id 1310) - ciecie 3x3 wokol; krytyk w kwitnieniu = kolejne kwitnienie (1-3 razy).
-- Logika i liczby: SHADOW.handlers[1310] / SHADOW.values[1310] (lib/core/spells_shadow.lua).
function onCastSpell(creature, variant)
	return SHADOW.cast(creature, variant, 1310)
end
