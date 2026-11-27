-- Taunt (Champion, id 903) - okrzyk: prowokacja wrogow w 2 kratkach (3 przy 10 punktach).
-- Dzialanie: DUELIST.casts[903], liczby: DUELIST.values[903] (lib/core/spells_duelist.lua).

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player or not DUELIST then
		return false
	end
	return DUELIST.cast(player, 903, variant)
end
