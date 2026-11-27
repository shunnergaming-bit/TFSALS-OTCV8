-- Perfect Aim (Deadeye, id 1012) - ostateczny buff: odbicia, Weak Point przy kazdym trafieniu.
-- Logika i liczby: RANGER.casts[1012], RANGER.values[1012] (lib/core/spells_ranger.lua, notes/28-czary-ranger.md).
function onCastSpell(creature, variant)
	return RANGER.castSpell(1012, creature, variant)
end
