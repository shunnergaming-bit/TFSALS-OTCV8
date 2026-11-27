-- Herbal Draught (Pathfinder, id 1202) - 12 s: mocniejsze mikstury i dodatkowe ladunki.
-- Logika i liczby: RANGER.casts[1202], RANGER.values[1202] (lib/core/spells_ranger.lua, notes/28-czary-ranger.md).
function onCastSpell(creature, variant)
	return RANGER.castSpell(1202, creature, variant)
end
