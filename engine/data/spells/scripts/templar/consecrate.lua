-- Consecrate (Inquisitor, id 2206) - celownik 5x5, 8 s mocnej poswieconej ziemi (35 many i 12 s CD po kliknieciu, 0.6 s).
-- Logika i liczby: TEMPLAR.casts[2206] i TEMPLAR.values[2206] (lib/core/spells_templar.lua).
function onCastSpell(creature, variant)
	return TEMPLAR.cast(creature, variant, 2206)
end
