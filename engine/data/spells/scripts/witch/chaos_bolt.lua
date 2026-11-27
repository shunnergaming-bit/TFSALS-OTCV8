-- Chaos Bolt (Occultist, id 1701) - pocisk chaosu + Decay.
-- Dzialanie, koszty i sposob rzucania: WITCH.actions[1701], WITCH.casts[1701], liczby: WITCH.values[1701]
-- (lib/core/spells_witch.lua, notes/28-czary-witch.md).
local SPELL_ID = 1701

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WITCH.cast(player, SPELL_ID, variant)
end
