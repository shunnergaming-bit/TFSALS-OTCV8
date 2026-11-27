-- Mountain Stance (Titan, id 408) - aura: +2 Masy, -25% szybkosci, co sekunde odpycha sasiadow; rezerwacja 20% many.
-- Logika i liczby: WARRIOR w lib/core/spells_warrior.lua (WARRIOR.values[408]), notes/28-czary-warrior.md.
AURAS.register({
	name = "Mountain Stance",
	runeEffect = 66, -- "Earthshatter", przeniesiony z Iron Skin, prosba usera 24.11.2026
	tick = 1000,
	mana = 0,
	messageOn = "You plant yourself like a mountain.",
	messageOff = "You leave your mountain stance.",
	onStart = function(player)
		WARRIOR.stanceStart(player)
	end,
	onStop = function(player)
		WARRIOR.stanceStop(player)
	end,
	onTick = function(player)
		return WARRIOR.stanceTick(player)
	end,
})

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return AURAS.toggle(player, "Mountain Stance")
end
