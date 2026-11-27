-- Zlom i loot na ziemi (tfs1098).
--
-- Loot potworow nie laduje w zwlokach, tylko na ziemi wokol nich (jak w Path of Exile;
-- klient rysuje nad nim etykiety - modules/game_lootlabels). Kazdy taki przedmiot ma
-- czas na podniesienie (SCRAP.pickupTime). Gdy minie, przedmiot nie znika bez sladu:
-- zamienia sie w zlom dla zabojcy (wlasciciela lootu). Zlom powstaje tez z recznego
-- rozwalenia przedmiotu (menu w kliencie -> extended opcode SCRAP.opcode).
--
-- Saldo zlomu siedzi w storage gracza (PlayerStorageKeys.scrap). Klient dostaje je
-- razem z tabela rzadkosci (kolory etykiet) i wartosci w jednym JSON-ie.
--
-- Handler opcode:  data/creaturescripts/scripts/extended_opcode.lua
-- Zrzut lootu:     data/scripts/eventcallbacks/monster/default_onDropLoot.lua
-- Podniesienie:    data/scripts/eventcallbacks/player/scrap_onItemMoved.lua
-- Komendy:         data/scripts/talkactions/scrap.lua

SCRAP = {
	opcode = 63,
	storage = PlayerStorageKeys.scrap,

	-- false = loot wraca do zwlok jak w czystym TFS (etykiety nie maja wtedy czego pokazywac)
	groundLoot = true,
	-- sekundy na podniesienie lootu z ziemi; po tym czasie zamienia sie w zlom
	pickupTime = 90,
	-- sekundy, przez ktore leza zwloki potwora (SCRAP.setCorpseLifetime); potem znikaja,
	-- bez etapow gnicia. Decyzja usera 21.11.2026: tyle samo, co pickupTime.
	-- 0 = czasy i etapy z items.xml, jak w czystym TFS
	corpseTime = 90,
	-- promien (w kratkach) rozrzucania lootu wokol zwlok
	spreadRadius = 2,
	-- tyle przedmiotow lootu miesci sie na jednej kratce, zanim szukamy nastepnej
	maxItemsPerTile = 3,
	-- z ilu kratek da sie podniesc przedmiot kliknieciem w etykiete, bez podchodzenia
	pickupRange = 4,

	-- Wpis w logu serwera przy kazdym przyznaniu zlomu (kto, ile, za co). Zlom potrafi
	-- przyjsc "znikad" - z recznego rozwalenia przedmiotu albo z lootu, ktory wygasl
	-- na ziemi - a bez tego nie da sie ustalic, ktora sciezka zadzialala.
	logGrants = true,

	-- zlom za jedna sztuke przedmiotu bez wpisu w SCRAP.values (dla stackowalnych razy ilosc)
	defaultValue = 1,
	-- zlom za 1 gp z monet, ktore wygasly na ziemi. Monety z lootu ida od razu do banku
	-- zabojcy, wiec dotyczy to tylko lootu bez wlasciciela (0 = po prostu przepadaja).
	moneyValue = 0,

	-- Wyroznienie typu przedmiotu na etykiecie. Rzadkosc (magic, rare, legendary...)
	-- jest teraz wlasnoscia pojedynczej sztuki i idzie do klienta osobno
	-- (data/lib/core/rarity.lua, opcode 65) - tutaj zostaja tylko monety, ktore
	-- rzadkosci nie maja, a i tak chcemy je odroznic kolorem.
	tiers = {
		[2148] = "currency", -- gold coin
		[2152] = "currency", -- platinum coin
		[2160] = "currency", -- crystal coin
	},

	-- Zlom za jedna sztuke przedmiotu. Brak wpisu = SCRAP.defaultValue.
	values = {
		[2400] = 250, -- magic sword
		[2195] = 60, -- boots of haste
		[2173] = 40, -- amulet of loss
	},

	-- Monety (ich zlom liczy sie z nominalu * moneyValue, nie z defaultValue).
	moneyIds = {2148, 2152, 2160},

	-- Przedmioty, ktore GM sypie komenda /loot (do testow etykiet i wygasania).
	testLoot = {2148, 2152, 2160, 2376, 2398, 2467, 2400, 7620, 7618, 2195, 2173, 2666, 2789},
}

