-- Light Wings (Seraph, id 2506) - skrzydla swiatla na 8 s: szybciej, bez spowolnien i paralizu,
-- co 2 s pioro leczy najbardziej rannego sojusznika w 5 kratkach (PRIEST.startWings, petla modulu).
function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	PRIEST.startWings(player)
	return true
end
