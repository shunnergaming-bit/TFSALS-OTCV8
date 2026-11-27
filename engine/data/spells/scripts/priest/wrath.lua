-- Wrath (Zealot, id 2707) - swiete lancuchy przyciagaja do 6 wrogow z 4 kratek i ranie ich.
-- Bossy (pushable=0) nie daja sie przyciagnac, ale obrywaja. 0.5 s ladowania.
local CAST = {spell = "Wrath", time = 500}

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return CASTING.start(player, CAST, variant, function(caster)
		if PRIEST.castWrath(caster) == 0 then
			caster:sendCancelMessage("There is no one to drag.")
		end
		return true
	end)
end
