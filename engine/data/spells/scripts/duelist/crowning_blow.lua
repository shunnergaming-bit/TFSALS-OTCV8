-- Crowning Blow (Champion, id 910) - cel + sprowokowani w 3 kratkach (cast 0,5 s), mocniejszy z Valour.
-- Dzialanie: DUELIST.casts[910], liczby: DUELIST.values[910] (lib/core/spells_duelist.lua).

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player or not DUELIST then
		return false
	end
	return DUELIST.cast(player, 910, variant)
end
