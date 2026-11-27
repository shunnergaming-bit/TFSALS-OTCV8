-- Hex (Occultist, id 1703) - celownik 3x3: hex - wrog gnije, gdy zrani Occultista.
-- Dzialanie, koszty i sposob rzucania: WITCH.actions[1703], WITCH.casts[1703], liczby: WITCH.values[1703]
-- (lib/core/spells_witch.lua, notes/28-czary-witch.md).
local SPELL_ID = 1703

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WITCH.cast(player, SPELL_ID, variant)
end
