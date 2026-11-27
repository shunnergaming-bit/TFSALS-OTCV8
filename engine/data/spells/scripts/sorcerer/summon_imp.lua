-- Summon Imp (Infernalist, id 2104) - przywolanie impa (do 2).
-- Logika i liczby: SORCERER.actions[2104] i SORCERER.values[2104] w lib/core/spells_sorcerer.lua.
function onCastSpell(creature, variant)
	return SORCERER.onCast(2104, creature, variant)
end
