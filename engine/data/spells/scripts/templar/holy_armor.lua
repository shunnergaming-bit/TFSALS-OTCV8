-- Holy Armor (Inquisitor, id 2202) - buff 12 s: slad poswieconej ziemi, mniej obrazen od wrogow na niej.
-- Logika i liczby: TEMPLAR.casts[2202] i TEMPLAR.values[2202] (lib/core/spells_templar.lua).
function onCastSpell(creature, variant)
	return TEMPLAR.cast(creature, variant, 2202)
end
