-- Colosseum (Gladiator, id 810) - pierscien kolumn wokol postaci (cast 0,8 s).
-- Dzialanie: DUELIST.casts[810], liczby: DUELIST.values[810] (lib/core/spells_duelist.lua).

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player or not DUELIST then
		return false
	end
	return DUELIST.cast(player, 810, variant)
end
