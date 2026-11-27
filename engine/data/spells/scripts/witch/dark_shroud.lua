-- Dark Shroud (Occultist, id 1702) - aura wlaczana i gaszona tymi samymi slowami, za rezerwacje 15%
-- maks. many: kazdy wrog, ktory zrani Occultista, dostaje klatwe Frailty (zadaje mu X% mniej
-- obrazen, rosnie z Doom, nie zajmuje miejsca na hex). Hak: WITCH.onTakeDamage. Liczby: WITCH.values[1702].
local SPELL_ID = 1702

AURAS.register({
	name = "Dark Shroud",
	runeEffect = 90, -- "Arcana Deck" (lib/core/runeeffects.lua), prosba usera 24.11.2026
	tick = 1000,
	mana = 0,
	messageOn = "Shadows shroud you.",
	messageOff = "The shadows around you fade.",
	onStart = function(player)
		PROFESSION_SPELLS.reserveMana(player, SPELL_ID, WITCH.darkShroudReserve)
		player:getPosition():sendMagicEffect(CONST_ME_PURPLEENERGY)
	end,
	onStop = function(player)
		PROFESSION_SPELLS.releaseMana(player, SPELL_ID)
	end,
	onTick = function(player)
		return true
	end,
})

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WITCH.cast(player, SPELL_ID, variant)
end
