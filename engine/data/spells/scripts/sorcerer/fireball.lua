-- Fireball (Infernalist, id 2101) - atak w cel z odpryskiem 3x3, koszt w zyciu.
-- Logika i liczby: SORCERER.actions[2101] i SORCERER.values[2101] w lib/core/spells_sorcerer.lua.
function onCastSpell(creature, variant)
	return SORCERER.onCast(2101, creature, variant)
end
