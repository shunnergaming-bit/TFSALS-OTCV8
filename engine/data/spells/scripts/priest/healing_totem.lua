-- Healing Totem (Seraph, id 2511; do 24.11.2026 "Wellspring") - totem na wskazanej kratce na 20 s: co 2 s leczy
-- sojusznikow w 2 kratkach, nadmiar idzie w Halo z wiekszym limitem (rodzaj priest_wellspring).
-- mana="0" i krotki cooldown w spells.xml: 40 many i 25 s schodza po postawieniu.
local SPELL_ID = 2511

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	local data = {heal = PRIEST.value(player, SPELL_ID, "heal"), cap = PRIEST.value(player, SPELL_ID, "cap")}
	return PRIEST.placeTotem(player, "priest_wellspring", "Healing Totem", 40, 25000, 600, 5, data)
end
