-- Potwor "Ranger Companion" - staly towarzysz Wardena (lib/core/spells_ranger.lua, notes/28-czary-ranger.md).
-- Jeden typ na wszystkie etapy: wyglad (Wolf / Dire Wolf / Great Bear / Spirit Bear), nazwe i zycie
-- ustawia RANGER.updateCompanion. Atak potwora to tylko wyzwalacz - hak RANGER.onDealDamage podmienia
-- jego obrazenia na ugryzienie liczone z broni wlasciciela. Bez expa, lootu i zwlok.

local mType = Game.createMonsterType("Ranger Companion")
local monster = {}
monster.description = "a companion"
monster.experience = 0
monster.outfit = {lookType = 27} -- wilk; etap podmienia wyglad
monster.health = 100
monster.maxHealth = 100
monster.race = "blood"
monster.corpse = 0
monster.speed = 380 -- jak gracz, zeby nadazal (vocations.xml: basespeed 360)
monster.maxSummons = 0
monster.changeTarget = {interval = 4000, chance = 0}
monster.flags = {
	attackable = true,
	challengeable = true,
	targetDistance = 1,
	staticAttackChance = 90,
}
-- Fizyczny cios z bliska (range 1) zamiast "melee": melee zjada armor celu i czesto nic nie zadaje,
-- a wtedy hak nie ma czego podmienic.
monster.attacks = {
	{name = "combat", interval = 1500, chance = 100, type = COMBAT_PHYSICALDAMAGE, range = 1, target = true,
		minDamage = -10, maxDamage = -20, effect = CONST_ME_DRAWBLOOD},
}
monster.defenses = {defense = 15, armor = 15}
monster.elements = {}
monster.immunities = {
	{type = "invisible", condition = true},
	{type = "drunk", condition = true},
	{type = "outfit", condition = true},
}
monster.loot = {}
mType:register(monster)

-- register() pomija pola z wartoscia false - te ustawiamy wprost.
mType:isPushable(false)
mType:isConvinceable(false)
mType:isSummonable(false)
mType:isIllusionable(false)
mType:canPushItems(false)
mType:canPushCreatures(false)
