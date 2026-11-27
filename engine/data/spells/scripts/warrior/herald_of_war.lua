-- Herald of War (Warbringer, id 512) - ostateczny okrzyk: obrazenia z echem, pelny Jade, kazdy cios wzmocniony.
-- Logika i liczby: WARRIOR w lib/core/spells_warrior.lua (WARRIOR.values[512]), notes/28-czary-warrior.md.
function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WARRIOR.herald(player)
end
