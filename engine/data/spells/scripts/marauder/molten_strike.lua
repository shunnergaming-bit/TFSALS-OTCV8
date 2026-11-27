-- Molten Strike (Chieftain, id 203) - cios wrecz ogniem i 3 kule magmy na kratki wokol celu
-- (+1 kula przy 5 i 10 punktach), kazda Y% obrazen broni jako ogien. Po Infernal Cry podpala zawsze.
local SPELL_ID = 203

local combat = Combat()
combat:setParameter(COMBAT_PARAM_TYPE, COMBAT_FIREDAMAGE)
combat:setParameter(COMBAT_PARAM_EFFECT, CONST_ME_FIREATTACK)

function onGetFormulaValues(player)
	return MARAUDER.damage(player, SPELL_ID, "fire")
end

combat:setCallback(CALLBACK_PARAM_LEVELMAGICVALUE, "onGetFormulaValues")

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return combat:execute(creature, variant)
	end
	local target = Creature(variant:getNumber())
	if not target or not combat:execute(player, variant) then
		return false
	end
	local center = target:getPosition()
	if MARAUDER.state.sureIgnite[player:getId()] then
		MARAUDER.state.sureIgnite[player:getId()] = nil
		local minimum, maximum = MARAUDER.damage(player, SPELL_ID, "fire")
		MARAUDER.ignite(player, target, MARAUDER.averageHit(minimum, maximum))
	end

	local balls = MARAUDER.molten.balls
	local points = MARAUDER.points(player, SPELL_ID)
	for _, at in ipairs(MARAUDER.molten.extraBallsAt) do
		if points >= at then balls = balls + 1 end
	end
	local minimum, maximum = MARAUDER.damageOf(player, SPELL_ID, "ball", "fire")
	local from = player:getPosition()
	local spread = MARAUDER.molten.spread
	for _ = 1, balls do
		local tile = Position(center.x + math.random(-spread, spread), center.y + math.random(-spread, spread), center.z)
		if from:isSightClear(tile) then
			from:sendDistanceEffect(tile, CONST_ANI_FIRE)
			MARAUDER.hitTiles(player, {tile}, COMBAT_FIREDAMAGE, minimum, maximum, CONST_ME_FIREAREA)
		end
	end
	return true
end
