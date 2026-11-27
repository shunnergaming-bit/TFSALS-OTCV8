-- Time Ward (Oracle, id 2602) - aura na siebie za rezerwacje 20% many: czesc kazdego trafienia
-- spada w ratach przez 4 s (PRIEST.onHealthChange / PRIEST.delayDamage). Te same slowa gasza aure.
local SPELL_ID = 2602

AURAS.register({
	name = "Time Ward",
	runeEffect = 83, -- "Chronomancer": fioletowa klepsydra, prosba usera 24.11.2026
	tick = 1000,
	mana = 0,
	messageOn = "Time slows around your wounds.",
	messageOff = "Time Ward fades.",
	onStart = function(player)
		PRIEST.reserve(player, SPELL_ID)
	end,
	onStop = function(player)
		PRIEST.unreserve(player, SPELL_ID)
	end,
})

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return AURAS.toggle(player, "Time Ward")
end
