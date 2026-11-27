-- Sztandar (notes/24-efekty-runiczne.md): cala logika w data/lib/core/banners.lua.
-- Czar tylko prosi o wskazanie kratki; mana i cooldown schodza przy postawieniu sztandaru.
function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player or not BANNERS then
		return false
	end
	return BANNERS.cast(player, "valor")
end
