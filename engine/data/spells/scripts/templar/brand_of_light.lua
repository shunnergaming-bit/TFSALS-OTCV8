-- Brand of Light (Hierophant, id 2304) - pietno 10 s, pulsuje 3x3, przeskakuje (0.5 s).
-- Logika i liczby: TEMPLAR.casts[2304] i TEMPLAR.values[2304] (lib/core/spells_templar.lua).
function onCastSpell(creature, variant)
	return TEMPLAR.cast(creature, variant, 2304)
end
