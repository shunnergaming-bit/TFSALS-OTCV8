-- Frozen Soul (Lich, id 1806) - rozbija dusze: leczenie i Frost wokol.
-- Dzialanie, koszty i sposob rzucania: WITCH.actions[1806], WITCH.casts[1806], liczby: WITCH.values[1806]
-- (lib/core/spells_witch.lua, notes/28-czary-witch.md).
local SPELL_ID = 1806

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WITCH.cast(player, SPELL_ID, variant)
end
