-- Venom Coat (Pathfinder, id 1203) - aura placona Flask Charges: dodatkowy stos i mocniejsza trucizna.
-- Logika i liczby: RANGER.casts[1203], RANGER.values[1203] (lib/core/spells_ranger.lua, notes/28-czary-ranger.md).
function onCastSpell(creature, variant)
	return RANGER.castSpell(1203, creature, variant)
end
