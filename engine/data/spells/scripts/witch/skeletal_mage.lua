-- Skeletal Mage (Necromancer, id 1607) - mag ze zwlok w 4 kratkach, pocisk smierci co 1.5 s.
-- Dzialanie, koszty i sposob rzucania: WITCH.actions[1607], WITCH.casts[1607], liczby: WITCH.values[1607]
-- (lib/core/spells_witch.lua, notes/28-czary-witch.md).
local SPELL_ID = 1607

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WITCH.cast(player, SPELL_ID, variant)
end
