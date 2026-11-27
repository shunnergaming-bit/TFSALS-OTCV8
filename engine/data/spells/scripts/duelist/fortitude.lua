-- Fortitude (Champion, id 902) - leczenie, wiecej za kazdego sprowokowanego w 3 kratkach.
-- Dzialanie: DUELIST.casts[902], liczby: DUELIST.values[902] (lib/core/spells_duelist.lua).

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player or not DUELIST then
		return false
	end
	return DUELIST.cast(player, 902, variant)
end
