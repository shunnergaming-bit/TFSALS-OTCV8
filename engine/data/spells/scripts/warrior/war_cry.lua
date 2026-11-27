-- War Cry (Warbringer, id 501) - okrzyk 5x5: obrazenia i 2-4 wzmocnione ciosy (+X% obrazen).
-- Logika i liczby: WARRIOR w lib/core/spells_warrior.lua (WARRIOR.values[501]), notes/28-czary-warrior.md.
function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WARRIOR.warCry(player)
end
