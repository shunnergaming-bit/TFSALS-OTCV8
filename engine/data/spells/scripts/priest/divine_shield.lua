-- Divine Shield (Seraph, id 2505) - klik w siebie albo sojusznika: przez 15 s pierwszy spadek
-- ponizej 35% zycia leczy i daje Halo (PRIEST.placeDivineShield, wyzwalanie w haku obrazen).
-- mana="0" i krotki cooldown w spells.xml: 30 many i 20 s cooldownu schodza dopiero po kliknieciu,
-- wiec anulowany celownik nic nie kosztuje.
local COST = 30
local COOLDOWN = 20000

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return PRIEST.pickAlly(player, "Divine Shield", function(caster, target)
		if PRIEST.payMana(caster, COST) then
			PRIEST.placeDivineShield(caster, target)
			PRIEST.cooldown(caster, "Divine Shield", COOLDOWN)
		end
	end)
end
