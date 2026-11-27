-- Sand Toss (Gladiator, id 803) - stozek 3 kratki przed postacia: obrazenia i oslepienie.
-- Dzialanie: DUELIST.casts[803], liczby: DUELIST.values[803] (lib/core/spells_duelist.lua).

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player or not DUELIST then
		return false
	end
	return DUELIST.cast(player, 803, variant)
end
