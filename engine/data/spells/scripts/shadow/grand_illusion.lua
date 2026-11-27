-- Grand Illusion (Trickster, id 1510) - kopie rzucaja sie na do N wrogow w 5 kratkach; gracz wraca w miejscu jednej z nich.
-- Logika i liczby: SHADOW.handlers[1510] / SHADOW.values[1510] (lib/core/spells_shadow.lua).
function onCastSpell(creature, variant)
	return SHADOW.cast(creature, variant, 1510)
end
