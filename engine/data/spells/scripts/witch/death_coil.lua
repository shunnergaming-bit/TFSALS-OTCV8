-- Death Coil (Lich, id 1807) - pocisk smierci, mocniejszy za kazdy Frost celu (zuzywa go).
-- Dzialanie, koszty i sposob rzucania: WITCH.actions[1807], WITCH.casts[1807], liczby: WITCH.values[1807]
-- (lib/core/spells_witch.lua, notes/28-czary-witch.md).
local SPELL_ID = 1807

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WITCH.cast(player, SPELL_ID, variant)
end
