-- Penance (Zealot, id 2709) - poswieca 10% maksymalnego zycia: druzyna w 3 kratkach oczyszczona
-- ze szkodliwych warunkow i chroniona przed nowymi przez X s; zycie zasila Retribution x2.
function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	if not PRIEST.castPenance(player) then
		player:sendCancelMessage("You have no life left to give.")
		return false
	end
	PRIEST.tellRetribution(player)
	return true
end
