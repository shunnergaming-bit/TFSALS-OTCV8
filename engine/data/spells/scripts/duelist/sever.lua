-- Sever (Slayer, id 704) - cios wrecz; ranny cel - przebicie na wszystkich wrogow obok niego.
-- Dzialanie: DUELIST.casts[704], liczby: DUELIST.values[704] (lib/core/spells_duelist.lua).

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player or not DUELIST then
		return false
	end
	return DUELIST.cast(player, 704, variant)
end
