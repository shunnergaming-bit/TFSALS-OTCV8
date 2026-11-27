-- Pety: latajace stworki rysowane przy postaci (prosba usera 25.11.2026).
-- Pet to looktype w polu wings outfitu gracza - klient rysuje go razem z postacia (Outfit::draw),
-- wiec nie zajmuje kratki, nie ma go na liscie walki i widza go wszyscy. Pole ustawia tylko serwer
-- (creature:setWings w silniku); okno outfitow go nie zmienia.
-- Klient: modules/game_pets (Set Pet w menu postaci, okno wyboru), opcode 76.
-- Sklep: rodzaj oferty "pet" w shop.lua, zakladka Pets w shop_offers.lua.
-- Autoloot (prosba usera 25.11.2026): aktywny pet sam podnosi loot wlasciciela z 4 kratek, jesli
-- jest na niego miejsce; filtr rzadkosci i rodzajow ustawia sie w oknie Set Pet (Autoloot Settings).
-- Opis i decyzje: notes/32-pety.md.

-- /reload global wykonuje ten plik ponownie: loot czekajacy na peta i zaplanowane sprawdzenia musza
-- to przezyc (audyt 26.11.2026, znalezisko 11-04 - wczesniej "PETS.x = PETS.x or {}" czytalo juz
-- nowa, pusta tabele).
local previousPets = rawget(_G, "PETS")
if type(previousPets) ~= "table" then
	previousPets = {}
end

PETS = {
	opcode = 76,
	storageCurrent = 72000,    -- id noszonego peta (0 albo -1 = brak)
	storageUnlockBase = 72000, -- + id (1..999) = pet odblokowany
	maxId = 999,
	loginDelay = 500,          -- ms: outfit z petem idzie po pakiecie logowania (patrz login.lua)
	setCooldown = 300,         -- ms miedzy zmianami peta jednego gracza (kazda zmiana to pakiet do widzow)

	-- Autoloot. Loot lezy na ziemi (lib/core/scrap.lua); pet podnosi go ta sama funkcja, co klikniecie
	-- w etykiete (Player.pickupLoot) - te same zasady zasiegu, widocznosci, udzwigu i miejsca.
	autoloot = {
		storageEnabled = 73000,   -- 0 = wylaczony; brak wpisu = wlaczony
		storageMinRarity = 73001, -- najnizszy stopien rzadkosci (RARITY.tiers, 0..5); brak wpisu = 0
		storageKinds = 73002,     -- maska bitowa rodzajow (kinds[].bit); brak wpisu = wszystkie poza Others
		range = 4,                -- kratki; nie wiecej niz SCRAP.pickupRange (pilnuje tego pickupLoot)
		tickMs = 500,             -- co ile pet sprawdza loot wlasciciela
		idleTickMs = 2000,        -- to samo, gdy wlasciciel nie ma peta albo autoloot jest wylaczony (samo sprzatanie)
		perTick = 3,              -- najwyzej tyle przedmiotow na jedno sprawdzenie
		retryMs = 2000,           -- przerwa po nieudanej probie (brak miejsca, za ciezkie, brak dojscia)
		-- Rodzaje przedmiotow w oknie ustawien. key i bit sa STALE (bit siedzi w storage graczy).
		-- Nazwy krotkie: w oknie leza w dwoch kolumnach po ok. 12 znakow. off = true: rodzaj jest
		-- domyslnie wylaczony. "Others" to wszystko spoza pozostalych rodzajow (jedzenie, trofea
		-- z potworow, amunicja...) - po uwadze usera 25.11.2026, ze pet "podnosi rowniez smieci".
		kinds = {
			{key = "weapons", name = "Weapons", bit = 1},
			{key = "armors", name = "Armors", bit = 2},
			{key = "shields", name = "Shields", bit = 4},
			{key = "jewellery", name = "Jewellery", bit = 8},
			{key = "flasks", name = "Flasks", bit = 16},
			{key = "crafting", name = "Crafting", bit = 32}, -- gemy, dluto, gem remover, corrupted flame
			{key = "maps", name = "Maps", bit = 64},         -- mapy dungeonow
			{key = "other", name = "Others", bit = 128, off = true},
		},
	},

	-- id jest STALE: siedzi w storage graczy i w ofertach sklepu. Nie zmieniac i nie uzywac ponownie.
	-- looktype = outfit z Honey (notes/30); w Tibia.dat ma atrybut "animate always"
	-- (client/merge-effects.py --pet-outfits), inaczej pet rusza sie tylko, gdy postac idzie.
	definitions = {
		[1] = {name = "Little Star", looktype = 10643},
		[2] = {name = "Owlet", looktype = 10644},
		[3] = {name = "Dusk Bat", looktype = 10647},
		[4] = {name = "Rose Kitsune", looktype = 10652},
		[5] = {name = "Dawn Phoenix", looktype = 10653},
		[6] = {name = "Ember Phoenix", looktype = 10654},
		[7] = {name = "Dusk Kitsune", looktype = 10655},
		[8] = {name = "Azure Faerie Dragon", looktype = 10656},
		[9] = {name = "Emerald Faerie Dragon", looktype = 10657},
		[10] = {name = "Thorn Wisp", looktype = 10658},
		[11] = {name = "Void Drake", looktype = 10685},
		[12] = {name = "Abyss Drake", looktype = 10686},
		[13] = {name = "Golden Griffin", looktype = 10687},
		[14] = {name = "Crimson Griffin", looktype = 10688},
		[15] = {name = "Snow Cloud", looktype = 10876},
		[16] = {name = "Frost Cloud", looktype = 10877},
		[17] = {name = "Frost Fairy", looktype = 10972},
		[18] = {name = "Sun Fairy", looktype = 10973},
		[19] = {name = "Mist Spirit", looktype = 10986},
		[20] = {name = "Ember Spirit", looktype = 10987},
	},
}