local function itemCount(item)
	if ItemType(item:getId()):isStackable() then
		return math.max(1, item:getCount())
	end
	return 1
end

function SCRAP.getTier(itemId)
	return SCRAP.tiers[itemId] or "common"
end

-- Ile zlomu daje przedmiot. Kontener liczy sie razem z zawartoscia.
function SCRAP.getItemValue(item)
	local itemId = item:getId()
	local itemType = ItemType(itemId)
	local count = itemCount(item)
	local value

	if SCRAP.values[itemId] then
		value = SCRAP.values[itemId] * count
	elseif itemType:getWorth() > 0 then
		value = itemType:getWorth() * count * SCRAP.moneyValue
	elseif not itemType:isPickupable() then
		value = 0
	else
		value = SCRAP.defaultValue * count
	end

	if item:isContainer() then
		for _, child in ipairs(item:getItems()) do
			value = value + SCRAP.getItemValue(child)
		end
	end
	return math.floor(value)
end

-- "3 gold coins" / "a sword" - do komunikatow.
function SCRAP.describeItem(item)
	local count = itemCount(item)
	if count > 1 then
		return string.format("%d %s", count, item:getPluralName())
	end
	local article = item:getArticle()
	if article and article ~= "" then
		return article .. " " .. item:getName()
	end
	return item:getName()
end

-- Saldo zlomu gracza -------------------------------------------------------

function Player.getScrap(self)
	return math.max(0, self:getStorageValue(SCRAP.storage))
end

-- Storage gracza to int32. Powyzej 2147483647 binding tylko loguje przekroczenie
-- i rzutuje dalej, a ujemny wynik getScrap pokazuje jako zero - cale saldo znika.
-- Sufit z zapasem; kazda sciezka naliczania przycina do niego.
SCRAP.maxBalance = 2000000000

function Player.setScrap(self, amount)
	self:setStorageValue(SCRAP.storage, math.min(SCRAP.maxBalance, math.max(0, math.floor(amount))))
	self:sendScrapState()
end

-- Zwraca, ile faktycznie doszlo (mniej niz amount, gdy saldo dobilo do sufitu).
function Player.addScrap(self, amount)
	amount = math.floor(amount)
	if amount == 0 then
		return 0
	end
	local balance = self:getScrap()
	local target = math.min(SCRAP.maxBalance, math.max(0, balance + amount))
	self:setScrap(target)
	return target - balance
end

-- Wlasciciel lootu wylogowal sie przed uplywem czasu: zlom dopisujemy mu wprost do
-- zapisanego storage. Player(guid) widzi tylko graczy w grze, wiec bez tego loot
-- znikal, a obiecany zlom przepadal.
function SCRAP.addOffline(guid, amount)
	amount = math.floor(amount)
	if amount <= 0 or guid <= 0 then
		return false
	end
	return db.query(string.format(
		"INSERT INTO `player_storage` (`player_id`, `key`, `value`) VALUES (%d, %d, %d) "
		.. "ON DUPLICATE KEY UPDATE `value` = LEAST(%d, GREATEST(`value`, 0) + %d)",
		guid, SCRAP.storage, math.min(amount, SCRAP.maxBalance), SCRAP.maxBalance, amount)) ~= false
end

-- Stan dla klienta. withConfig = true dolacza tabele rzadkosci i wartosci (raz, przy logowaniu).
-- Klucze JSON musza byc stringami, stad tostring(itemId).
function Player.sendScrapState(self, withConfig)
	local state = {balance = self:getScrap(), bank = self:getBankBalance()}
	if withConfig then
		local tiers, values = {}, {}
		for itemId, tier in pairs(SCRAP.tiers) do
			tiers[tostring(itemId)] = tier
		end
		-- Stale unikaty znamy po typie juz przy logowaniu. Bez tego klient najpierw
		-- rysuje biale Common i zmienia kolor dopiero po odpowiedzi opcode 65.
		for itemId in pairs(RARITY.uniques) do
			tiers[tostring(itemId)] = RARITY.tierData(RARITY.UNIQUE).key
		end
		for itemId, value in pairs(SCRAP.values) do
			values[tostring(itemId)] = value
		end
		-- monety: klient nie zna ich nominalu, wiec dostaje gotowa wartosc (0 = bez dopisku)
		for _, itemId in ipairs(SCRAP.moneyIds) do
			if not SCRAP.values[itemId] then
				values[tostring(itemId)] = ItemType(itemId):getWorth() * SCRAP.moneyValue
			end
		end
		state.tiers = tiers
		state.values = values
		state.defaultValue = SCRAP.defaultValue
		state.pickupTime = SCRAP.pickupTime
		state.pickupRange = SCRAP.pickupRange
	end
	self:sendExtendedOpcode(SCRAP.opcode, json.encode(state))
