-- Straznicy przejsc bez wlasnej misji (notes/29-npc-i-spawny.md). Kazdy wpis: NPC, kratki, ktorych
-- pilnuje, i storage gracza, ktore otwiera przejscie (wartosc >= 1). Blokade kratek rejestruje
-- data/scripts/quests/gate_guards.lua, rozmowe prowadzi npc/scripts/gate_guard.lua.
-- Straznik z misja na wilki (Guard Rurik) ma wlasny plik: lib/core/wolf_guard.lua.
--
-- Guard Hadwin (prosba usera 24.11.2026): user podal tylko pozycje i kratke, BEZ warunku przejscia.
-- Dopoki nic nie ustawia jego storage, nie przechodzi nikt poza kontem z dostepem (od 26.11.2026
-- pilnowane sa wszystkie trzy rzedy mostu; czary przenoszace postac zatrzymuje lib/core/gates.lua). Warunek (misja,
-- przedmiot, poziom) do dopisania, gdy user go poda: wystarczy ustawic storage na 1.

GATE_GUARDS = {
	list = {
		["Guard Hadwin"] = {
			storage = PlayerStorageKeys.gateGuardHadwin,
			-- Most ma trzy rzedy (y 3264-3266). Sama srodkowa kratka nikogo nie zatrzymywala:
			-- dalo sie przejsc dolem (audyt 26.11.2026, znalezisko 12-01 - ten sam blad co
			-- wczesniej u Rurika). 3264 to kratka, na ktorej stoi sam straznik - pilnowana na
			-- wypadek, gdyby go tam nie bylo (przeladowanie NPC, blad skryptu).
			tiles = {
				{x = 4102, y = 3265, z = 5},
				{x = 4102, y = 3266, z = 5},
				{x = 4102, y = 3264, z = 5},
			},
			blockedMessage = "Guard Hadwin blocks your way.",
			closedReply = "This way is closed. No one passes until I am told otherwise.",
			openReply = "You are cleared. Go ahead.",
		},
	},
}

function GATE_GUARDS.mayPass(player, guard)
	return player:getStorageValue(guard.storage) >= 1 or player:getGroup():getAccess()
end

-- Otwiera przejscie graczowi (do wywolania z przyszlej misji).
function GATE_GUARDS.open(player, npcName)
	local guard = GATE_GUARDS.list[npcName]
	if not guard then
		return false
	end
	player:setStorageValue(guard.storage, 1)
	return true
end
