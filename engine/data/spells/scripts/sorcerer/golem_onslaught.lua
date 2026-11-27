-- Golem Onslaught (Elementalist, id 1910) - golemy doskakuja do celu i bija po kolei, buffy x2.
-- Logika i liczby: SORCERER.actions[1910] i SORCERER.values[1910] w lib/core/spells_sorcerer.lua.
function onCastSpell(creature, variant)
	return SORCERER.onCast(1910, creature, variant)
end
