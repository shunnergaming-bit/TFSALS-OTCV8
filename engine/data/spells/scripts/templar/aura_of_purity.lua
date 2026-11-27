-- Aura of Purity (Guardian, id 2405) - aura druzyny: odpornosci na zywioly (rezerwacja 25%).
-- Logika i liczby: TEMPLAR.casts[2405] i TEMPLAR.values[2405] (lib/core/spells_templar.lua).
function onCastSpell(creature, variant)
	return TEMPLAR.cast(creature, variant, 2405)
end
