-- Holy Totem (Hierophant, id 2303) - celownik: totem-wieza sigili (30 many i 10 s CD po kliknieciu, 0.6 s).
-- Logika i liczby: TEMPLAR.casts[2303] i TEMPLAR.values[2303] (lib/core/spells_templar.lua).
function onCastSpell(creature, variant)
	return TEMPLAR.cast(creature, variant, 2303)
end
