-- Pounce (Warden, id 1104) - rozkaz: skok towarzysza i rozszarpanie celu.
-- Logika i liczby: RANGER.casts[1104], RANGER.values[1104] (lib/core/spells_ranger.lua, notes/28-czary-ranger.md).
function onCastSpell(creature, variant)
	return RANGER.castSpell(1104, creature, variant)
end
