-- Salute the Crowd (Gladiator, id 809) - zuzywa Crowd's Favor: wlocznia na stos w losowego wroga do 4 kratek.
-- Dzialanie: DUELIST.casts[809], liczby: DUELIST.values[809] (lib/core/spells_duelist.lua).

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player or not DUELIST then
		return false
	end
	return DUELIST.cast(player, 809, variant)
end
