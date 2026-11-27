-- Blessing (Seraph, id 2502) - aura obszarowa za rezerwacje 15% many: dziala na rzucajacego i
-- sojusznikow z druzyny w 1 kratce od niego (do 24.11.2026 byla aura na jeden klikniety cel - zmiana
-- na prosbe usera). Poblogoslawiony dostaje wiecej leczenia, kazdy nadmiar leczenia (tez mikstury
-- i leczenie od innych) idzie w Halo, a jego Halo nie gasnie. Te same slowa gasza aure.
-- Logika: PRIEST.blessingStart / blessingTick / blessingStop (lib/core/spells_priest.lua).
AURAS.register({
	name = "Blessing",
	tick = 1000,
	mana = 0,
	runeEffect = PRIEST.blessingRuneEffect, -- prosba usera 24.11.2026
	messageOn = "Your blessing surrounds you.",
	messageOff = "Your Blessing fades.",
	onStart = function(player)
		PRIEST.blessingStart(player)
	end,
	onStop = function(player)
		PRIEST.blessingStop(player)
	end,
	onTick = function(player)
		return PRIEST.blessingTick(player)
	end,
})

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return AURAS.toggle(player, "Blessing")
end
