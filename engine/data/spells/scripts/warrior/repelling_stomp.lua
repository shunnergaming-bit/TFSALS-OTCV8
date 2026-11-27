-- Repelling Stomp (Titan, id 403) - tupniecie 3x3: obrazenia i odrzut o 1 kratke od Titana.
-- Logika i liczby: WARRIOR w lib/core/spells_warrior.lua (WARRIOR.values[403]), notes/28-czary-warrior.md.
function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WARRIOR.repellingStomp(player)
end
