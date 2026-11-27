-- Warlord's Charge (Warlord, id 610) - celownik do 6 kratek: sztandary leca i bija po drodze, +czas.
-- Logika i liczby: WARRIOR w lib/core/spells_warrior.lua (WARRIOR.values[610]), notes/28-czary-warrior.md.
-- mana="0" w spells.xml: koszt i cooldown schodza przy skutku (WARRIOR.aim), anulowanie nic nie kosztuje.
function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WARRIOR.aim(player, 610, function(caster, position)
		return WARRIOR.charge(caster, position)
	end)
end
