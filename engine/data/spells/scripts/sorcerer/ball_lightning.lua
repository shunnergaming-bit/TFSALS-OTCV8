-- Ball Lightning (Stormweaver, id 2006) - kula 6 kratek w przod, potem chmura czasowa.
-- Logika i liczby: SORCERER.actions[2006] i SORCERER.values[2006] w lib/core/spells_sorcerer.lua.
function onCastSpell(creature, variant)
	return SORCERER.onCast(2006, creature, variant)
end
