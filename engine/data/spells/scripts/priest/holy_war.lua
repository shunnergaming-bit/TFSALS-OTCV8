-- Holy War (Zealot, id 2710) - totem-dzwon wojenny na X s: Y% obrazen druzyny przy dzwonie
-- zasila Retribution; pelny licznik = dzwon bije i swiety ogien wybucha przy kazdym sojuszniku
-- obok dzwonu (PRIEST.holyWarToll). mana="0" i krotki cooldown: 70 many i 90 s po postawieniu.
local SPELL_ID = 2710

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	local data = {share = PRIEST.value(player, SPELL_ID, "share")}
	return PRIEST.placeTotem(player, "priest_holy_war", "Holy War", 70, 90000, 800, 11, data)
end
