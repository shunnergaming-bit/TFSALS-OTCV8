-- Unbreakable Faith (Guardian, id 2412) - ostateczny: nikt w zasiegu aur nie spada ponizej 1 zycia.
-- Logika i liczby: TEMPLAR.casts[2412] i TEMPLAR.values[2412] (lib/core/spells_templar.lua).
function onCastSpell(creature, variant)
	return TEMPLAR.cast(creature, variant, 2412)
end
