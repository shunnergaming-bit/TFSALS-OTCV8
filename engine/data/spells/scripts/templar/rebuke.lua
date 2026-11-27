-- Rebuke (Guardian, id 2404) - fala 3x3 wokol ciebie i druzyny w 4 kratkach (0.4 s).
-- Logika i liczby: TEMPLAR.casts[2404] i TEMPLAR.values[2404] (lib/core/spells_templar.lua).
function onCastSpell(creature, variant)
	return TEMPLAR.cast(creature, variant, 2404)
end
