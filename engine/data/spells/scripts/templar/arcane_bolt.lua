-- Arcane Bolt (Hierophant, id 2301) - pocisk Intelligence + gasnacy sigil (0.6 s).
-- Logika i liczby: TEMPLAR.casts[2301] i TEMPLAR.values[2301] (lib/core/spells_templar.lua).
function onCastSpell(creature, variant)
	return TEMPLAR.cast(creature, variant, 2301)
end
