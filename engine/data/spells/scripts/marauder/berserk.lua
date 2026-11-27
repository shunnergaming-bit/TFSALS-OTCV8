-- Berserk (Berserker, id 312, ostateczny) - wymaga 20 Rage: +X% obrazen, +20% szybkosci ataku,
-- Y% mniej otrzymanych obrazen. Pali Rage coraz szybciej (1, 2, 3... na sekunde - tick w MARAUDER)
-- i konczy sie, gdy Rage spadnie do zera.
local SPELL_ID = 312
local MAX_MS = 120000

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	if MARAUDER.rageOf(player) < MARAUDER.berserk.requiredRage then
		player:sendCancelMessage(string.format("You need at least %d Rage.", MARAUDER.berserk.requiredRage))
		player:getPosition():sendMagicEffect(CONST_ME_POFF)
		return false
	end
	MARAUDER.setBuff(player, "berserk", MAX_MS, {damage = MARAUDER.value(player, SPELL_ID, "damage"),
		reduction = MARAUDER.value(player, SPELL_ID, "reduction"), drain = 0})
	MARAUDER.attackSpeedFor(player, MARAUDER.subIds.berserkSpeed, MARAUDER.berserk.attackSpeed, MAX_MS)
	player:getPosition():sendMagicEffect(CONST_ME_EXPLOSIONHIT)
	player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "You go berserk!")
	return true
end
