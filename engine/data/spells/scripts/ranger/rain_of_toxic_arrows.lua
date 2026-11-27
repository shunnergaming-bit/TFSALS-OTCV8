-- Rain of Toxic Arrows (Pathfinder, id 1212) - ostateczny: celownik 8x8, deszcz zatrutych strzal.
-- Logika i liczby: RANGER.casts[1212], RANGER.values[1212] (lib/core/spells_ranger.lua), salwa:
-- lib/core/toxic_arrows.lua, opis: notes/28-czary-ranger.md.
function onCastSpell(creature, variant)
	return RANGER.castSpell(1212, creature, variant)
end
