-- Blood Rage (Berserker, id 302) - aura wlaczana i gaszona tymi samymi slowami, placona ZYCIEM
-- (0,5% maks. zycia na sekunde) zamiast many: +X% szybkosci ataku i 1 Rage na sekunde. Gasnie,
-- gdy zycie spadnie ponizej 20%. Liczby: MARAUDER.values[302], MARAUDER.bloodRage.
AURAS.register({
	name = "Blood Rage",
	runeEffect = 98, -- "Blood Rage": runa narysowana dla tego czaru, prosba usera 24.11.2026
	tick = 1000,
	mana = 0,
	messageOn = "Blood Rage! Your blood boils.",
	messageOff = "Your Blood Rage subsides.",
	onStart = function(player)
		MARAUDER.bloodRageStart(player)
		player:getPosition():sendMagicEffect(CONST_ME_DRAWBLOOD)
	end,
	onStop = function(player)
		MARAUDER.bloodRageStop(player)
	end,
	onTick = function(player)
		return MARAUDER.bloodRageTick(player)
	end,
})

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return AURAS.toggle(player, "Blood Rage")
end
