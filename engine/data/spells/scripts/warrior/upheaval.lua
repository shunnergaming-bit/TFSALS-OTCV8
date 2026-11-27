-- Upheaval (Titan, id 407) - 0,5 s: skalne kolce w stozku 3 kratek, odrzut o 2.
-- Logika i liczby: WARRIOR w lib/core/spells_warrior.lua (WARRIOR.values[407]), notes/28-czary-warrior.md.
function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WARRIOR.timed(player, 407, variant, function(caster)
		return WARRIOR.upheaval(caster)
	end)
end
