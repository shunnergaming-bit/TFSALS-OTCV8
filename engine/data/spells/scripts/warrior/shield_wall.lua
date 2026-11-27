-- Shield Wall (Warlord, id 603) - rozkaz 8 s: armour oddzialu +X% za zolnierza.
-- Logika i liczby: WARRIOR w lib/core/spells_warrior.lua (WARRIOR.values[603]), notes/28-czary-warrior.md.
function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WARRIOR.shieldWall(player)
end
