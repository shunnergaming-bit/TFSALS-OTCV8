-- Judgment (Inquisitor, id 2203) - wyrok na celu: zapis obrazen i wybuch 3x3.
-- Logika i liczby: TEMPLAR.casts[2203] i TEMPLAR.values[2203] (lib/core/spells_templar.lua).
function onCastSpell(creature, variant)
	return TEMPLAR.cast(creature, variant, 2203)
end
