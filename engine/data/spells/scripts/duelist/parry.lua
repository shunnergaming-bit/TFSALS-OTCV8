-- Parry (Gladiator, id 802) - 3 s wiecej bloku (sufit 90%), blok daje 2 Crowd's Favor.
-- Dzialanie: DUELIST.casts[802], liczby: DUELIST.values[802] (lib/core/spells_duelist.lua).

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player or not DUELIST then
		return false
	end
	return DUELIST.cast(player, 802, variant)
end