-- Czas ostatniej zmiany peta (id gracza -> ms); stan procesu, sprzatany przy wylogowaniu (PETS.forget).
PETS.lastSet = previousPets.lastSet or {}
-- Loot czekajacy na peta: guid wlasciciela -> lista {id = lootId, x, y, z, expires = ms, retryAt = ms}.
-- Wpis zyje tyle, co loot na ziemi (SCRAP.pickupTime). Po /reload lista zostaje (tabela globalna).
PETS.loot = previousPets.loot or {}
-- guid -> true, gdy sprawdzenie lootu tego gracza jest juz zaplanowane (jedno addEvent na gracza)
PETS.lootScheduled = previousPets.lootScheduled or {}

local function validId(id)
	return type(id) == "number" and id % 1 == 0 and id >= 1 and id <= PETS.maxId and PETS.definitions[id] ~= nil
end

local function nowMs()
	if os.mtime then
		return os.mtime()
	end
	return os.time() * 1000
end

-- Konto z dostepem (GM/God) ma wszystkie pety bez kupowania - tak jak efekty runiczne.
function PETS.has(player, id)
	if not validId(id) then
		return false
	end
	if player:getGroup():getAccess() then
		return true
	end
	return player:getStorageValue(PETS.storageUnlockBase + id) > 0
end

