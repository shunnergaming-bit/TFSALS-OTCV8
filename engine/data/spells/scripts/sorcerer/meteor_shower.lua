-- Meteor Shower (Infernalist, id 2109) - celownik 10x10, deszcz 8 meteorow (dawniej Firestorm).
-- Logika i liczby: SORCERER.actions[2109] i SORCERER.values[2109] w lib/core/spells_sorcerer.lua.
function onCastSpell(creature, variant)
	return SORCERER.onCast(2109, creature, variant)
end
