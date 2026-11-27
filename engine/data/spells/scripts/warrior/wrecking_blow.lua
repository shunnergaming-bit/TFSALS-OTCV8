-- Wrecking Blow (Titan, id 406) - 0,8 s: cios, cel leci 4 kratki i taranuje wrogow po drodze.
-- Logika i liczby: WARRIOR w lib/core/spells_warrior.lua (WARRIOR.values[406]), notes/28-czary-warrior.md.
function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WARRIOR.timed(player, 406, variant, function(caster, var)
		return WARRIOR.wreckingBlow(caster, Creature(var:getNumber()))
	end)
end
