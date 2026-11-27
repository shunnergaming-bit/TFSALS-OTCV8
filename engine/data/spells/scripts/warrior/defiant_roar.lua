-- Defiant Roar (Warbringer, id 506) - okrzyk: 2 wzmocnienia; pekajacy Jade daje kolejne i celuje odlamkami.
-- Logika i liczby: WARRIOR w lib/core/spells_warrior.lua (WARRIOR.values[506]), notes/28-czary-warrior.md.
function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WARRIOR.defiantRoar(player)
end
