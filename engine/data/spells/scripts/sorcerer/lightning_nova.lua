-- Lightning Nova (Stormweaver, id 2007) - nova 5x5, zuzywa Static.
-- Logika i liczby: SORCERER.actions[2007] i SORCERER.values[2007] w lib/core/spells_sorcerer.lua.
function onCastSpell(creature, variant)
	return SORCERER.onCast(2007, creature, variant)
end
