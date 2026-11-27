-- Mercy (Seraph, id 2503; w drzewku jeszcze jako "Heal") - klik w siebie albo sojusznika, 1 s
-- ladowania, leczy procent maksymalnego zycia celu. Nadmiar leczenia idzie w Halo x1.5.
-- mana="0" w spells.xml: 25 many schodzi dopiero na koniec ladowania (anulowanie nic nie kosztuje).
local SPELL_ID = 2503
local COST = 25
local CAST = {spell = "Mercy", time = 1000}

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return PRIEST.pickAlly(player, "Mercy", function(caster, target)
		local targetId = target:getId()
		CASTING.start(caster, CAST, Variant(caster:getPosition()), function(healer)
			local ally = PRIEST.allyStillValid(healer, targetId)
			if not ally or not PRIEST.payMana(healer, COST) then
				return false
			end
			PRIEST.heal(healer, ally, ally:getMaxHealth() * PRIEST.value(healer, SPELL_ID, "heal") / 100, PRIEST.mercyHaloRate)
			return true
		end)
	end)
end
