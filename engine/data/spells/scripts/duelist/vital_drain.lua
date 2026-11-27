-- Vital Drain (Slayer, id 705) - 3x3 wokol postaci (cast 0,4 s), leczy % zadanych obrazen.
-- Dzialanie: DUELIST.casts[705], liczby: DUELIST.values[705] (lib/core/spells_duelist.lua).

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player or not DUELIST then
		return false
	end
	return DUELIST.cast(player, 705, variant)
end
