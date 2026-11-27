-- Goading Presence (Champion, id 905) - aura za rezerwacje many: co 3 s prowokacja wrogow obok.
-- Dzialanie: DUELIST.casts[905], liczby: DUELIST.values[905] (lib/core/spells_duelist.lua).
if DUELIST and AURAS then
	AURAS.register(DUELIST.auras["Goading Presence"])
end

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player or not DUELIST then
		return false
	end
	return DUELIST.cast(player, 905, variant)
end
