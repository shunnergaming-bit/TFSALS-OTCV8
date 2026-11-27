-- Wailing Soul (Lich, id 1804) - duch w cel za do 3 dusz, dusze wracaja przy zabiciu.
-- Dzialanie, koszty i sposob rzucania: WITCH.actions[1804], WITCH.casts[1804], liczby: WITCH.values[1804]
-- (lib/core/spells_witch.lua, notes/28-czary-witch.md).
local SPELL_ID = 1804

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WITCH.cast(player, SPELL_ID, variant)
end
