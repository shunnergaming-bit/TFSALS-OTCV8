-- Potwor "Totem" dla wspolnego systemu totemow (lib/core/totems.lua). Wszystkie rodzaje totemow
-- uzywaja tego jednego typu: nazwe (monster:rename), wyglad (setOutfit) i zycie ustawia
-- TOTEMS.place. Totem stoi w miejscu (speed 0), nie atakuje sam - jego akcje to onTick rodzaju.

local mType = Game.createMonsterType("Totem")
local monster = {}
monster.description = "a totem"
monster.experience = 0
monster.outfit = {lookTypeEx = 1447} -- goblin statue; rodzaj zwykle podmienia wyglad
monster.health = 100
monster.maxHealth = 100
monster.race = "undead"
monster.corpse = 0
monster.speed = 0
monster.maxSummons = 0
monster.changeTarget = {interval = 60000, chance = 0}
monster.flags = {
	attackable = true,
	challengeable = true,
	targetDistance = 1,
	staticAttackChance = 100,
}
monster.attacks = {}
monster.defenses = {defense = 10, armor = 10}
monster.elements = {}
monster.immunities = {
	{type = "paralyze", condition = true},
	{type = "invisible", condition = true},
	{type = "drunk", condition = true},
	{type = "outfit", condition = true},
}
monster.loot = {}
mType:register(monster)

-- register() pomija pola z wartoscia false - te ustawiamy wprost.
mType:isHostile(false)
mType:isPushable(false)
mType:isConvinceable(false)
mType:isSummonable(false)
mType:isIllusionable(false)
mType:canPushItems(false)
mType:canPushCreatures(false)
