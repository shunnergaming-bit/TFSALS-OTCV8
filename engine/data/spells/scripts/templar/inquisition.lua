-- Inquisition (Inquisitor, id 2210) - buff: wybuch wyroku przenosi czesc obrazen na nowy cel.
-- Logika i liczby: TEMPLAR.casts[2210] i TEMPLAR.values[2210] (lib/core/spells_templar.lua).
function onCastSpell(creature, variant)
	return TEMPLAR.cast(creature, variant, 2210)
end
