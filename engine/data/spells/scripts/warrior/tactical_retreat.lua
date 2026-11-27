-- Tactical Retreat (Warlord, id 609) - rozkaz 4 s: szybciej, bez spowolnien, potem kontra +Y%.
-- Logika i liczby: WARRIOR w lib/core/spells_warrior.lua (WARRIOR.values[609]), notes/28-czary-warrior.md.
function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WARRIOR.tacticalRetreat(player)
end
