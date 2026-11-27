-- Warbringer's Call (Warbringer, id 510) - okrzyk: 4 wzmocnienia z echem po 0,5 s.
-- Logika i liczby: WARRIOR w lib/core/spells_warrior.lua (WARRIOR.values[510]), notes/28-czary-warrior.md.
function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WARRIOR.warbringersCall(player)
end
