-- Eye of Eternity (Oracle, id 2612, ostateczny) - przez X s ladunek Foresight co 2 s i szybsze
-- cooldowny; gdy oko sie zamknie, gracz wraca tam, gdzie je otworzyl, z co najmniej tamtym
-- zyciem i mana (PRIEST.openEye, petla modulu).
function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	PRIEST.openEye(player)
	return true
end
