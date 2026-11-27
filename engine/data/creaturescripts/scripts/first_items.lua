local firstItems = {2050, 2382}

-- Przedmioty startowe trafiaja do postaci dopiero PO wejsciu do gry. onLogin wykonuje sie przed
-- pakietem logowania (0x17) i opisem mapy, wiec pakiety ekwipunku, statystyk i przedmiotu, ktory
-- nie zmiescil sie w ekwipunku i spadl na ziemie, szly do klienta przed nimi - a ten przy pierwszym
-- logowaniu zostawal na "Connecting to game server" (notes/10-pulapki.md, 2026-11-23).
local FIRST_ITEMS_DELAY = 1000 -- ms

-- Znacznik "pierwsze logowanie do dokonczenia" (audyt 26.11.2026, znalezisko 12-05). Wczesniej
-- pierwsze logowanie rozpoznawala sama data ostatniego logowania: gdy gracz rozlaczyl sie przed
-- uplywem opoznienia, wydanie nie nastepowalo, a przy nastepnym logowaniu data byla juz ustawiona -
-- postac zostawala bez przedmiotow na stale. 0 = do wydania, 1 = wydane. Stare postacie maja -1
-- (brak wpisu) i nie sa ruszane. Zapis storage nie wysyla pakietu, wiec moze isc w onLogin.
local PENDING = PlayerStorageKeys.firstLoginPending

local function giveFirstItems(playerId)
	local player = Player(playerId)
	if not player or player:getStorageValue(PENDING) ~= 0 then
		return
	end
	-- znacznik przed przedmiotami: blad w polowie nie moze wydawac ich przy kazdym logowaniu
	player:setStorageValue(PENDING, 1)
	for i = 1, #firstItems do
		player:addItem(firstItems[i], 1)
	end
	player:addItem(player:getSex() == 0 and 2651 or 2650, 1)
	local bag = player:addItem(ITEM_BAG, 1)
	if bag then
		bag:addItem(2674, 1)
	else
		player:addItem(2674, 1)
	end
end

function onLogin(player)
	if player:getLastLoginSaved() == 0 and player:getStorageValue(PENDING) == -1 then
		player:setStorageValue(PENDING, 0)
	end
	if player:getStorageValue(PENDING) == 0 then
		addEvent(giveFirstItems, FIRST_ITEMS_DELAY, player:getId())
	end
	return true
end
