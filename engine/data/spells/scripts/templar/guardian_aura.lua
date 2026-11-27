-- Guardian Aura (Guardian, id 2402) - aura druzyny: +zycie, przejecie czesci obrazen (rezerwacja 25%).
-- Logika i liczby: TEMPLAR.casts[2402] i TEMPLAR.values[2402] (lib/core/spells_templar.lua).
function onCastSpell(creature, variant)
	return TEMPLAR.cast(creature, variant, 2402)
end
