-- Blazing Fury (Chieftain, id 209) - buff 10 s: kazde trafienie dodaje zar; 5 zarow wybucha za X%
-- obrazen broni jako ogien wokol postaci i podpala (MARAUDER.onDealDamage / emberBurst).
function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	MARAUDER.setBuff(player, "blazing", MARAUDER.blazingFury.durationMs, {embers = 0})
	player:getPosition():sendMagicEffect(CONST_ME_FIREAREA)
	player:sendTextMessage(MESSAGE_STATUS_SMALL, "Embers start circling you.")
	return true
end
