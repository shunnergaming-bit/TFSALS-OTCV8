-- Potwory czarow Trickstera (lib/core/spells_shadow.lua, notes/28-czary-shadow.md):
--   "Illusion"     - Mirror Image, iluzje Master of Tricks i kopie Grand Illusion (ida za graczem),
--   "Afterimage"   - powidok z Feint, Blink i Blur (stoi w miejscu, ginie od jednego trafienia),
--   "Shadow Clone" - klon z Shadow Clone (idzie za graczem; bije skrypt, nie potwor).
-- Wyglad (kopia outfitu gracza), nazwe gracza (monster:rename - silnik odsyla stwora widzom) i zycie
-- ustawia SHADOW.spawnIllusion. Same nie atakuja - potwory bija je jak kazde przywolanie gracza.

local function define(name, description, speed)
	local mType = Game.createMonsterType(name)
	local monster = {}
	monster.description = description
	monster.experience = 0
	monster.outfit = {lookType = 128}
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
		targetDistance = 1,
		staticAttackChance = 100,
	}
	monster.attacks = {}
	monster.defenses = {defense = 5, armor = 5}
	monster.elements = {}
	monster.immunities = {
		{type = "paralyze", condition = true},
		{type = "invisible", condition = true},
		{type = "drunk", condition = true},
		{type = "outfit", condition = true},
	}
	monster.loot = {}
	mType:register(monster)

	-- register() pomija pola z wartoscia false - te ustawiamy wprost (jak w totems.lua).
	mType:isHostile(false)
	mType:isPushable(false)
	mType:isConvinceable(false)
	mType:isSummonable(false)
	mType:isIllusionable(false)
	mType:canPushItems(false)
	mType:canPushCreatures(false)
end

define("Illusion", "an illusion", 220)
define("Afterimage", "an afterimage", 0)
define("Shadow Clone", "a shadow clone", 220)
