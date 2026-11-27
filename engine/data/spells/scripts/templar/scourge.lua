-- Scourge (Inquisitor, id 2209) - linia 4 kratek, poswieca je; wrogowie na poswieconej ziemi dwa razy.
-- Logika i liczby: TEMPLAR.casts[2209] i TEMPLAR.values[2209] (lib/core/spells_templar.lua).
function onCastSpell(creature, variant)
	return TEMPLAR.cast(creature, variant, 2209)
end
