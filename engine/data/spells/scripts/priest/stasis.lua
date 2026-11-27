-- Stasis (Oracle, id 2605) - klik w siebie albo sojusznika: przez X s nic go nie rani i nie moze
-- sie ruszac, raty Time Ward czekaja (PRIEST.placeStasis). Atakow i czarow celu silnik nie blokuje.
-- mana="0" i krotki cooldown w spells.xml: 30 many i 30 s schodza po kliknieciu.
function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return PRIEST.castOnAlly(player, "Stasis", 30, 30000, PRIEST.placeStasis)
end
