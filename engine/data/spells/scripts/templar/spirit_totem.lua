-- Spirit Totem (Hierophant, id 2306) - celownik: totem many i krotkich pietn (35 many i 15 s CD po kliknieciu, 0.6 s).
-- Logika i liczby: TEMPLAR.casts[2306] i TEMPLAR.values[2306] (lib/core/spells_templar.lua).
function onCastSpell(creature, variant)
	return TEMPLAR.cast(creature, variant, 2306)
end
