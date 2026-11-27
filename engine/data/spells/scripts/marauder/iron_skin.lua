-- Iron Skin (Juggernaut, id 102) - aura wlaczana i gaszona tymi samymi slowami, za rezerwacje 15%
-- many: armor liczy sie jak wiekszy o X% (MARAUDER.damageFactor, tylko melee i dystans - tam,
-- gdzie armor dziala). Liczby: MARAUDER.values[102], rezerwacja: MARAUDER.reservations[102].
local SPELL_ID = 102

AURAS.register({
	name = "Iron Skin",
	runeEffect = 14, -- "Tidal Ripples" (lib/core/runeeffects.lua); 66 przeszlo na Mountain Stance, prosba usera 24.11.2026
	tick = 1000,
	mana = 0,
	messageOn = "Your skin hardens into iron.",
	messageOff = "Your skin softens.",
	onStart = function(player)
		MARAUDER.reserve(player, SPELL_ID)
		player:getPosition():sendMagicEffect(CONST_ME_BLOCKHIT)
	end,
	onStop = function(player)
		MARAUDER.unreserve(player, SPELL_ID)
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
	return AURAS.toggle(player, "Iron Skin")
end
