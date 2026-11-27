-- Fanaticism (Zealot, id 2708) - slub na 12 s: nic nie leczy, Retribution rosnie podwojnie i nie
-- zanika; na koniec leczy X% Retribution zebranej w czasie slubu (PRIEST.swearVow).
function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	PRIEST.swearVow(player)
	return true
end
