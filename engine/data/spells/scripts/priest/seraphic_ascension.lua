-- Seraphic Ascension (Seraph, id 2512, ostateczny) - przez X s: bez spowolnien i paralizu,
-- podwojny limit Halo, leczenie rozlewa sie na sojusznikow obok celu i razi najblizszego wroga
-- (PRIEST.startAscension, PRIEST.heal).
function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	PRIEST.startAscension(player)
	return true
end
