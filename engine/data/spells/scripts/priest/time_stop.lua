-- Time Stop (Oracle, id 2610) - strefa 5x5 na wskazanej kratce: potwory stoja w miejscu i nie
-- atakuja przez X s (paraliz + setIdle), a obrazenia Priesta w nie rosna o Y%; graczy tylko
-- spowalnia o 80% (decyzja usera). 0.8 s ladowania po kliknieciu.
-- mana="0" i krotki cooldown w spells.xml: 60 many i 45 s schodza po rzuceniu.
local COST = 60
local COOLDOWN = 45000

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	GROUND_FX.requestAim(player, "Time Stop", 5, function(caster, position)
		CASTING.start(caster, {spell = "Time Stop", time = 800}, Variant(position), function(c)
			if not PRIEST.payMana(c, COST) then
				return false
			end
			PRIEST.stopTime(c, position)
			PRIEST.cooldown(c, "Time Stop", COOLDOWN)
			return true
		end)
	end)
	return true
end
