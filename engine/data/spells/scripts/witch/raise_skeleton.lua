-- Raise Skeleton (Necromancer, id 1601) - szkielety ze zwlok w 4 kratkach (2, +1 przy 5 i 10 pkt), bez zwlok jeden z ziemi.
-- Dzialanie, koszty i sposob rzucania: WITCH.actions[1601], WITCH.casts[1601], liczby: WITCH.values[1601]
-- (lib/core/spells_witch.lua, notes/28-czary-witch.md).
local SPELL_ID = 1601

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WITCH.cast(player, SPELL_ID, variant)
end
