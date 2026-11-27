-- Condemn (Inquisitor, id 2207) - do 3 wrogow w 4 kratkach, 6 s czesciowego zapisu do wyroku (0.5 s).
-- Logika i liczby: TEMPLAR.casts[2207] i TEMPLAR.values[2207] (lib/core/spells_templar.lua).
function onCastSpell(creature, variant)
	return TEMPLAR.cast(creature, variant, 2207)
end
