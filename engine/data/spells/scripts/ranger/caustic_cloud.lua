-- Caustic Cloud (Pathfinder, id 1206) - celownik: chmura trucizny na 6 s.
-- Logika i liczby: RANGER.casts[1206], RANGER.values[1206] (lib/core/spells_ranger.lua, notes/28-czary-ranger.md).
function onCastSpell(creature, variant)
	return RANGER.castSpell(1206, creature, variant)
end
