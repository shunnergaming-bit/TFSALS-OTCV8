-- Outpouring (Hierophant, id 2307) - 20% obecnej many w sigile - wszystkie pulsuja (0.4 s).
-- Logika i liczby: TEMPLAR.casts[2307] i TEMPLAR.values[2307] (lib/core/spells_templar.lua).
function onCastSpell(creature, variant)
	return TEMPLAR.cast(creature, variant, 2307)
end
