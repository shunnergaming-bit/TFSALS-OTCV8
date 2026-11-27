-- Shattering Cry (Warbringer, id 509) - okrzyk: caly Jade w odlamki (3 na stos), wzmocnienie za 2 stosy.
-- Logika i liczby: WARRIOR w lib/core/spells_warrior.lua (WARRIOR.values[509]), notes/28-czary-warrior.md.
function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WARRIOR.shatteringCry(player)
end
