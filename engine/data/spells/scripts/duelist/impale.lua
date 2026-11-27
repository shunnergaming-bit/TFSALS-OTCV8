-- Impale (Champion, id 904) - linia 3 kratek przez cel; sprowokowani daja wiecej Valour.
-- Dzialanie: DUELIST.casts[904], liczby: DUELIST.values[904] (lib/core/spells_duelist.lua).

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player or not DUELIST then
		return false
	end
	return DUELIST.cast(player, 904, variant)
end
