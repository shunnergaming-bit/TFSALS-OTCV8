-- Burning Saint (Zealot, id 2712, ostateczny) - poswieca 30% obecnego zycia i leczy kazdego
-- czlonka druzyny w 5 kratkach o dwukrotnosc tej ilosci; potem przez X s Retribution rosnie
-- podwojnie i bez limitu, a na koniec wybucha w 7x7 (PRIEST.startSaint).
function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	local config = PRIEST.burningSaint
	local given = PRIEST.sacrifice(player, config.sacrificePercent)
	if given <= 0 then
		player:sendCancelMessage("You have no life left to give.")
		return false
	end
	for _, ally in ipairs(PRIEST.alliesAround(player, config.range)) do
		if ally:getId() ~= player:getId() then
			PRIEST.heal(player, ally, given * config.healRate / 100, 0, {noSplash = true})
		end
	end
	PRIEST.startSaint(player)
	PRIEST.tellRetribution(player)
	return true
end
