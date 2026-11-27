-- Chilling Touch (Lich, id 1803) - dotyk mrozu + 3 Frost, zamrozony wrog peka.
-- Dzialanie, koszty i sposob rzucania: WITCH.actions[1803], WITCH.casts[1803], liczby: WITCH.values[1803]
-- (lib/core/spells_witch.lua, notes/28-czary-witch.md).
local SPELL_ID = 1803

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WITCH.cast(player, SPELL_ID, variant)
end
