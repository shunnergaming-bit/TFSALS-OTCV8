-- Avalanche (Titan, id 410) - 0,8 s: trzy glazy tocza sie 6 kratek i pchaja wrogow.
-- Logika i liczby: WARRIOR w lib/core/spells_warrior.lua (WARRIOR.values[410]), notes/28-czary-warrior.md.
function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WARRIOR.timed(player, 410, variant, function(caster)
		return WARRIOR.avalanche(caster)
	end)
end
