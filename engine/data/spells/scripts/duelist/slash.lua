-- Slash (Slayer, id 701) - cios wrecz, mocniejszy przeciw rannemu celowi (za kazde 10% brakujacego zycia).
-- Dzialanie: DUELIST.casts[701], liczby: DUELIST.values[701] (lib/core/spells_duelist.lua).

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player or not DUELIST then
		return false
	end
	return DUELIST.cast(player, 701, variant)
end
