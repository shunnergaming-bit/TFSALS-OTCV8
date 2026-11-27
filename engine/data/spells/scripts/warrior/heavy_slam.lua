-- Heavy Slam (Titan, id 401) - cios wrecz i odrzut o 2 kratki (+ Masa); Zderzenie boli.
-- Logika i liczby: WARRIOR w lib/core/spells_warrior.lua (WARRIOR.values[401]), notes/28-czary-warrior.md.
function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WARRIOR.heavySlam(player, Creature(variant:getNumber()))
end
