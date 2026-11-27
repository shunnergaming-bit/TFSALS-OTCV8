-- Crusade (Zealot, id 2706) - krucjata na 10 s: druzyna w 4 kratkach szybsza o 15%, a co sekunde
-- kazdy sojusznik z celem dorzuca mu swiety ogien z Retribution Zealota (X% licznika, zuzywa 2%).
function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	PRIEST.startCrusade(player)
	PRIEST.tellRetribution(player)
	return true
end
