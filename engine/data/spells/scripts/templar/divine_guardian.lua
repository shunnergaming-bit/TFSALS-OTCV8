-- Divine Guardian (Guardian, id 2409) - celownik: duchowa tarcza na sojuszniku 10 s (30 many i 15 s CD po kliknieciu).
-- Logika i liczby: TEMPLAR.casts[2409] i TEMPLAR.values[2409] (lib/core/spells_templar.lua).
function onCastSpell(creature, variant)
	return TEMPLAR.cast(creature, variant, 2409)
end
