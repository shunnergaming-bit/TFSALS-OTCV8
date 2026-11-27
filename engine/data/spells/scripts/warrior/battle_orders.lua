-- Battle Orders (Warlord, id 606) - rozkaz: sztandary ida z oddzialem (strefy z sila Y%).
-- Logika i liczby: WARRIOR w lib/core/spells_warrior.lua (WARRIOR.values[606]), notes/28-czary-warrior.md.
function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WARRIOR.battleOrders(player)
end
