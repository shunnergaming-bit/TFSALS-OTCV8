-- Blade Wall (Gladiator, id 808) - buff: blok kazdego ataku z dystansu, -30% ruchu.
-- Dzialanie: DUELIST.casts[808], liczby: DUELIST.values[808] (lib/core/spells_duelist.lua).

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player or not DUELIST then
		return false
	end
	return DUELIST.cast(player, 808, variant)
end
