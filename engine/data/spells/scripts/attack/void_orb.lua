-- Void Orb Spell - czar testowy, dostepny dla wszystkich (prosba usera 23.11.2026).
-- "void orb" wlacza i gasi kule Pustki. Cale dzialanie: lib/core/void_orb.lua (wspolne z Void Gaze).
local AURA = "Void Orb Spell"

VOID_ORB.register({
	name = AURA,
	percent = 50,
	messageOn = "A void orb opens above you.",
	messageOff = "The void orb collapses.",
})

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return AURAS.toggle(player, AURA)
end
