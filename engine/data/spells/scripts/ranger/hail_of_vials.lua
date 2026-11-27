-- Hail of Vials (Pathfinder, id 1210) - wszystkie Flask Charges jako fiolki w losowych wrogow.
-- Logika i liczby: RANGER.casts[1210], RANGER.values[1210] (lib/core/spells_ranger.lua, notes/28-czary-ranger.md).
function onCastSpell(creature, variant)
	return RANGER.castSpell(1210, creature, variant)
end
