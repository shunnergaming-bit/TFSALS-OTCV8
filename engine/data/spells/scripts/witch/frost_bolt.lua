-- Frost Bolt (Lich, id 1801) - pocisk zimna + Frost.
-- Dzialanie, koszty i sposob rzucania: WITCH.actions[1801], WITCH.casts[1801], liczby: WITCH.values[1801]
-- (lib/core/spells_witch.lua, notes/28-czary-witch.md).
local SPELL_ID = 1801

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WITCH.cast(player, SPELL_ID, variant)
end
