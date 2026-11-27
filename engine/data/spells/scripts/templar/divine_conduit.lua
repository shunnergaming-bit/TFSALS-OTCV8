-- Divine Conduit (Hierophant, id 2310) - kanal 3 s, 12 many na tick co 0.5 s.
-- Logika i liczby: TEMPLAR.casts[2310] i TEMPLAR.values[2310] (lib/core/spells_templar.lua).
function onCastSpell(creature, variant)
	return TEMPLAR.cast(creature, variant, 2310)
end
