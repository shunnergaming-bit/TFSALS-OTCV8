-- Renewal (Seraph, id 2508) - klik w siebie albo sojusznika: leczy co 2 s przez 12 s; gdy cel ma
-- pelne zycie, Renewal skacze na najbardziej rannego sojusznika obok (PRIEST.placeRenewal).
-- mana="0" i krotki cooldown w spells.xml: 30 many i 8 s schodza po kliknieciu.
function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return PRIEST.castOnAlly(player, "Renewal", 30, 8000, PRIEST.placeRenewal)
end
