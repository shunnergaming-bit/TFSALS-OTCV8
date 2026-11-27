-- Aura of Vigilance (Guardian, id 2407) - aura druzyny: promienie w atakujacych (rezerwacja 30%).
-- Logika i liczby: TEMPLAR.casts[2407] i TEMPLAR.values[2407] (lib/core/spells_templar.lua).
function onCastSpell(creature, variant)
	return TEMPLAR.cast(creature, variant, 2407)
end
