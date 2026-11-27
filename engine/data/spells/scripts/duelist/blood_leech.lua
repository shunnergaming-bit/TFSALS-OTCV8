-- Blood Leech (Slayer, id 702) - aura za rezerwacje 20% many: leech z obrazen fizycznych.
-- Dzialanie: DUELIST.casts[702], liczby: DUELIST.values[702] (lib/core/spells_duelist.lua).
if DUELIST and AURAS then
	AURAS.register(DUELIST.auras["Blood Leech"])
end

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player or not DUELIST then
		return false
	end
	return DUELIST.cast(player, 702, variant)
end
