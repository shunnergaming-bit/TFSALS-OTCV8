-- Giant's Grip (Titan, id 409) - celownik do 5 kratek: chwyt wroga obok i rzut; ladowanie = Zderzenie.
-- Logika i liczby: WARRIOR w lib/core/spells_warrior.lua (WARRIOR.values[409]), notes/28-czary-warrior.md.
-- mana="0" w spells.xml: koszt i cooldown schodza przy skutku (WARRIOR.aim), anulowanie nic nie kosztuje.
function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WARRIOR.aim(player, 409, function(caster, position)
		return WARRIOR.giantsGrip(caster, position)
	end)
end
