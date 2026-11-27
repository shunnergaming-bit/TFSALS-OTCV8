-- Spark (Stormweaver, id 2001) - atak w cel, 1-2 Static.
-- Logika i liczby: SORCERER.actions[2001] i SORCERER.values[2001] w lib/core/spells_sorcerer.lua.
function onCastSpell(creature, variant)
	return SORCERER.onCast(2001, creature, variant)
end