function PETS.ownedList(player)
	local list = {}
	for id in pairs(PETS.definitions) do
		if PETS.has(player, id) then
			list[#list + 1] = id
		end
	end
	table.sort(list)
	return list
end

-- Id noszonego peta; 0, gdy brak albo gracz juz go nie ma.
function PETS.current(player)
	local id = player:getStorageValue(PETS.storageCurrent)
	if validId(id) and PETS.has(player, id) then
		return id
	end
	return 0
end

-- Naklada wybranego peta na outfit. Stary silnik (bez creature:setWings) nic nie robi.
function PETS.apply(player)
	if not player.setWings then
		return false
	end
	local definition = PETS.definitions[PETS.current(player)]
	player:setWings(definition and definition.looktype or 0)
	return true
end

-- Zmiana peta; id 0 = zdjecie. Zwraca true albo false i komunikat dla gracza.
function PETS.set(player, id)
	if id ~= 0 then
		if not validId(id) then
			return false, "There is no such pet."
		end
		if not PETS.has(player, id) then
			return false, "You do not own this pet."
		end
	end
	player:setStorageValue(PETS.storageCurrent, id)
	PETS.apply(player)
	return true
end

function PETS.grant(player, id)
	if not validId(id) then
		return false
	end
	player:setStorageValue(PETS.storageUnlockBase + id, 1)
	return true
end

function PETS.revoke(player, id)
	if type(id) ~= "number" or id < 1 or id > PETS.maxId then
		return false
	end
	player:setStorageValue(PETS.storageUnlockBase + id, -1)
	if player:getStorageValue(PETS.storageCurrent) == id and not PETS.has(player, id) then
		PETS.set(player, 0)
	end
	return true
end

-- Lista posiadanych petow i noszony pet - odpowiedz na "list" i po kazdej zmianie.
function PETS.sendList(player, message)
	local pets = {}
	for _, id in ipairs(PETS.ownedList(player)) do
		local definition = PETS.definitions[id]
		pets[#pets + 1] = {id = id, name = definition.name, looktype = definition.looktype}
	end
	player:sendExtendedOpcode(PETS.opcode, json.encode({
		action = "list", pets = pets, current = PETS.current(player), message = message,
		autoloot = PETS.autolootView(player),
	}))
end

function PETS.handleOpcode(player, buffer)
	if type(buffer) ~= "string" or #buffer > 512 then
		return
	end
	local ok, request = pcall(json.decode, buffer)
	if not ok or type(request) ~= "table" then
		return
	end
	if request.action == "list" then
		PETS.sendList(player)
	elseif request.action == "autoloot" then
		PETS.setAutoloot(player, request)
	elseif request.action == "set" then
		local id = request.id
		if type(id) ~= "number" or id % 1 ~= 0 or id < 0 or id > PETS.maxId then
			return
		end
		local playerId = player:getId()
		local t = nowMs()
		if (PETS.lastSet[playerId] or 0) + PETS.setCooldown > t then
			return
		end
		PETS.lastSet[playerId] = t
		local done, message = PETS.set(player, id)
		PETS.sendList(player, not done and message or nil)
	end
end

-- === autoloot ===

local function allKindsMask()
	local mask = 0
	for _, kind in ipairs(PETS.autoloot.kinds) do
		mask = mask + kind.bit
	end
	return mask
end

-- Maska gracza, ktory niczego jeszcze nie ustawil: wszystko poza rodzajami z off = true.
local function defaultKindsMask()
	local mask = 0
	for _, kind in ipairs(PETS.autoloot.kinds) do
		if not kind.off then
			mask = mask + kind.bit
		end
	end
	return mask
end

local function maxRarity()
	local highest = 0
	if RARITY and RARITY.tiers then
		for tier in pairs(RARITY.tiers) do
			highest = math.max(highest, tier)
		end
	end
	return highest
end

-- Ustawienia gracza: {enabled = bool, minRarity = stopien, mask = maska rodzajow}.
function PETS.autolootSettings(player)
	local config = PETS.autoloot
	local minRarity = player:getStorageValue(config.storageMinRarity)
	local mask = player:getStorageValue(config.storageKinds)
	local all = allKindsMask()
	return {
		enabled = player:getStorageValue(config.storageEnabled) ~= 0,
		minRarity = (minRarity >= 0 and minRarity <= maxRarity()) and minRarity or 0,
		mask = (mask >= 0 and mask <= all) and mask or defaultKindsMask(),
	}
end

-- To, co okno ustawien musi wiedziec: stan gracza i listy do wyboru (rzadkosci z RARITY.tiers).
function PETS.autolootView(player)
	local settings = PETS.autolootSettings(player)
	local kinds = {}
	for _, kind in ipairs(PETS.autoloot.kinds) do
		kinds[#kinds + 1] = {key = kind.key, name = kind.name, on = settings.mask % (kind.bit * 2) >= kind.bit}
	end
	local rarities = {}
	for tier = 0, maxRarity() do
		local data = RARITY and RARITY.tiers and RARITY.tiers[tier]
		if data then
			rarities[#rarities + 1] = {id = tier, name = data.name, color = data.color}
		end
	end
	return {enabled = settings.enabled, minRarity = settings.minRarity, kinds = kinds, rarities = rarities,
		range = PETS.autoloot.range}
end

-- Zapis ustawien z okna: {enabled = bool, minRarity = N, kinds = {"weapons", ...}}. Zle pola pomijamy.
function PETS.setAutoloot(player, request)
	local config = PETS.autoloot
	if type(request.enabled) == "boolean" then
		player:setStorageValue(config.storageEnabled, request.enabled and 1 or 0)
	end
	local minRarity = request.minRarity
	if type(minRarity) == "number" and minRarity % 1 == 0 and minRarity >= 0 and minRarity <= maxRarity() then
		player:setStorageValue(config.storageMinRarity, minRarity)
	end
	if type(request.kinds) == "table" then
		local wanted = {}
		for index, key in ipairs(request.kinds) do
			if index > #config.kinds then
				break
			end
			if type(key) == "string" then
				wanted[key] = true
			end
		end
		local mask = 0
		for _, kind in ipairs(config.kinds) do
			if wanted[kind.key] then
				mask = mask + kind.bit
			end
		end
		player:setStorageValue(config.storageKinds, mask)
	end
	PETS.wakeLoot(player:getGuid())
	return true
end

-- Rodzaj przedmiotu (klucz z PETS.autoloot.kinds) i to, czy ta sztuka moze miec rzadkosc.
function PETS.lootKind(item)
	local id = item:getId()
	if DUNGEON and DUNGEON.isMap(item) then
		return "maps", false
	end
	if (SOCKETS and (SOCKETS.gemOf(id) or SOCKETS.isTool(id))) or (CORRUPTION and id == CORRUPTION.flameId) then
		return "crafting", false
	end
	local tags = RARITY and RARITY.tagsOf(ItemType(id)) or nil
	if tags then
		if tags.weapon then
			return "weapons", true
		elseif tags.shield then
			return "shields", true
		elseif tags.armor then
			return "armors", true
		elseif tags.jewel then
			return "jewellery", true
		elseif tags.flask then
			return "flasks", true
		end
	end
	if POTIONS and POTIONS.typeOf(id) then
		return "flasks", false
	end
	return "other", false
end

-- Czy pet ma podniesc ten przedmiot. Prog rzadkosci dotyczy tylko rzeczy, ktore rzadkosc miewaja
-- (wyposazenie i flaszki) - gemy, mapy i reszta ida wedlug samego rodzaju.
function PETS.wantsLoot(player, item, settings)
	settings = settings or PETS.autolootSettings(player)
	local key, hasRarity = PETS.lootKind(item)
	for _, kind in ipairs(PETS.autoloot.kinds) do
		if kind.key == key then
			if settings.mask % (kind.bit * 2) < kind.bit then
				return false
			end
			break
		end
	end
	if hasRarity and RARITY and RARITY.of(item) < settings.minRarity then
		return false
	end
	return true
end

function PETS.autolootActive(player)
	return PETS.current(player) ~= 0 and PETS.autolootSettings(player).enabled
end

local function lootRange()
	local range = PETS.autoloot.range
	if SCRAP and SCRAP.pickupRange then
		range = math.min(range, SCRAP.pickupRange)
	end
	return range
end

-- Jedna proba podniesienia wpisu: "picked", "gone" (przedmiotu juz nie ma) albo "wait".
local function tryLoot(player, entry, settings, t)
	local position = player:getPosition()
	if position.z ~= entry.z
		or math.max(math.abs(position.x - entry.x), math.abs(position.y - entry.y)) > lootRange() then
		return "wait"
	end
	local lootPosition = Position(entry.x, entry.y, entry.z)
	local tile = Tile(lootPosition)
	local found
	for _, item in ipairs(tile and tile:getItems() or {}) do
		if item:getCustomAttribute("lootId") == entry.id then
			found = item
			break
		end
	end
	if not found then
		return "gone"
	end
	if (entry.retryAt or 0) > t or not PETS.wantsLoot(player, found, settings) then
		return "wait"
	end
	if not player:pickupLoot(found) then
		entry.retryAt = t + PETS.autoloot.retryMs
		return "wait"
	end
	if CONST_ANI_SMALLHOLY and (lootPosition.x ~= position.x or lootPosition.y ~= position.y) then
		lootPosition:sendDistanceEffect(position, CONST_ANI_SMALLHOLY)
	end
	return "picked"
end

-- Sprawdzenie lootu jednego gracza. Bez peta albo z wylaczonym autolootem tylko sprzata wpisy,
-- ktorym minal czas - lista nie rosnie w nieskonczonosc, a wlaczenie peta lapie loot juz lezacy.
function PETS.lootTick(ownerGuid)
	PETS.lootScheduled[ownerGuid] = nil
	local list = PETS.loot[ownerGuid]
	if not list then
		return
	end
	local t = nowMs()
	local player = Player(ownerGuid)
	local settings = player and PETS.current(player) ~= 0 and PETS.autolootSettings(player) or nil
	if settings and not settings.enabled then
		settings = nil
	end
	local kept, picked = {}, 0
	for _, entry in ipairs(list) do
		if entry.expires > t then
			local result = "wait"
			if settings and picked < PETS.autoloot.perTick then
				result = tryLoot(player, entry, settings, t)
				if result == "picked" then
					picked = picked + 1
				end
			end
			if result == "wait" then
				kept[#kept + 1] = entry
			end
		end
	end
	if #kept == 0 then
		PETS.loot[ownerGuid] = nil
		return
	end
	PETS.loot[ownerGuid] = kept
	PETS.wakeLoot(ownerGuid, settings == nil)
end

-- Planuje sprawdzenie lootu gracza, jesli ma co sprawdzac i nic nie jest jeszcze zaplanowane.
function PETS.wakeLoot(ownerGuid, idle)
	if not PETS.loot[ownerGuid] or PETS.lootScheduled[ownerGuid] then
		return
	end
	PETS.lootScheduled[ownerGuid] = true
	addEvent(PETS.lootTick, idle and PETS.autoloot.idleTickMs or PETS.autoloot.tickMs, ownerGuid)
end

-- Wolane z SCRAP.placeLootItem po polozeniu przedmiotu lootu na ziemi.
function PETS.onLootPlaced(ownerGuid, lootId, position)
	if type(ownerGuid) ~= "number" or ownerGuid == 0 or not lootId or not position then
		return
	end
	local list = PETS.loot[ownerGuid]
	if not list then
		list = {}
		PETS.loot[ownerGuid] = list
	end
	local lifetime = (SCRAP and SCRAP.pickupTime or 90) * 1000
	list[#list + 1] = {id = lootId, x = position.x, y = position.y, z = position.z, expires = nowMs() + lifetime}
	PETS.wakeLoot(ownerGuid)
end

local function applyLater(playerId)
	local player = Player(playerId)
	if player then
		PETS.apply(player)
	end
end

-- Outfit z bazy nie ma pola wings - pet wraca ze storage. Z opoznieniem: onLogin wykonuje sie
-- przed pakietem logowania, a zmiana outfitu wysyla pakiet takze do samego gracza.
function PETS.onLogin(player)
	if PETS.current(player) ~= 0 then
		addEvent(applyLater, PETS.loginDelay, player:getId())
	end
	-- loot, ktory wypadl przed wylogowaniem i jeszcze lezy
	PETS.wakeLoot(player:getGuid())
end

function PETS.forget(playerId)
	PETS.lastSet[playerId] = nil
end
