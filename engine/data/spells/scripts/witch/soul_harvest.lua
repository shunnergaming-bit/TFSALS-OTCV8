-- Soul Harvest (Lich, id 1809) - 5x5 wokol, dusze za trafionych, przez 8 s 2 dusze za zabicie.
-- Dzialanie, koszty i sposob rzucania: WITCH.actions[1809], WITCH.casts[1809], liczby: WITCH.values[1809]
-- (lib/core/spells_witch.lua, notes/28-czary-witch.md).
local SPELL_ID = 1809

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WITCH.cast(player, SPELL_ID, variant)
end
