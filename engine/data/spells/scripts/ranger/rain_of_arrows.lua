-- Rain of Arrows (Deadeye, id 1010) - celownik 5x5, deszcz strzal przez 3 s z rykoszetami.
-- Logika i liczby: RANGER.casts[1010], RANGER.values[1010] (lib/core/spells_ranger.lua, notes/28-czary-ranger.md).
function onCastSpell(creature, variant)
	return RANGER.castSpell(1010, creature, variant)
end
