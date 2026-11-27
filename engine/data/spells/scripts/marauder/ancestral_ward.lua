-- Ancestral Ward (Chieftain, id 202) - buff na 12 s: czesc otrzymanych obrazen idzie na najblizszy
-- totem w 5 kratkach (lib/core/totems.lua), a bez totemu +X% odpornosci na ogien
-- (MARAUDER.onTakeDamage / damageFactor). Liczby: MARAUDER.values[202].
function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	MARAUDER.placeWard(player)
	return true
end
