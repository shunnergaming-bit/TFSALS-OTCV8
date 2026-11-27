-- Smoke Bomb (Assassin, id 1308) - chmura 3x3 pod soba: Hidden od razu i ponownie 1.5 s po walce, mniej obrazen w chmurze.
-- Logika i liczby: SHADOW.handlers[1308] / SHADOW.values[1308] (lib/core/spells_shadow.lua).
function onCastSpell(creature, variant)
	return SHADOW.cast(creature, variant, 1308)
end
