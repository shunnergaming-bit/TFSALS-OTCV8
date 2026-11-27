-- Riposte (Gladiator, id 801) - cios wrecz; po bloku w ostatnich 3 s mocniej, bez many i +1 Crowd's Favor.
-- Dzialanie: DUELIST.casts[801], liczby: DUELIST.values[801] (lib/core/spells_duelist.lua).

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player or not DUELIST then
		return false
	end
	return DUELIST.cast(player, 801, variant)
end