end

-- Kazda zmiana konta bankowego (NPC, loot, przelew) ma trafic do klienta - wskaznik
-- w gornym pasku. Owijamy metode z C++; gracz poza gra nie ma protokolu, wiec bez szkody.
--
-- Oryginal z C++ zapamietujemy RAZ, w polu, ktore przezywa /reload global. Zwykle
-- "local setBankBalance = Player.setBankBalance" lapalo po reloadzie poprzednia
-- owijke, wiec kazde przeladowanie dokladalo warstwe i kolejny pakiet stanu.
Player.nativeSetBankBalance = Player.nativeSetBankBalance or Player.setBankBalance
function Player.setBankBalance(self, amount)
	local result = Player.nativeSetBankBalance(self, amount)
	self:sendScrapState()
	return result
end

-- Podniesienie przedmiotu z ziemi kliknieciem w etykiete: bez podchodzenia (do
-- SCRAP.pickupRange kratek) i niezaleznie od tego, co lezy na wierzchu kratki. Natywny
-- ruch przedmiotu (Game::playerMoveItem, STACKPOS_MOVE) bierze zawsze wierzchni przedmiot,
-- stad "Sorry, not possible" przy klikaniu w etykiete spodniego. Zwraca true albo (false, powod).
local function canAccessItem(player, item)
	-- Natywny ruch przedmiotu (Game::playerMoveItem) odrzuca sztuki z unique id - tak
	-- sa chronione przedmioty wstawione w mape. item:remove() i item:moveTo() to API
	-- skryptowe bez tej kontroli, wiec pilnujemy jej tutaj. Sprawdzamy sam ATRYBUT:
	-- getUniqueId() zwraca tez tymczasowy identyfikator srodowiska skryptu.
	if item:hasAttribute(ITEM_ATTRIBUTE_UNIQUEID) then
		return false, "You cannot take this item."
	end
	if item:getTopParent() == player then
		return true
	end
	local tile = item:getTile()
	local house = tile and tile:getHouse()
	if house and not house:isInvited(player) then
		return false, "You are not invited to this house."
	end
	local position = item:getPosition()
	if not player:getPosition():isSightClear(position, true) then
		return false, "You cannot reach it."
	end
	return true
end

