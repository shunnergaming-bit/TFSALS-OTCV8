-- Bone Prison (Necromancer, id 1608) - cel nie moze sie ruszyc, po czasie zostaja kupki kosci.
-- Dzialanie, koszty i sposob rzucania: WITCH.actions[1608], WITCH.casts[1608], liczby: WITCH.values[1608]
-- (lib/core/spells_witch.lua, notes/28-czary-witch.md).
local SPELL_ID = 1608

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WITCH.cast(player, SPELL_ID, variant)
end
