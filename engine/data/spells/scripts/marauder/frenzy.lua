-- Frenzy (Berserker, id 303) - szybki cios wrecz X% obrazen broni i stos Frenzy na 8 s (+4% szybkosci
-- ataku i obrazen za stos). Do 3 stosow, +1 przy 5 i 10 punktach. Nowy stos odswieza czas.
local SPELL_ID = 303

local combat = Combat()
combat:setParameter(COMBAT_PARAM_TYPE, COMBAT_PHYSICALDAMAGE)
combat:setParameter(COMBAT_PARAM_EFFECT, CONST_ME_HITAREA)
combat:setParameter(COMBAT_PARAM_BLOCKARMOR, true)

function onGetFormulaValues(player)
	return MARAUDER.damage(player, SPELL_ID, "physical")
end

combat:setCallback(CALLBACK_PARAM_LEVELMAGICVALUE, "onGetFormulaValues")

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return combat:execute(creature, variant)
	end
	if not combat:execute(player, variant) then
		return false
	end
	local config = MARAUDER.frenzy
	local max = config.maxStacks
	local points = MARAUDER.points(player, SPELL_ID)
	for _, at in ipairs(config.extraStacksAt) do
		if points >= at then max = max + 1 end
	end
	local entry = MARAUDER.state.frenzy[player:getId()]
	local stacks = (entry and entry.expires >= os.mtime()) and entry.stacks or 0
	stacks = math.min(max, stacks + 1)
	MARAUDER.state.frenzy[player:getId()] = {stacks = stacks, expires = os.mtime() + config.durationMs}
	MARAUDER.attackSpeedFor(player, MARAUDER.subIds.frenzySpeed, stacks * config.perStack, config.durationMs)
	player:sendTextMessage(MESSAGE_STATUS_SMALL, string.format("Frenzy: %d/%d.", stacks, max))
	return true
end
