-- Wspolne haki czarow profesji (lib/core/profession_spells.lua, notes/28-czary-profesji.md):
-- obrazenia zadane i otrzymane, zabicia, smierc, logowanie i wylogowanie. Moduly profesji
-- nie pisza wlasnych hakow logowania - rejestruja sie w PROFESSION_SPELLS.
-- Hak obrazen siedzi na graczach (tu, przy logowaniu) i na kazdym potworze
-- (Monster:onSpawn w data/events/scripts/monster.lua).

local damage = CreatureEvent("ProfessionSpellsDamage")

function damage.onHealthChange(creature, attacker, primaryDamage, primaryType, secondaryDamage, secondaryType, origin)
	if not PROFESSION_SPELLS then
		return primaryDamage, primaryType, secondaryDamage, secondaryType
	end
	return PROFESSION_SPELLS.onHealthChange(creature, attacker, primaryDamage, primaryType, secondaryDamage, secondaryType, origin)
end

damage:register()

local kill = CreatureEvent("ProfessionSpellsKill")

function kill.onKill(creature, target)
	if PROFESSION_SPELLS then
		PROFESSION_SPELLS.onKill(creature, target)
	end
	return true
end

kill:register()

local death = CreatureEvent("ProfessionSpellsDeath")

function death.onDeath(creature)
	local player = creature:getPlayer()
	if player and PROFESSION_SPELLS then
		PROFESSION_SPELLS.onDeath(player)
	end
	return true
end

death:register()

local login = CreatureEvent("ProfessionSpellsLogin")

function login.onLogin(player)
	player:registerEvent("ProfessionSpellsDamage")
	player:registerEvent("ProfessionSpellsKill")
	player:registerEvent("ProfessionSpellsDeath")
	if PROFESSION_SPELLS then
		-- id gracza jest staly miedzy sesjami - stan z poprzedniej sesji nie moze przetrwac
		PROFESSION_SPELLS.onLogin(player)
	end
	return true
end

login:register()

local logout = CreatureEvent("ProfessionSpellsLogout")

function logout.onLogout(player)
	if PROFESSION_SPELLS then
		PROFESSION_SPELLS.forget(player:getId())
	end
	return true
end

logout:register()
