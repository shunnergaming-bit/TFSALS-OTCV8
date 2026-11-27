-- Sigil of Power (Hierophant, id 2308) - znak pod soba 3x3 na 12 s (0.5 s).
-- Logika i liczby: TEMPLAR.casts[2308] i TEMPLAR.values[2308] (lib/core/spells_templar.lua).
function onCastSpell(creature, variant)
	return TEMPLAR.cast(creature, variant, 2308)
end
