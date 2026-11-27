-- Radiance (Seraph, id 2504) - slup swiatla na cel: obrazenia w 3x3 wokol celu, kazdy trafiony
-- wrog (najwyzej 5) dokleja rzucajacemu Halo rowne procentowi jego maksymalnego zycia.
local SPELL_ID = 2504

local combat = Combat()
combat:setParameter(COMBAT_PARAM_TYPE, COMBAT_HOLYDAMAGE)
combat:setParameter(COMBAT_PARAM_EFFECT, CONST_ME_HOLYAREA)
combat:setArea(createCombatArea(AREA_SQUARE1X1))

local hits = {}

function onTargetCreature(creature, target)
	local id = creature:getId()
	if hits[id] and target:getId() ~= id and not target:isPlayer() then
		hits[id] = hits[id] + 1
	end
	return true
end

combat:setCallback(CALLBACK_PARAM_TARGETCREATURE, "onTargetCreature")

function onGetFormulaValues(player)
	return PRIEST.damage(player, SPELL_ID, "damage")
end

combat:setCallback(CALLBACK_PARAM_LEVELMAGICVALUE, "onGetFormulaValues")

local CAST = {spell = "Radiance", time = 600}

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return CASTING.start(player, CAST, variant, function(caster, var)
		local target = Creature(var:getNumber())
		if not target then
			return false
		end
		local id = caster:getId()
		hits[id] = 0
		local ok = combat:execute(caster, Variant(target:getPosition()))
		local count = math.min(PRIEST.radianceMaxTargets, hits[id] or 0)
		hits[id] = nil
		if ok and count > 0 then
			PRIEST.addHalo(caster, caster:getMaxHealth() * PRIEST.value(caster, SPELL_ID, "halo") / 100 * count)
		end
		return ok
	end)
end
