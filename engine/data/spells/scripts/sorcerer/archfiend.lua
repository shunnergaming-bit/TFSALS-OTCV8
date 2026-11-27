-- Archfiend (Infernalist, id 2112) - czar ostateczny: czary lecza, impy co 3 s.
-- Logika i liczby: SORCERER.actions[2112] i SORCERER.values[2112] w lib/core/spells_sorcerer.lua.
function onCastSpell(creature, variant)
	return SORCERER.onCast(2112, creature, variant)
end
