-- Phalanx (Warlord, id 607) - 0,5 s: kazdy zolnierz szyku pcha wlocznia najblizszego wroga.
-- Logika i liczby: WARRIOR w lib/core/spells_warrior.lua (WARRIOR.values[607]), notes/28-czary-warrior.md.
function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WARRIOR.timed(player, 607, variant, function(caster)
		return WARRIOR.phalanx(caster)
	end)
end
