-- Retribution (Zealot, id 2703) - wypuszcza cala zgromadzona Retribution w 5x5 wokol postaci:
-- obrazenia z broni i Intelligence plus procent wypuszczonej Retribution (licznik schodzi do zera).
local SPELL_ID = 2703

local combat = Combat()
combat:setParameter(COMBAT_PARAM_TYPE, COMBAT_HOLYDAMAGE)
combat:setParameter(COMBAT_PARAM_EFFECT, CONST_ME_HOLYAREA)
combat:setArea(createCombatArea({
	{1, 1, 1, 1, 1},
	{1, 1, 1, 1, 1},
	{1, 1, 3, 1, 1},
	{1, 1, 1, 1, 1},
	{1, 1, 1, 1, 1},
}))

local released = {}

function onGetFormulaValues(player)
	return PRIEST.damage(player, SPELL_ID, "damage", released[player:getId()] or 0)
end

combat:setCallback(CALLBACK_PARAM_LEVELMAGICVALUE, "onGetFormulaValues")

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	local id = player:getId()
	local amount = PRIEST.spendRetribution(player, 1)
	released[id] = amount * PRIEST.value(player, SPELL_ID, "retribution") / 100
	local ok = combat:execute(player, Variant(player:getPosition()))
	released[id] = nil
	if amount > 0 then
		player:sendTextMessage(MESSAGE_STATUS_SMALL, string.format("You release %d Retribution.", amount))
	end
	return ok
end
