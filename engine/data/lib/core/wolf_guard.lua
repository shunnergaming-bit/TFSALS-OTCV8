-- Straznik przejscia i jego misja na wilki (notes/29-npc-i-spawny.md, prosba usera 24.11.2026).
-- NPC WOLF_GUARD.npcName stoi na 4063, 3139, 5 i nie przepuszcza przez kratki WOLF_GUARD.gate, dopoki
-- gracz nie ukonczy u niego misji: zabicie WOLF_GUARD.required wilkow.
--
-- Czesci: NPC (data/npc/Guard Rurik.xml + npc/scripts/wolf_guard.lua), licznik zabic i blokada kratek
-- (data/scripts/quests/wolf_guard.lua). Stan siedzi w storage gracza.
--
-- DO ZROBIENIA (user: "narazie pomin, zostaw tylko notatke"): druga droga ukonczenia misji -
-- dostarczenie straznikowi listu od innego NPC zamiast zabijania wilkow.

WOLF_GUARD = {
	npcName = "Guard Rurik",
	monster = "wolf",          -- nazwa potwora malymi literami
	required = 33,
	storageState = PlayerStorageKeys.wolfGuardState,
	storageKills = PlayerStorageKeys.wolfGuardKills,
	STATE_ACTIVE = 1,
	STATE_DONE = 2,
	-- kratki, przez ktore straznik nie przepuszcza
	gate = {
		{x = 4063, y = 3140, z = 5},
		{x = 4063, y = 3141, z = 5}, -- dopisana 24.11.2026: user przeszedl tedy miedzy dwiema pozostalymi
		{x = 4063, y = 3142, z = 5},
		-- kratka samego straznika: czwarty rzad mostu zamykalo tylko jego cialo (audyt 12-02)
		{x = 4063, y = 3139, z = 5},
	},
	blockedMessage = "Guard Rurik blocks your way. Talk to him first.",
}

function WOLF_GUARD.state(player)
	return player:getStorageValue(WOLF_GUARD.storageState)
end

function WOLF_GUARD.kills(player)
	return math.max(0, player:getStorageValue(WOLF_GUARD.storageKills))
end

function WOLF_GUARD.isDone(player)
	return WOLF_GUARD.state(player) == WOLF_GUARD.STATE_DONE
end

function WOLF_GUARD.start(player)
	if WOLF_GUARD.state(player) >= WOLF_GUARD.STATE_ACTIVE then
		return false
	end
	player:setStorageValue(WOLF_GUARD.storageState, WOLF_GUARD.STATE_ACTIVE)
	player:setStorageValue(WOLF_GUARD.storageKills, 0)
	return true
end

-- Zabicie potwora: liczy sie tylko w trakcie misji, tylko dziki wilk (nie przywolaniec).
function WOLF_GUARD.onKill(player, target)
	if WOLF_GUARD.state(player) ~= WOLF_GUARD.STATE_ACTIVE then
		return
	end
	local monster = target:getMonster()
	if not monster or monster:getMaster() or monster:getName():lower() ~= WOLF_GUARD.monster then
		return
	end
	local kills = WOLF_GUARD.kills(player)
	if kills >= WOLF_GUARD.required then
		return
	end
	kills = kills + 1
	player:setStorageValue(WOLF_GUARD.storageKills, kills)
	if kills >= WOLF_GUARD.required then
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, string.format("You have slain %d wolves. Report back to %s.", WOLF_GUARD.required, WOLF_GUARD.npcName))
	else
		player:sendTextMessage(MESSAGE_STATUS_SMALL, string.format("Wolves slain: %d/%d.", kills, WOLF_GUARD.required))
	end
end

-- Zdanie raportu u straznika: true, gdy misja wlasnie zostala ukonczona.
function WOLF_GUARD.complete(player)
	if WOLF_GUARD.state(player) ~= WOLF_GUARD.STATE_ACTIVE or WOLF_GUARD.kills(player) < WOLF_GUARD.required then
		return false
	end
	player:setStorageValue(WOLF_GUARD.storageState, WOLF_GUARD.STATE_DONE)
	return true
end

-- Czy gracz moze wejsc na kratke przejscia (konto z dostepem przechodzi zawsze).
function WOLF_GUARD.mayPass(player)
	return WOLF_GUARD.isDone(player) or player:getGroup():getAccess()
end
