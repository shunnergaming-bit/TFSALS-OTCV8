-- Slugi Necromancera (lib/core/spells_witch.lua, notes/28-czary-witch.md):
--   "Risen Skeleton" - Raise Skeleton, Army of the Dead, Restless Dead, Lord of the Dead (wrecz),
--   "Skeletal Mage"  - Skeletal Mage (trzyma dystans, pocisk smierci),
--   "Risen Zombie"   - Raise Zombie (wyglad ze zwlok potwora ustawia WITCH.spawnMinion),
--   "Grave Crawler"  - pelzacz z totemu Desecrate (wybucha przy wrogu).
-- Same nie atakuja: cios to skrypt (WITCH.minionAct, obrazenia z broni wlasciciela), zycie i czas
-- zycia ustawia WITCH.spawnMinion. Bez expa, lootu i zwlok.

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
	monster.defenses = {defense = 5, armor = 5}
	monster.elements = {}
	monster.immunities = {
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

define("Risen Skeleton", "a risen skeleton", 298, 240, 1)  -- wyglad: skeleton warrior
define("Skeletal Mage", "a skeletal mage", 99, 220, 4)     -- wyglad: lich (szata i czaszka)
define("Risen Zombie", "a risen zombie", 311, 200, 1)      -- wyglad: zombie (podmieniany ze zwlok)
define("Grave Crawler", "a grave crawler", 18, 300, 1)     -- wyglad: ghoul
