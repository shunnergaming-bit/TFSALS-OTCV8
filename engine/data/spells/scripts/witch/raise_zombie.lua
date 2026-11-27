-- Raise Zombie (Necromancer, id 1604) - zwloki wstaja jako gnijaca kopia potwora (wyglad i czesc jego zycia).
-- Dzialanie, koszty i sposob rzucania: WITCH.actions[1604], WITCH.casts[1604], liczby: WITCH.values[1604]
-- (lib/core/spells_witch.lua, notes/28-czary-witch.md).
local SPELL_ID = 1604

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WITCH.cast(player, SPELL_ID, variant)
end
