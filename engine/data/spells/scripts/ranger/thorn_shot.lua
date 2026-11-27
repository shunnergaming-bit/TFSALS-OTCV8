-- Thorn Shot (Warden, id 1101) - strzala z cierniem; towarzysz rusza na cel.
-- Logika i liczby: RANGER.casts[1101], RANGER.values[1101] (lib/core/spells_ranger.lua, notes/28-czary-ranger.md).
function onCastSpell(creature, variant)
	return RANGER.castSpell(1101, creature, variant)
end
