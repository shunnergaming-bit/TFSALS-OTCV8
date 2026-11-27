-- Deathly Chill (Lich, id 1808) - aura wlaczana i gaszona tymi samymi slowami, bez many: WIAZE 2 dusze
-- (zostaja, ale nie da sie ich wydac, dopoki aura dziala - WITCH.reservedSouls). Co 2 s +1 Frost
-- wrogom w 2 kratkach, a wrogowie z Frost zadaja X% mniej obrazen (WITCH.onTakeDamage).
-- Wlaczenie wymaga 2 dusz. Liczby: WITCH.values[1808].
local SPELL_ID = 1808
-- Dopoki aura trwa, postac nosi efekt runiczny "Glacial Star" (lib/core/runeeffects.lua) - zaklada go
-- system aur (pole runeEffect, lib/core/rune_override.lua), wiec po zgaszeniu wraca wlasny efekt gracza (prosba usera 24.11.2026).
local RUNE_EFFECT = 17

AURAS.register({
	name = "Deathly Chill",
	runeEffect = RUNE_EFFECT,
	tick = 2000,
	mana = 0,
	messageOn = "A deathly chill seeps from you.",
	messageOff = "The deathly chill fades.",
	onStart = function(player)
		player:getPosition():sendMagicEffect(CONST_ME_ICETORNADO)
	end,
	onTick = function(player)
		return WITCH.deathlyChillTick(player)
	end,
})

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WITCH.cast(player, SPELL_ID, variant)
end
