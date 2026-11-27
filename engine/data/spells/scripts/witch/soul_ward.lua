-- Soul Ward (Lich, id 1802) - oslony z dusz, kazda polyka jedno trafienie.
-- Dzialanie, koszty i sposob rzucania: WITCH.actions[1802], WITCH.casts[1802], liczby: WITCH.values[1802]
-- (lib/core/spells_witch.lua, notes/28-czary-witch.md).
local SPELL_ID = 1802

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WITCH.cast(player, SPELL_ID, variant)
end
