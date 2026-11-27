-- Rampage (Berserker, id 310) - buff 20 s: kazde zabicie daje stos (+X% obrazen, +1% szybkosci ruchu,
-- max 20) i przedluza Rampage o 2 s; Rage nie zanika (MARAUDER.onKill, MARAUDER.rageOf).
function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	MARAUDER.setBuff(player, "rampage", MARAUDER.rampage.durationMs, {stacks = 0})
	player:getPosition():sendMagicEffect(CONST_ME_MAGIC_RED)
	player:sendTextMessage(MESSAGE_STATUS_SMALL, "You go on a rampage!")
	return true
end
