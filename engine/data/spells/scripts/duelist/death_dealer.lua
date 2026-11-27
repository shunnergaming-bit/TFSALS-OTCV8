-- Death Dealer (Slayer, id 712) - ostateczny buff: kazde trafienie dobija, overkill bez limitu, leech.
-- Dzialanie: DUELIST.casts[712], liczby: DUELIST.values[712] (lib/core/spells_duelist.lua).

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player or not DUELIST then
		return false
	end
	return DUELIST.cast(player, 712, variant)
end
