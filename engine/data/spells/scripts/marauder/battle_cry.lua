-- Battle Cry (Berserker, id 305) - ryk: +4 Rage za kazdego wroga w 5x5 (max 20), wrogowie
-- zastraszeni na 6 s dostaja X% wiecej obrazen (od kazdego - PROFESSION_SPELLS.expose).
local SPELL_ID = 305

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	local config = MARAUDER.battleCry
	local enemies = PROFESSION_SPELLS.enemiesAround(player, player:getPosition(), config.radius, config.radius)
	local percent = MARAUDER.value(player, SPELL_ID, "intimidate")
	for _, enemy in ipairs(enemies) do
		PROFESSION_SPELLS.expose(enemy, "intimidate", percent, config.durationMs)
		enemy:getPosition():sendMagicEffect(CONST_ME_SOUND_RED)
	end
	local origin = player:getPosition()
	Position(origin.x + config.effectAnchor, origin.y + config.effectAnchor, origin.z):sendMagicEffect(config.effect)
	if #enemies > 0 then
		MARAUDER.addRage(player, math.min(config.rageMax, #enemies * config.ragePerEnemy))
	end
	return true
end
