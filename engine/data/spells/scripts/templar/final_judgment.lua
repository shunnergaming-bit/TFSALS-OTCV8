-- Final Judgment (Inquisitor, id 2212) - ostateczny: wszyscy wrogowie w 4 kratkach naznaczeni naraz (1 s).
-- Logika i liczby: TEMPLAR.casts[2212] i TEMPLAR.values[2212] (lib/core/spells_templar.lua).
function onCastSpell(creature, variant)
	return TEMPLAR.cast(creature, variant, 2212)
end
