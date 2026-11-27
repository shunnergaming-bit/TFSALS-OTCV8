-- Martyrdom (Zealot, id 2705) - poswieca 15% obecnego zycia: kazdy czlonek druzyny w 4 kratkach
-- (bez rzucajacego) dostaje leczenie rowne procentowi poswieconego zycia. Poswiecone zycie
-- zasila Retribution x1.5. Bez Halo - nadmiar leczenia przepada (Halo to mechanika Seraphia).
local SPELL_ID = 2705

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	local given = PRIEST.sacrifice(player, PRIEST.martyrdom.sacrificePercent)
	if given <= 0 then
		player:sendCancelMessage("You have no life left to give.")
		return false
	end
	local amount = given * PRIEST.value(player, SPELL_ID, "heal") / 100
	for _, ally in ipairs(PRIEST.alliesAround(player, PRIEST.martyrdom.range)) do
		if ally:getId() ~= player:getId() then
			PRIEST.heal(player, ally, amount, 0)
		end
	end
	PRIEST.tellRetribution(player)
	return true
end
