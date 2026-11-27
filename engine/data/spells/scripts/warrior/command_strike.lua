-- Command Strike (Warlord, id 601) - cios wrecz +Y% za kazdego zolnierza szyku.
-- Logika i liczby: WARRIOR w lib/core/spells_warrior.lua (WARRIOR.values[601]), notes/28-czary-warrior.md.
function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WARRIOR.commandStrike(player, Creature(variant:getNumber()))
end
