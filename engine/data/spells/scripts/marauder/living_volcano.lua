-- Living Volcano (Chieftain, id 212, ostateczny) - na X s: obrazenia fizyczne zamieniaja sie w ogien,
-- +Y% obrazen od ognia, co 2 s erupcja Z% wokol postaci (3x3), nie da sie go podpalic.
local SPELL_ID = 212

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	local ms = math.floor(MARAUDER.value(player, SPELL_ID, "duration") * 1000)
	MARAUDER.setBuff(player, "volcano", ms, {fire = MARAUDER.value(player, SPELL_ID, "fire"), nextEruption = 0})
	player:removeCondition(CONDITION_FIRE)
	player:getPosition():sendMagicEffect(CONST_ME_EXPLOSIONAREA)
	player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "You become a living volcano!")
	return true
end
