-- Titanic Hide (Titan, id 402) - buff 12 s: +X% maks. zycia, +1 Masy, odpycha wrogow bijacych wrecz.
-- Logika i liczby: WARRIOR w lib/core/spells_warrior.lua (WARRIOR.values[402]), notes/28-czary-warrior.md.
function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WARRIOR.titanicHide(player)
end
