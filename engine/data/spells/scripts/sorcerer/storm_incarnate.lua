-- Storm Incarnate (Stormweaver, id 2012) - czar ostateczny: burza wokol gracza.
-- Logika i liczby: SORCERER.actions[2012] i SORCERER.values[2012] w lib/core/spells_sorcerer.lua.
function onCastSpell(creature, variant)
	return SORCERER.onCast(2012, creature, variant)
end
