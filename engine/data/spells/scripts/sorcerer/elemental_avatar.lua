-- Elemental Avatar (Elementalist, id 1912) - czar ostateczny: kazde trafienie to reakcja.
-- Logika i liczby: SORCERER.actions[1912] i SORCERER.values[1912] w lib/core/spells_sorcerer.lua.
function onCastSpell(creature, variant)
	return SORCERER.onCast(1912, creature, variant)
end
