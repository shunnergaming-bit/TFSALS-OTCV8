-- Deafening Shout (Warbringer, id 503) - okrzyk 7x7: cisza potworow, 2 wzmocnienia (Jade i cisza).
-- Logika i liczby: WARRIOR w lib/core/spells_warrior.lua (WARRIOR.values[503]), notes/28-czary-warrior.md.
function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WARRIOR.deafeningShout(player)
end
