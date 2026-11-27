-- Immovable (Juggernaut, id 106) - buff: X% mniej obrazen (+2% za ladunek Endurance), a kazde
-- otrzymane trafienie daje ladunek (raz na sekunde) - MARAUDER.onTakeDamage.
local SPELL_ID = 106

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	local seconds = MARAUDER.value(player, SPELL_ID, "duration")
	MARAUDER.setBuff(player, "immovable", math.floor(seconds * 1000),
		{reduction = MARAUDER.value(player, SPELL_ID, "reduction")})
	player:getPosition():sendMagicEffect(CONST_ME_BLOCKHIT)
	player:sendTextMessage(MESSAGE_STATUS_SMALL, string.format("You plant your feet for %.1f seconds.", seconds))
	return true
end
