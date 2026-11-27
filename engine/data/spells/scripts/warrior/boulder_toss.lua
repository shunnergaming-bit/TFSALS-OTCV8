-- Boulder Toss (Titan, id 404) - celownik do 6 kratek, 0,6 s: glaz 3x3, srodek odlatuje, glaz stoi 6 s.
-- Logika i liczby: WARRIOR w lib/core/spells_warrior.lua (WARRIOR.values[404]), notes/28-czary-warrior.md.
-- mana="0" w spells.xml: koszt i cooldown schodza przy skutku (WARRIOR.aim), anulowanie nic nie kosztuje.
function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WARRIOR.aim(player, 404, function(caster, position)
		return WARRIOR.boulderToss(caster, position)
	end)
end
