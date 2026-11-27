-- Culling Strike (Slayer, id 703) - cios wrecz z dobiciem ponizej progu; dobicie oddaje mane i zdejmuje cooldown.
-- Dzialanie: DUELIST.casts[703], liczby: DUELIST.values[703] (lib/core/spells_duelist.lua).

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player or not DUELIST then
		return false
	end
	return DUELIST.cast(player, 703, variant)
end
