-- Sacred Nova (Seraph, id 2507) - Halo rzucajacego wybucha: obrazenia w 7x7 wokol postaci, a kazdy
-- sojusznik w 3 kratkach dostaje Halo rowne procentowi zuzytego. 0.6 s ladowania.
local SPELL_ID = 2507

local combat = Combat()
combat:setParameter(COMBAT_PARAM_TYPE, COMBAT_HOLYDAMAGE)
combat:setParameter(COMBAT_PARAM_EFFECT, CONST_ME_HOLYAREA)
combat:setArea(createCombatArea({
	{1, 1, 1, 1, 1, 1, 1},
	{1, 1, 1, 1, 1, 1, 1},
	{1, 1, 1, 1, 1, 1, 1},
	{1, 1, 1, 3, 1, 1, 1},
	{1, 1, 1, 1, 1, 1, 1},
	{1, 1, 1, 1, 1, 1, 1},
	{1, 1, 1, 1, 1, 1, 1},
}))

function onGetFormulaValues(player)
	return PRIEST.damage(player, SPELL_ID, "damage")
end

combat:setCallback(CALLBACK_PARAM_LEVELMAGICVALUE, "onGetFormulaValues")

local CAST = {spell = "Sacred Nova", time = 600}

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return CASTING.start(player, CAST, variant, function(caster)
		local halo = PRIEST.haloOf(caster)
		local ok = combat:execute(caster, Variant(caster:getPosition()))
		if halo > 0 then
			PRIEST.absorbHalo(caster, halo)
			local share = halo * PRIEST.value(caster, SPELL_ID, "share") / 100
			for _, ally in ipairs(PRIEST.alliesAround(caster, PRIEST.sacredNovaRange)) do
				if ally:getId() ~= caster:getId() then
					PRIEST.addHalo(ally, share, caster:getId())
				end
			end
		end
		return ok
	end)
end
