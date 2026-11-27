-- Aura of Resolve (Guardian, id 2408) - aura druzyny: mniej obrazen ponizej 50%, link ponizej 35% (rezerwacja 20%).
-- Logika i liczby: TEMPLAR.casts[2408] i TEMPLAR.values[2408] (lib/core/spells_templar.lua).
function onCastSpell(creature, variant)
	return TEMPLAR.cast(creature, variant, 2408)
end
