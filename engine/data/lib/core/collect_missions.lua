-- Misje "przynies N sztuk przedmiotu" (notes/29-npc-i-spawny.md). Kazdy NPC ma LISTE misji w kolejnosci:
-- nastepna jest dostepna dopiero po ukonczeniu poprzedniej. Wpis misji: przedmiot, ile, storage stanu
-- i licznika, teksty. Rozmowe prowadzi npc/scripts/collect_mission.lua (konfiguracja po nazwie
-- NPC), wiec kolejna taka misja to wpis tutaj + plik NPC ze script="collect_mission.lua".
--
-- Przedmioty mozna oddawac partiami: licznik rosnie w storage, misja konczy sie po oddaniu wszystkich.
-- NAGRODA: user jej nie podal - pole reward jest puste (nil), funkcja nagrody nic wtedy nie daje.

COLLECT_MISSIONS = {
	STATE_ACTIVE = 1,
	STATE_DONE = 2,
	list = {
		-- prosba usera 24.11.2026: "npc ktory ma misje na zebranie 120 moon flower"
		["Herbalist Selene"] = {
		{
			itemId = 2741,              -- "moon flower" (items.xml)
			itemName = "moon flowers",
			required = 120,
			storageState = PlayerStorageKeys.collectMoonFlowerState,
			storageCount = PlayerStorageKeys.collectMoonFlowerCount,
			keyword = "flowers",
			offer = "The moon flowers only open at night and I can no longer go out to pick them. Bring me %d moon flowers. Will you help me? {yes} or {no}",
			accepted = "Thank you. Bring them whenever you have some - I will keep count. Just say {flowers}.",
			declined = "A pity. The offer stands if you change your mind.",
			progress = "You have brought me %d of %d moon flowers so far. Come back when you have more.",
			handedIn = "Lovely, %d more. That makes %d of %d.",
			completed = "That is the last of them - %d moon flowers. You have my thanks.",
			done = "You have already brought me all the moon flowers I needed. Thank you again.",
			reward = nil,
		},
		-- prosba usera 25.11.2026: "some leaves (2244) jako druga misja", potrzebne 50
		{
			itemId = 2244,              -- "some leaves" (items.xml)
			itemName = "leaves",
			required = 50,
			storageState = PlayerStorageKeys.collectLeavesState,
			storageCount = PlayerStorageKeys.collectLeavesCount,
			keyword = "leaves",
			offer = "The flowers were perfect. Now I need leaves to dry for my teas. Bring me %d bundles of leaves. Will you help me again? {yes} or {no}",
			accepted = "Wonderful. Bring them whenever you have some - just say {leaves}.",
			declined = "As you wish. Ask me again if you change your mind.",
			progress = "You have brought me %d of %d bundles of leaves so far. Come back when you have more.",
			handedIn = "Good, %d more. That makes %d of %d.",
			completed = "That is all %d of them. My shelves are full again - thank you.",
			done = "You have brought me everything I asked for. Thank you again.",
			reward = nil,
		},
		},
	},
}

-- Misja, ktora NPC teraz prowadzi z graczem: pierwsza nieukonczona z jego listy. Gdy wszystkie sa
-- ukonczone, zwraca ostatnia (NPC mowi wtedy jej tekst "done"). nil, gdy NPC nie ma misji.
function COLLECT_MISSIONS.current(player, npcName)
	local missions = COLLECT_MISSIONS.list[npcName]
	if not missions or #missions == 0 then
		return nil
	end
	for _, mission in ipairs(missions) do
		if player:getStorageValue(mission.storageState) ~= COLLECT_MISSIONS.STATE_DONE then
			return mission
		end
	end
	return missions[#missions]
end

function COLLECT_MISSIONS.state(player, mission)
	return player:getStorageValue(mission.storageState)
end

function COLLECT_MISSIONS.delivered(player, mission)
	return math.max(0, player:getStorageValue(mission.storageCount))
end

function COLLECT_MISSIONS.start(player, mission)
	if COLLECT_MISSIONS.state(player, mission) >= COLLECT_MISSIONS.STATE_ACTIVE then
		return false
	end
	player:setStorageValue(mission.storageState, COLLECT_MISSIONS.STATE_ACTIVE)
	player:setStorageValue(mission.storageCount, 0)
	return true
end

-- Oddaje tyle sztuk, ile gracz ma (najwyzej tyle, ile brakuje). Zwraca (oddane teraz, razem, czy ukonczono).
function COLLECT_MISSIONS.handIn(player, mission)
	if COLLECT_MISSIONS.state(player, mission) ~= COLLECT_MISSIONS.STATE_ACTIVE then
		return 0, COLLECT_MISSIONS.delivered(player, mission), false
	end
	local total = COLLECT_MISSIONS.delivered(player, mission)
	local amount = math.min(mission.required - total, player:getItemCount(mission.itemId))
	if amount > 0 and player:removeItem(mission.itemId, amount) then
		total = total + amount
		player:setStorageValue(mission.storageCount, total)
	else
		amount = 0
	end
	local finished = total >= mission.required
	if finished then
		player:setStorageValue(mission.storageState, COLLECT_MISSIONS.STATE_DONE)
		if mission.reward then
			mission.reward(player)
		end
	end
	return amount, total, finished
end
