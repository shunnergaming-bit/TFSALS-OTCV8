-- Army of the Dead (Necromancer, id 1609) - wszystkie zwloki i kupki kosci w 5 kratkach wstaja naraz.
-- Dzialanie, koszty i sposob rzucania: WITCH.actions[1609], WITCH.casts[1609], liczby: WITCH.values[1609]
-- (lib/core/spells_witch.lua, notes/28-czary-witch.md).
local SPELL_ID = 1609

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WITCH.cast(player, SPELL_ID, variant)
end
