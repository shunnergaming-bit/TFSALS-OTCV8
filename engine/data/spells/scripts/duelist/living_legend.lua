-- Living Legend (Champion, id 912) - ostateczny buff: prowokacja co sekunde, maks. Valour, podwojne premie.
-- Dzialanie: DUELIST.casts[912], liczby: DUELIST.values[912] (lib/core/spells_duelist.lua).

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player or not DUELIST then
		return false
	end
	return DUELIST.cast(player, 912, variant)
end
