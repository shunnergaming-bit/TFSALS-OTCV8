-- Earthbound Totem (Warbringer, id 507) - celownik do 5 kratek, 0,6 s: totem 15 s - prowokacja i Jade Crust.
-- Logika i liczby: WARRIOR w lib/core/spells_warrior.lua (WARRIOR.values[507]), notes/28-czary-warrior.md.
-- mana="0" w spells.xml: koszt i cooldown schodza przy postawieniu (WARRIOR.aim).
function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WARRIOR.aim(player, 507, function(caster, position)
		return WARRIOR.placeTotem(caster, 507, position)
	end)
end
