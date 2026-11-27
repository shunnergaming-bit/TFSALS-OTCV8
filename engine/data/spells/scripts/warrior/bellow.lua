-- Bellow (Warbringer, id 504) - okrzyk: 3 wzmocnienia z fala dzwieku przez cel.
-- Logika i liczby: WARRIOR w lib/core/spells_warrior.lua (WARRIOR.values[504]), notes/28-czary-warrior.md.
function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WARRIOR.bellow(player)
end
