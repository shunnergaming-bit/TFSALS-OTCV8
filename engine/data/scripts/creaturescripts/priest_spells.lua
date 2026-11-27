-- Hak czarow Priesta (lib/core/spells_priest.lua, notes/28-czary-priest.md): Halo, Foresight,
-- Time Ward, Fervor i Retribution na kazdym trafieniu, Blessing na kazdym leczeniu.
-- Silnik wola onHealthChange dopiero po mana shieldzie i energy shieldzie.

local hook = CreatureEvent("PriestHealthChange")

function hook.onHealthChange(creature, attacker, primaryDamage, primaryType, secondaryDamage, secondaryType, origin)
	if not PRIEST then
		return primaryDamage, primaryType, secondaryDamage, secondaryType
	end
	return PRIEST.onHealthChange(creature, attacker, primaryDamage, primaryType, secondaryDamage, secondaryType, origin)
end

hook:register()

-- Dusza (Resurrection): silnik wola onPrepareDeath, gdy cios po wszystkich hakach zycia zabija;
-- false wstrzymuje smierc (lib/core/spells_priest.lua, PRIEST.onPrepareDeath).
local prepare = CreatureEvent("PriestSoulPrepareDeath")

function prepare.onPrepareDeath(creature, killer)
	local player = creature:getPlayer()
	if not player or not PRIEST or not PRIEST.onPrepareDeath then
		return true
	end
	return PRIEST.onPrepareDeath(player, killer)
end

prepare:register()

local login = CreatureEvent("PriestSpellsLogin")

function login.onLogin(player)
	player:registerEvent("PriestHealthChange")
	player:registerEvent("PriestSoulPrepareDeath")
	if PRIEST then
		-- id gracza jest staly miedzy sesjami - stan z poprzedniej sesji nie moze przetrwac
		PRIEST.forget(player:getId())
	end
	return true
end

login:register()

local logout = CreatureEvent("PriestSpellsLogout")

function logout.onLogout(player)
	if PRIEST then
		PRIEST.forget(player:getId())
	end
	return true
end

logout:register()
