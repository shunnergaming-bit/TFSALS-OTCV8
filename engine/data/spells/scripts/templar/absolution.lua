-- Absolution (Inquisitor, id 2208) - konczy wyrok bez wybuchu, leczy czesc zapisu.
-- Logika i liczby: TEMPLAR.casts[2208] i TEMPLAR.values[2208] (lib/core/spells_templar.lua).
function onCastSpell(creature, variant)
	return TEMPLAR.cast(creature, variant, 2208)
end
