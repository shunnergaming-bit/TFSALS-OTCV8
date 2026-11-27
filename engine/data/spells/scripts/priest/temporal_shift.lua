-- Temporal Shift (Oracle, id 2607) - klik w siebie albo sojusznika: jego pozostale cooldowny
-- (czary drzewka i grupy) krotsze o X% (PRIEST.cutCooldowns).
-- mana="0" i krotki cooldown w spells.xml: 35 many i 30 s schodza po kliknieciu.
local SPELL_ID = 2607

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return PRIEST.castOnAlly(player, "Temporal Shift", 35, PRIEST.temporalShiftCooldownMs, function(caster, target)
		PRIEST.cutCooldowns(target, PRIEST.value(caster, SPELL_ID, "cut") / 100)
		target:getPosition():sendMagicEffect(CONST_ME_MAGIC_BLUE)
	end)
end
