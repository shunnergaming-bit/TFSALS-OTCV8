-- Barrage (Deadeye, id 1007) - salwa w 1 s, kopiuje ostatnia sztuczke.
-- Logika i liczby: RANGER.casts[1007], RANGER.values[1007] (lib/core/spells_ranger.lua, notes/28-czary-ranger.md).
function onCastSpell(creature, variant)
	return RANGER.castSpell(1007, creature, variant)
end
