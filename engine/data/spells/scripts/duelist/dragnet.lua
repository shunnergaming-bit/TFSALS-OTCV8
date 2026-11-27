-- Dragnet (Gladiator, id 804) - cel do 4 kratek: obrazenia i siec (spowolnienie, jego ciosy zawsze zablokowane).
-- Dzialanie: DUELIST.casts[804], liczby: DUELIST.values[804] (lib/core/spells_duelist.lua).

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player or not DUELIST then
		return false
	end
	return DUELIST.cast(player, 804, variant)
end
