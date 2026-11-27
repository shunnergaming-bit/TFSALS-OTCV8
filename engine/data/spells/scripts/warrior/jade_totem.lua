-- Jade Totem (Warbringer, id 502) - celownik do 5 kratek: jadeitowy totem 20 s - prowokuje, trafienia daja Jade.
-- Logika i liczby: WARRIOR w lib/core/spells_warrior.lua (WARRIOR.values[502]), notes/28-czary-warrior.md.
-- mana="0" w spells.xml: koszt i cooldown schodza przy postawieniu (WARRIOR.aim).
function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WARRIOR.aim(player, 502, function(caster, position)
		return WARRIOR.placeTotem(caster, 502, position)
	end)
end
