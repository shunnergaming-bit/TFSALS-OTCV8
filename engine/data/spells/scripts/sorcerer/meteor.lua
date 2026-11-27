-- Meteor (Infernalist, id 2106) - celownik 3x3, uderzenie po 1.2 s, imp z krateru.
-- Logika i liczby: SORCERER.actions[2106] i SORCERER.values[2106] w lib/core/spells_sorcerer.lua.
function onCastSpell(creature, variant)
	return SORCERER.onCast(2106, creature, variant)
end
