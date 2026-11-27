-- Massacre (Slayer, id 710) - cios z dobiciem (cast 0,5 s); gdy cel zginie, ostrze skacze dalej z calym overkill.
-- Dzialanie: DUELIST.casts[710], liczby: DUELIST.values[710] (lib/core/spells_duelist.lua).

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player or not DUELIST then
		return false
	end
	return DUELIST.cast(player, 710, variant)
end
