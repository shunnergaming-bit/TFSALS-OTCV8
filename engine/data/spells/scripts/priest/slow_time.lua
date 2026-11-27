-- Slow Time (Oracle, id 2604) - totem-klepsydra na 6 s: wrogowie w 2 kratkach wolniej; gdy piasek
-- sie skonczy, kazdy wrog obok dostaje obrazenia za kazda sekunde spedzona przy klepsydrze
-- (rodzaj priest_hourglass). mana="0" i krotki cooldown w spells.xml: 30 many i 12 s po postawieniu.
local SPELL_ID = 2604

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	local data = {slow = PRIEST.value(player, SPELL_ID, "slow")}
	return PRIEST.placeTotem(player, "priest_hourglass", "Slow Time", 30, 12000, 600, 5, data)
end
