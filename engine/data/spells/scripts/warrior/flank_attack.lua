-- Flank Attack (Warlord, id 604) - cios wrecz, kleszcze z druzyna albo sztandarem: +Y%.
-- Logika i liczby: WARRIOR w lib/core/spells_warrior.lua (WARRIOR.values[604]), notes/28-czary-warrior.md.
function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WARRIOR.flankAttack(player, Creature(variant:getNumber()))
end
