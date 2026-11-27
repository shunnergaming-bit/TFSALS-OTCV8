-- Heart of the Forest (Warden, id 1112) - ostateczny buff towarzysza: pnacza wokol, nie ginie.
-- Logika i liczby: RANGER.casts[1112], RANGER.values[1112] (lib/core/spells_ranger.lua, notes/28-czary-ranger.md).
function onCastSpell(creature, variant)
	return RANGER.castSpell(1112, creature, variant)
end
