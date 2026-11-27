-- Smite (Inquisitor, id 2201) - cios wrecz holy, kratka celu poswiecona.
-- Logika i liczby: TEMPLAR.casts[2201] i TEMPLAR.values[2201] (lib/core/spells_templar.lua).
function onCastSpell(creature, variant)
	return TEMPLAR.cast(creature, variant, 2201)
end
