-- Bone Armor (Necromancer, id 1602) - aura wlaczana i gaszona tymi samymi slowami, placona ZWLOKAMI
-- zamiast many: co 3 s zjada zwloki w 4 kratkach i dokleja warstwe kosci (do 3, kazda pochlania
-- X% maks. zycia). Bez zwlok tick nic nie robi, aura sie nie gasi; warstwy zostaja po zgaszeniu,
-- dopoki nie pekna. Liczby: WITCH.values[1602] (lib/core/spells_witch.lua).
local SPELL_ID = 1602

AURAS.register({
	name = "Bone Armor",
	runeEffect = 29, -- "Wraithfire" (lib/core/runeeffects.lua), prosba usera 24.11.2026
	tick = 3000,
	mana = 0,
	messageOn = "Bones gather around you.",
	messageOff = "Your Bone Armor stops gathering bones.",
	onStart = function(player)
		player:getPosition():sendMagicEffect(CONST_ME_BLOCKHIT)
	end,
	onTick = function(player)
		return WITCH.boneArmorTick(player)
	end,
})

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WITCH.cast(player, SPELL_ID, variant)
end
