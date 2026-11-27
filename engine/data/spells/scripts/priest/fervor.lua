-- Fervor (Zealot, id 2702) - aura na siebie za rezerwacje 20% many: czesc otrzymanych obrazen
-- trafia do Retribution zamiast w zycie (PRIEST.onHealthChange). Te same slowa gasza aure.
local SPELL_ID = 2702

AURAS.register({
	name = "Fervor",
	runeEffect = 69, -- "Aegis Dome", prosba usera 24.11.2026
	tick = 1000,
	mana = 0,
	messageOn = "Your faith burns: pain feeds your Retribution.",
	messageOff = "Your fervor cools.",
	onStart = function(player)
		PRIEST.reserve(player, SPELL_ID)
		PRIEST.tellRetribution(player)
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
	return AURAS.toggle(player, "Fervor")
end
