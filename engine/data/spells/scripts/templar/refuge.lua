-- Refuge (Guardian, id 2406) - kopula 6 s: obrazenia sojusznikow w srodku na Guardiana (0.5 s).
-- Logika i liczby: TEMPLAR.casts[2406] i TEMPLAR.values[2406] (lib/core/spells_templar.lua).
function onCastSpell(creature, variant)
	return TEMPLAR.cast(creature, variant, 2406)
end
