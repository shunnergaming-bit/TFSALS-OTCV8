-- Shield Toss (Gladiator, id 807) - linia do 5 kratek tam i z powrotem; 1 s bez bloku.
-- Dzialanie: DUELIST.casts[807], liczby: DUELIST.values[807] (lib/core/spells_duelist.lua).

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player or not DUELIST then
		return false
	end
	return DUELIST.cast(player, 807, variant)
end
