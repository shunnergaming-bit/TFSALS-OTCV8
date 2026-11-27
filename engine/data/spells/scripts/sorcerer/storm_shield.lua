-- Storm Shield (Stormweaver, id 2005) - bariera, przy peknieciu wyladowanie.
-- Logika i liczby: SORCERER.actions[2005] i SORCERER.values[2005] w lib/core/spells_sorcerer.lua.
function onCastSpell(creature, variant)
	return SORCERER.onCast(2005, creature, variant)
end
