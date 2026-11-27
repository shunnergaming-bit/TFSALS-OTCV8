-- Valiant Strike (Champion, id 901) - cios wrecz i prowokacja celu.
-- Dzialanie: DUELIST.casts[901], liczby: DUELIST.values[901] (lib/core/spells_duelist.lua).

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player or not DUELIST then
		return false
	end
	return DUELIST.cast(player, 901, variant)
end
