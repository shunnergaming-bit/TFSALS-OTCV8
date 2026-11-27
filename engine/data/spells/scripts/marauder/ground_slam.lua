-- Ground Slam (Juggernaut, id 104) - fala przed postacia: 3 kratki + 1 za ladunek Endurance,
-- X% obrazen broni i spowolnienie o 25% na 3 s. Ladowanie 0.5 s (lib/core/casting.lua).
local SPELL_ID = 104
local CAST = {spell = "Ground Slam", time = 500}

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return CASTING.start(player, CAST, variant, function(caster)
		local length = MARAUDER.groundSlam.length + MARAUDER.enduranceOf(caster)
		local minimum, maximum = MARAUDER.damage(caster, SPELL_ID, "physical")
		local hit = MARAUDER.hitTiles(caster, MARAUDER.line(caster, length), COMBAT_PHYSICALDAMAGE,
			minimum, maximum, CONST_ME_GROUNDSHAKER)
		for _, enemy in ipairs(hit) do
			MARAUDER.slow(enemy, MARAUDER.groundSlam.slowPercent, MARAUDER.groundSlam.slowMs)
		end
		return true
	end)
end