function Player.pickupLoot(self, item)
	local allowed, reason = canAccessItem(self, item)
	if not allowed then
		return false, reason
	end
	local itemType = ItemType(item:getId())
	if not itemType:isPickupable() or not itemType:isMovable() then
		return false, "You cannot pick this up."
	end

	local position = item:getPosition()
	local myPosition = self:getPosition()
	if position.z ~= myPosition.z
		or math.max(math.abs(position.x - myPosition.x), math.abs(position.y - myPosition.y)) > SCRAP.pickupRange then
		return false, "It is too far away."
	end
	if not myPosition:isSightClear(position, true) then
		return false, "You cannot reach it."
	end
	-- Widocznosc nie wystarcza: przez zamkniety plot widac, ale nie da sie przejsc.
	-- Musi istniec krotka sciezka pieszo do przedmiotu albo kratki obok niego.
	local path = self:getPathTo(position, 0, 1, true, true, SCRAP.pickupRange + 2)
	if not path or #path > SCRAP.pickupRange * 2 then
		return false, "You cannot reach it."
	end

	-- Plecak nie jest juz warunkiem podniesienia: przedmiot z wolnym slotem sprzetu
	-- zaklada sie bez niego. Zostaje tylko po to, zeby rozroznic powod niepowodzenia.
	local backpack = self:getSlotItem(CONST_SLOT_BACKPACK)
	if backpack and not backpack:isContainer() then
		backpack = nil
	end
	if item:getWeight() > self:getFreeCapacity() then
		return false, "It is too heavy."
	end

	-- Znaczniki lootu zdejmujemy przed ruchem: po scaleniu ze stackiem w plecaku ten
	-- przedmiot moze juz nie istniec. Gdy ruch sie nie uda, znaczniki wracaja.
	local lootId = item:getCustomAttribute("lootId")
	local lootOwner = item:getCustomAttribute("lootOwner")
	if lootId then
		item:removeCustomAttribute("lootId")
		item:removeCustomAttribute("lootOwner")
	end
	-- Celem jest gracz, nie sam plecak. Player::queryDestination przeglada najpierw
	-- puste sloty ekwipunku (plecak, rece, zbroja, pierscienie, pola na mikstury),
	-- a dopiero potem kontenery - przedmiot z wolnym slotem zaklada sie od razu,
	-- reszta trafia do plecaka jak wczesniej. Zasady wkladania pilnuje Player::queryAdd
	-- (typ slotu, udzwig, wymagania z movements, obie rece przy broni dwureczej),
	-- wiec sprzet nie na ta postac albo na zajeta reke po prostu wpada do plecaka.
	-- flagi 0: domyslne FLAG_NOLIMIT w moveTo omija pojemnosc plecaka i udzwig
	if not item:moveTo(self, 0) then
		if lootId then
			item:setCustomAttribute("lootId", lootId)
			item:setCustomAttribute("lootOwner", lootOwner or 0)
		end
		return false, backpack and "There is no room in your backpack." or "You have no backpack."
	end
	return true
end

-- Reczne rozwalenie przedmiotu na zlom. Zwraca (true, wartosc) albo (false, powod).
function Player.scrapItem(self, item)
	local allowed, reason = canAccessItem(self, item)
	if not allowed then
		return false, reason
	end
	local itemType = ItemType(item:getId())
	if not itemType:isPickupable() or not itemType:isMovable() then
		return false, "You cannot scrap this."
	end

	if item:getTopParent() ~= self then
		local position = item:getPosition()
		local myPosition = self:getPosition()
		if position.z ~= myPosition.z
			or math.max(math.abs(position.x - myPosition.x), math.abs(position.y - myPosition.y)) > 1 then
			return false, "You have to stand next to the item or carry it."
		end
	end

	-- Zlom liczy sie za sam pojemnik, a remove() kasuje go razem z zawartoscia.
	if item:isContainer() and item:getSize() > 0 then
		return false, "Empty the container first."
	end

	local value = SCRAP.getItemValue(item)
	-- Odmowa PRZED usunieciem: po dobiciu do sufitu przedmiot znikalby za nic.
	if value > 0 and self:getScrap() + value > SCRAP.maxBalance then
		return false, "Your scrap balance is full."
	end
	local description = SCRAP.logGrants and SCRAP.describeItem(item) or ""
	if not item:remove() then
		return false, "Scrapping the item failed."
	end

	if SCRAP.logGrants then
		print(string.format("[scrap] %s rozwalil %s -> +%d", self:getName(), description, value))
	end

	-- bez komunikatu w konsoli: klient pokazuje "+N zlom" nad postacia i licznik w Character
	self:addScrap(value)
	self:getPosition():sendMagicEffect(CONST_ME_POFF)
	return true, value
end

-- Loot na ziemi -------------------------------------------------------------

-- Tile:hasFlag(maska) wymaga wszystkich bitow, wiec zbiorczego TILESTATE_FLOORCHANGE
-- nie da sie uzyc - sprawdzamy kazda flage osobno.
local BAD_TILE_FLAGS = {
	TILESTATE_BLOCKSOLID, TILESTATE_IMMOVABLEBLOCKSOLID,
	TILESTATE_TELEPORT, TILESTATE_MAGICFIELD, TILESTATE_TRASHHOLDER,
	TILESTATE_DEPOT, TILESTATE_MAILBOX, TILESTATE_BED,
	TILESTATE_FLOORCHANGE_DOWN, TILESTATE_FLOORCHANGE_NORTH, TILESTATE_FLOORCHANGE_SOUTH,
	TILESTATE_FLOORCHANGE_EAST, TILESTATE_FLOORCHANGE_WEST,
	TILESTATE_FLOORCHANGE_SOUTH_ALT, TILESTATE_FLOORCHANGE_EAST_ALT,
}

