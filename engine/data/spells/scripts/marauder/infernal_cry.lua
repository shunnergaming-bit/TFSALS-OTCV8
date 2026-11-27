-- Infernal Cry (Chieftain, id 206) - okrzyk 5x5: wrogowie pokryci popiolem na 6 s dostaja X% wiecej
-- obrazen od ognia (od kazdego - PROFESSION_SPELLS.expose) i sa 15% wolniejsi. Nastepny Flame Strike
-- albo Molten Strike podpala zawsze.
local SPELL_ID = 206

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	local config = MARAUDER.infernalCry
	local percent = MARAUDER.value(player, SPELL_ID, "fire")
	for _, enemy in ipairs(PROFESSION_SPELLS.enemiesAround(player, player:getPosition(), config.radius, config.radius)) do
		PROFESSION_SPELLS.expose(enemy, "ash", percent, config.durationMs, COMBAT_FIREDAMAGE)
		MARAUDER.slow(enemy, config.slowPercent, config.durationMs)
		enemy:getPosition():sendMagicEffect(CONST_ME_HITBYFIRE)
	end
	MARAUDER.state.sureIgnite[player:getId()] = true
	player:getPosition():sendMagicEffect(CONST_ME_SOUND_RED)
	return true
end
