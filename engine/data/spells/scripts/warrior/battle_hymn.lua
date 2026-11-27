-- Battle Hymn (Warbringer, id 508) - aura: co X s 1 Jade i wzmocnienie, +2 maks. Jade; rezerwacja 20% many.
-- Logika i liczby: WARRIOR w lib/core/spells_warrior.lua (WARRIOR.values[508]), notes/28-czary-warrior.md.
AURAS.register({
	name = "Battle Hymn",
	runeEffect = 10, -- "Inferno Vortex", prosba usera 24.11.2026
	tick = 1000,
	mana = 0,
	messageOn = "You begin to hum a war hymn.",
	messageOff = "Your war hymn falls silent.",
	onStart = function(player)
		WARRIOR.hymnStart(player)
	end,
	onStop = function(player)
		WARRIOR.hymnStop(player)
	end,
	onTick = function(player)
		return WARRIOR.hymnTick(player)
	end,
})

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return AURAS.toggle(player, "Battle Hymn")
end
