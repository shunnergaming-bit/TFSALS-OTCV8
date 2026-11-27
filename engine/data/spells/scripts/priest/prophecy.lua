-- Prophecy (Oracle, id 2603) - gracz i druzyna w 3 kratkach dostaja ladunek Foresight
-- (2 od 5 punktow), ktory trwa X s. 0.5 s ladowania.
local SPELL_ID = 2603
local CAST = {spell = "Prophecy", time = 500}

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return CASTING.start(player, CAST, variant, function(caster)
		local charges = PRIEST.points(caster, SPELL_ID) >= PRIEST.prophecy.bonusChargeAt and 2 or 1
		local duration = math.floor(PRIEST.value(caster, SPELL_ID, "duration") * 1000)
		for _, ally in ipairs(PRIEST.alliesAround(caster, PRIEST.prophecy.range)) do
			PRIEST.addForesight(ally, charges, duration)
		end
		caster:getPosition():sendMagicEffect(CONST_ME_PURPLEENERGY)
		return true
	end)
end
