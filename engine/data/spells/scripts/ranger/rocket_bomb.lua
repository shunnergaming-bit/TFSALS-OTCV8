-- Rocket Bomb (Deadeye, id 1009) - celownik 5x5, rakieta z nieba, wybuch ogniem (dawniej Snipe).
-- Logika i liczby: RANGER.casts[1009], RANGER.values[1009] (lib/core/spells_ranger.lua, notes/28-czary-ranger.md).
function onCastSpell(creature, variant)
	return RANGER.castSpell(1009, creature, variant)
end
