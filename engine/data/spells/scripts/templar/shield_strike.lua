-- Shield Strike (Guardian, id 2401) - cios wrecz + holy za kazda aktywna aure.
-- Logika i liczby: TEMPLAR.casts[2401] i TEMPLAR.values[2401] (lib/core/spells_templar.lua).
function onCastSpell(creature, variant)
	return TEMPLAR.cast(creature, variant, 2401)
end
