-- Infernal Shield (Infernalist, id 2105) - tarcza z krwi.
-- Logika i liczby: SORCERER.actions[2105] i SORCERER.values[2105] w lib/core/spells_sorcerer.lua.
function onCastSpell(creature, variant)
	return SORCERER.onCast(2105, creature, variant)
end
