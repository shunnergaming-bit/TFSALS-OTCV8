-- Mind Blast (Oracle, id 2606) - wizje przyszlosci: obrazenia w cel i wrogow obok niego (3x3);
-- zuzywa wszystkie ladunki Foresight, kazdy podbija obrazenia. 0.6 s ladowania.
local SPELL_ID = 2606

local combat = Combat()
combat:setParameter(COMBAT_PARAM_TYPE, COMBAT_HOLYDAMAGE)
combat:setParameter(COMBAT_PARAM_EFFECT, CONST_ME_PURPLEENERGY)
combat:setArea(createCombatArea(AREA_SQUARE1X1))

local bonus = {}

function onGetFormulaValues(player)
	return PRIEST.damage(player, SPELL_ID, "damage", 0, bonus[player:getId()] or 0)
end

combat:setCallback(CALLBACK_PARAM_LEVELMAGICVALUE, "onGetFormulaValues")

local CAST = {spell = "Mind Blast", time = 600}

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
		local charges = PRIEST.consumeForesight(caster, true)
		bonus[id] = charges * PRIEST.value(caster, SPELL_ID, "perCharge")
		local ok = combat:execute(caster, Variant(target:getPosition()))
		bonus[id] = nil
		return ok
	end)
end
