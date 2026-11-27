-- Bond of Agony (Occultist, id 1709) - wiaze hexowanych wrogow - czesc obrazen idzie na pozostalych.
-- Dzialanie, koszty i sposob rzucania: WITCH.actions[1709], WITCH.casts[1709], liczby: WITCH.values[1709]
-- (lib/core/spells_witch.lua, notes/28-czary-witch.md).
local SPELL_ID = 1709

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WITCH.cast(player, SPELL_ID, variant)
end
