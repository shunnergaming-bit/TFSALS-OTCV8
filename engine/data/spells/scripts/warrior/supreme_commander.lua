-- Supreme Commander (Warlord, id 612) - celownik: Grand Standard - wszystkie sztandary w promieniu 5.
-- Logika i liczby: WARRIOR w lib/core/spells_warrior.lua (WARRIOR.values[612]), notes/28-czary-warrior.md.
-- mana="0" w spells.xml: koszt i cooldown schodza przy skutku (WARRIOR.aim), anulowanie nic nie kosztuje.
function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WARRIOR.aim(player, 612, function(caster, position)
		return WARRIOR.supremeCommander(caster, position)
	end)
end
