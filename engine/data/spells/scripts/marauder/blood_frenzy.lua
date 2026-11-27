-- Blood Frenzy (Berserker, id 309) - zuzywa cale Rage: za kazde 10 Rage leczy X% maksymalnego zycia
-- i daje Y% szybkosci ataku na 6 s. Ponizej 10 Rage nie da sie rzucic.
local SPELL_ID = 309

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	local rage = MARAUDER.rageOf(player)
	local tens = math.floor(rage / 10)
	if tens < 1 then
		player:sendCancelMessage("You need at least 10 Rage.")
		player:getPosition():sendMagicEffect(CONST_ME_POFF)
		return false
	end
	MARAUDER.setRage(player, 0)
	local heal = math.floor(player:getMaxHealth() * MARAUDER.value(player, SPELL_ID, "heal") * tens / 100)
	player:addHealth(heal)
	MARAUDER.attackSpeedFor(player, MARAUDER.subIds.bloodFrenzySpeed,
		MARAUDER.value(player, SPELL_ID, "attackSpeed") * tens, MARAUDER.bloodFrenzy.durationMs)
	player:getPosition():sendMagicEffect(CONST_ME_DRAWBLOOD)
	player:sendTextMessage(MESSAGE_STATUS_SMALL, string.format("Blood Frenzy consumes %d Rage.", rage))
	return true
end
