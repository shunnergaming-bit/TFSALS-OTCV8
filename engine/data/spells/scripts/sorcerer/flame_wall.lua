-- Flame Wall (Infernalist, id 2103) - celownik: sciana ognia 5 kratek, 6 s.
-- Logika i liczby: SORCERER.actions[2103] i SORCERER.values[2103] w lib/core/spells_sorcerer.lua.
function onCastSpell(creature, variant)
	return SORCERER.onCast(2103, creature, variant)
end
