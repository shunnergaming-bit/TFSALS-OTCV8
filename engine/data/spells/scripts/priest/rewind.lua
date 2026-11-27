-- Rewind (Oracle, id 2609) - klik w siebie albo sojusznika: wraca tam, gdzie stal 3 s temu, odzyskuje
-- X% zycia i many straconych od tej chwili, raty Time Ward przepadaja (PRIEST.rewindTo).
-- mana="0" i krotki cooldown w spells.xml: 40 many i 30 s schodza po kliknieciu.
local SPELL_ID = 2609

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	PRIEST.ensureLoop()
	return PRIEST.castOnAlly(player, "Rewind", 40, PRIEST.rewind.cooldownMs, function(caster, target)
		local point = PRIEST.trailAt(target, PRIEST.rewind.seconds)
		if not point then
			caster:sendCancelMessage("There is nothing to rewind yet.")
			return false
		end
		return PRIEST.rewindTo(target, point, PRIEST.value(caster, SPELL_ID, "recover"))
	end)
end
