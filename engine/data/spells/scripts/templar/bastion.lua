-- Bastion (Guardian, id 2410) - 8 s: aury bija wrogow, mniej obrazen spoza aury (0.5 s).
-- Logika i liczby: TEMPLAR.casts[2410] i TEMPLAR.values[2410] (lib/core/spells_templar.lua).
function onCastSpell(creature, variant)
	return TEMPLAR.cast(creature, variant, 2410)
end