local function canHoldLoot(tile, origin)
	if not tile or not tile:getGround() then
		return false
	end
	for _, flag in ipairs(BAD_TILE_FLAGS) do
		if tile:hasFlag(flag) then
			return false
		end
	end
	if tile:getHouse() then
		return false
	end
	-- nie rzucamy lootu za sciane
	if origin and not origin:isSightClear(tile:getPosition(), true) then
		return false
	end
	return true
end

local function countLoot(tile)
	local count = 0
	-- getItems() zwraca nil dla kratki bez wektora przedmiotow (StaticTile)
	for _, item in ipairs(tile:getItems() or {}) do
		if item:getCustomAttribute("lootId") then
			count = count + 1
		end
	end
	return count
end

local function shuffle(list)
	for i = #list, 2, -1 do
		local j = math.random(i)
		list[i], list[j] = list[j], list[i]
	end
end

-- Kratki wokol origin, na ktorych wolno polozyc loot: najpierw sama kratka zwlok,
-- potem kolejne pierscienie (kazdy w losowej kolejnosci).
function SCRAP.lootCandidates(origin)
	local candidates = {}
	for radius = 0, SCRAP.spreadRadius do
		local ring = {}
		for dx = -radius, radius do
			for dy = -radius, radius do
				if math.max(math.abs(dx), math.abs(dy)) == radius then
					local position = Position(origin.x + dx, origin.y + dy, origin.z)
					local tile = Tile(position)
					if canHoldLoot(tile, radius > 0 and origin or nil) then
						ring[#ring + 1] = {position = position, count = countLoot(tile)}
					end
				end
			end
		end
		shuffle(ring)
		for _, entry in ipairs(ring) do
			candidates[#candidates + 1] = entry
		end
	end
	return candidates
end

local nextLootId = os.mtime() * 1000

-- Klade przedmiot bez rodzica na pierwszej kratce z listy, na ktorej jest miejsce.
-- Zwraca pozycje albo nil (przedmiot zostaje wtedy bez rodzica - do decyzji wolajacego).
--
-- Znaczniki ida na przedmiot PRZED polozeniem. Silnik scala kladziony stos z rownym
-- stosem lezacym juz na kratce i zwalnia obiekt wejsciowy - znaczniki nadane potem
-- trafialy w pustke, a scalony stos nie mial lootId i nigdy nie wygasal. Unikalny
-- lootId sprawia, ze zaden obcy stos nie jest "rowny" (Item::equals porownuje atrybuty).
function SCRAP.placeLootItem(item, ownerGuid, candidates)
	ownerGuid = ownerGuid or 0
	nextLootId = nextLootId + 1
	local lootId = nextLootId
	item:setCustomAttribute("lootId", lootId)
	item:setCustomAttribute("lootOwner", ownerGuid)

	for _, entry in ipairs(candidates) do
		if entry.count < SCRAP.maxItemsPerTile then
			local tile = Tile(entry.position)
			if tile and tile:addItemEx(item, FLAG_NOLIMIT) == RETURNVALUE_NOERROR then
				entry.count = entry.count + 1
				-- do addEvent ida same liczby - userdata i tabele sa tam niebezpieczne
				addEvent(SCRAP.onLootExpire, SCRAP.pickupTime * 1000,
					lootId, entry.position.x, entry.position.y, entry.position.z, ownerGuid)
				-- autoloot peta (lib/core/pets.lua): pet wlasciciela sam podniesie ten przedmiot
				if PETS and PETS.onLootPlaced then
					PETS.onLootPlaced(ownerGuid, lootId, entry.position)
				end
				return entry.position
			end
		end
	end

	-- nigdzie nie weszlo: przedmiot wraca do wolajacego bez znacznikow lootu
	item:removeCustomAttribute("lootId")
	item:removeCustomAttribute("lootOwner")
	return nil
end

-- Odpowiednik Container.createLootItem, tylko bez wkladania do kontenera:
-- losuje po tym samym wzorze i zwraca liste przedmiotow bez rodzica.
local function rollLootBlock(block)
	local items = {}
	local itemType = ItemType(block.itemId)
	local randvalue = getLootRandom()
	local total = 0

	if randvalue < block.chance then
		if itemType:isStackable() then
			total = math.floor(randvalue % block.maxCount) + 1
		else
			total = 1
		end
	end

	while total > 0 do
		local count = math.min(ITEM_STACK_SIZE, total)
		local subType = count
		if itemType:isFluidContainer() then
			subType = math.max(0, block.subType)
		end

		local item = Game.createItem(block.itemId, subType)
		if not item then
			break
		end

		if item:isContainer() then
			for i = 1, #block.childLoot do
				if not item:createLootItem(block.childLoot[i]) then
					break
				end
			end
			if #block.childLoot > 0 and item:getSize() == 0 then
				item:remove()
				item = nil
			end
		end

		if item then
			if block.subType ~= -1 then
				item:setAttribute(ITEM_ATTRIBUTE_CHARGES, block.subType)
			end
			if block.actionId ~= -1 then
				item:setActionId(block.actionId)
			end
			if block.text and block.text ~= "" then
				item:setText(block.text)
			end
			items[#items + 1] = item
		end

		total = total - count
	end
	return items
end

-- Rozklada liste przedmiotow bez rodzica wokol origin. Monety nie leza na ziemi:
-- jesli jest wlasciciel, ich wartosc idzie od razu na jego konto bankowe (jedna
-- aktualizacja na cala paczke). Zwraca liste opisow do komunikatu "Loot of ...".
-- fallback(item) dostaje przedmiot, dla ktorego zabraklo miejsca; ma zwrocic true, gdy go przejal.
function SCRAP.dropItems(items, origin, owner, fallback)
	local ownerGuid = owner and owner:getGuid() or 0
	local candidates = SCRAP.lootCandidates(origin)
	local described = {}
	local bankTotal = 0

	for _, item in ipairs(items) do
		local text = SCRAP.describeItem(item)
		local worth = ItemType(item:getId()):getWorth()
		if worth > 0 and owner then
			-- Monet nie dopisujemy do "Loot of ...": klient pokazuje przyrost jako
			-- "+N gold" nad postacia (modules/game_lootlabels), tak samo jak zlom.
			bankTotal = bankTotal + worth * itemCount(item)
			item:remove()
		elseif SCRAP.placeLootItem(item, ownerGuid, candidates) then
			described[#described + 1] = text
		elseif fallback and fallback(item) then
			described[#described + 1] = text .. " (w zwlokach)"
		else
			item:remove()
		end
	end

	if bankTotal > 0 then
		owner:setBankBalance(owner:getBankBalance() + bankTotal)
	end
	return described
end

-- Zwloki potwora leza SCRAP.corpseTime sekund w swiezej postaci i znikaja razem z tym,
-- co w nich zostalo - zamiast przechodzic etapy gnicia z items.xml.
--
-- Silnik odlicza ITEM_ATTRIBUTE_DURATION co sekunde (Game::checkDecay) i czyta go za
-- kazdym razem z przedmiotu, wiec wystarczy nadpisac czas - takze juz po startDecay.
-- DECAYTO = 0 znaczy "usun" zamiast "zamien w nastepny etap" (Game::internalDecayItem).
-- NIE ustawiac wartosci ujemnej: Item::canDecay uznaje wtedy, ze przedmiot nie gnije wcale.
--
-- corpse:decay() jest dla zwlok, ktore w items.xml nie maja czasu rozkladu (m.in. wlasne
-- 58069+): silnik nie wzial ich do odliczania przy smierci potwora i lezalyby bez konca.
-- Z nadanym czasem startDecay je przyjmuje; dla zwlok juz odliczanych nic nie robi.
function SCRAP.setCorpseLifetime(corpse)
	if not SCRAP.corpseTime or SCRAP.corpseTime <= 0 then
		return false
	end
	corpse:setAttribute(ITEM_ATTRIBUTE_DURATION, SCRAP.corpseTime * 1000)
	corpse:setAttribute(ITEM_ATTRIBUTE_DECAYTO, 0)
	corpse:decay()
	return true
end

-- Rozrzuca loot potwora wokol zwlok. Gdy wokol nie ma miejsca, przedmiot laduje
-- w zwlokach jak dawniej.
function SCRAP.dropMonsterLoot(monster, corpse, owner, lootBlocks)
	local items = {}
	for i = 1, #lootBlocks do
		for _, item in ipairs(rollLootBlock(lootBlocks[i])) do
			items[#items + 1] = item
		end
	end

	-- Rzadkosc i afiksy dostaje kazda sztuka wyposazenia; poziom przedmiotu bierze sie
	-- z potwora (data/lib/core/rarity.lua). Robimy to przed polozeniem na ziemi, zeby
	-- w komunikacie "Loot of ..." i na etykiecie byla juz nazwa z afiksami.
	local map = DUNGEON.rollDrop(monster)
	if map then items[#items + 1] = map end
	-- gemy, dluto i gem remover (data/lib/core/sockets.lua)
	for _, extra in ipairs(SOCKETS.rollDrops(monster)) do
		items[#items + 1] = extra
	end
	-- corrupted flame (data/lib/core/corruption.lua)
	for _, extra in ipairs(CORRUPTION.rollDrops(monster)) do
		items[#items + 1] = extra
	end
	local itemLevel = RARITY.monsterItemLevel(monster:getType())
	for _, item in ipairs(items) do
		if DUNGEON.isMap(item) then
			if item:getCustomAttribute("dungeonRolled") ~= 1 then DUNGEON.roll(item) end
		else
			-- liczba socketow zalezy od wylosowanego stopnia rzadkosci
			SOCKETS.rollSockets(item, RARITY.roll(item, itemLevel))
		end
	end

	-- blysk w kolorze najwyzszej rzadkosci / motywu mapy na zwlokach, 30 s (lib/core/loot_beam.lua)
	if LOOT_BEAM then
		LOOT_BEAM.start(corpse:getPosition(), items)
	end

	return SCRAP.dropItems(items, corpse:getPosition(), owner, function(item)
		return corpse:addItemEx(item) == RETURNVALUE_NOERROR
	end)
end

-- Minal czas na podniesienie: przedmiot znika, wlasciciel dostaje zlom.
function SCRAP.onLootExpire(lootId, x, y, z, ownerGuid)
	local tile = Tile(Position(x, y, z))
	if not tile then
		return
	end

	for _, item in ipairs(tile:getItems() or {}) do
		if item:getCustomAttribute("lootId") == lootId then
			local value = SCRAP.getItemValue(item)
			-- opis bierzemy przed usunieciem - potem nie ma juz czego opisywac
			local description = SCRAP.logGrants and SCRAP.describeItem(item) or ""
			if item:remove() then
				tile:getPosition():sendMagicEffect(CONST_ME_POFF)
				-- bez komunikatu: klient pokazuje "+N zlom" nad postacia i licznik w oknie Character
				local owner = ownerGuid ~= 0 and Player(ownerGuid) or nil
				if owner then
					if SCRAP.logGrants then
						print(string.format("[scrap] lootowi %s minal czas (%d,%d,%d) -> %s +%d",
							description, x, y, z, owner:getName(), value))
					end
					owner:addScrap(value)
				elseif ownerGuid ~= 0 then
					-- wlasciciel poza gra: dopisanie do zapisanego storage
					if SCRAP.logGrants then
						print(string.format("[scrap] lootowi %s minal czas (%d,%d,%d) -> guid %d (offline) +%d",
							description, x, y, z, ownerGuid, value))
					end
					SCRAP.addOffline(ownerGuid, value)
				end
			end
			return
		end
	end
end

-- Testowy loot dla GM (/loot): losowe przedmioty z SCRAP.testLoot wokol gracza,
-- oznaczone i wygasajace jak prawdziwy loot. Zwraca ile sie udalo polozyc.
function SCRAP.dropTestLoot(player, amount)
	local items = {}
	for _ = 1, amount do
		local itemId = SCRAP.testLoot[math.random(#SCRAP.testLoot)]
		local count = ItemType(itemId):isStackable() and math.random(1, 5) or 1
		local item = Game.createItem(itemId, count)
		if item then
			items[#items + 1] = item
		end
	end
	return SCRAP.dropItems(items, player:getPosition(), player)
end
