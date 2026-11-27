-- Summon Demon (Infernalist, id 2110) - przywolanie demona na 30 s.
-- Logika i liczby: SORCERER.actions[2110] i SORCERER.values[2110] w lib/core/spells_sorcerer.lua.
function onCastSpell(creature, variant)
	return SORCERER.onCast(2110, creature, variant)
end
