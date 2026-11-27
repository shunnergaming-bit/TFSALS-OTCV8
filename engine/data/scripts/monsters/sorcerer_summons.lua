-- Przywolania Sorcerera (lib/core/spells_sorcerer.lua, notes/28-czary-sorcerer.md): golemy
-- Elementalisty, impy i demon Infernalista. Jeden typ na rodzaj - nazwe (monster:rename), wyglad
-- (setOutfit) i zycie (od maks. zycia gracza) ustawia SORCERER.summon. Potwory nie maja wlasnych
-- atakow: chodza za graczem i za jego celem, a bija skryptem (SORCERER.pulse), zeby ciosy golemow
-- zostawialy Rezonans i skalowaly sie z rozdzka gracza. Nazwy typow sa wlasne ("Sorcery ..."),
-- bo Stone Golem i Demon to zwykle potwory Tibii.

local function define(name, description, lookType, speed, targetDistance)
	local mType = Game.createMonsterType(name)
	local monster = {}
	monster.description = description
	monster.experience = 0
	monster.outfit = {lookType = lookType}
	monster.health = 100
	monster.maxHealth = 100
	monster.race = "undead"
	monster.corpse = 0
	monster.speed = speed
	monster.maxSummons = 0
	monster.changeTarget = {interval = 60000, chance = 0}
	monster.flags = {
		attackable = true,
		challengeable = true,
		targetDistance = targetDistance,
		staticAttackChance = 90,
	}
	monster.attacks = {}
	monster.defenses = {defense = 10, armor = 10}
	monster.elements = {}
	monster.immunities = {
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
end

define("Sorcery Golem", "a golem", 491, 320, 1)
define("Sorcery Imp", "an imp", 40, 340, 3)
define("Sorcery Demon", "a demon", 35, 320, 1)
