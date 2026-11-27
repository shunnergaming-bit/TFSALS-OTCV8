-- Alchemist's Flask (Pathfinder, id 1205) - celownik 3x3: rzut kopia mikstury z pola.
-- Logika i liczby: RANGER.casts[1205], RANGER.values[1205] (lib/core/spells_ranger.lua, notes/28-czary-ranger.md).
function onCastSpell(creature, variant)
	return RANGER.castSpell(1205, creature, variant)
end
