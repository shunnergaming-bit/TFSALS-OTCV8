-- System socketow i gemow (tfs1098).
--
-- Przedmiot moze miec od 0 do 3 socketow, a w kazdy wolno wlozyc jeden gem. Gem daje
-- inny bonus zaleznie od tego, w czym siedzi (jak w Diablo 2): bron, pancerz albo
-- tarcza/bizuteria. Opis calosci: notes/19-sockety-i-gemy.md.
--
-- Co gdzie siedzi na przedmiocie:
--   custom "sockets" - lista socketow, "ruby:2|-|-"; "-" to pusty socket, "klucz:stopien"
--                      to wlozony gem. Brak atrybutu = przedmiot bez socketow.
--   atrybut "mods"   - mechaniczna suma bonusow czytana przez C++ (Item::getMods). Gemy
--                      dopisuja sie tam OBOK afiksow: RARITY.rebuildMods sklada oba zrodla.
--                      ItemMods::parse sumuje powtorzone klucze, wiec "armor:50;armor:30"
--                      daje 80 - silnik nie wymaga zadnych zmian.
--
-- WAZNE, tak samo jak przy afiksach: bonusy zalozonego przedmiotu sa doliczane przy
-- zakladaniu i odejmowane przy zdejmowaniu (MoveEvent::EquipItem/DeEquipItem). Gemow
-- zalozonego przedmiotu nie wolno wkladac ani wyjmowac - staty rozjechalyby sie na stale.
-- Dodanie PUSTEGO socketu (dluto) nie zmienia "mods", wiec jest dozwolone zawsze.
--
-- Przedmioty systemu (60132-60151) maja wlasne grafiki PNG, podpinane w kliencie przez
-- data/things/1098/Tibia.otml - patrz notatka.

SOCKETS = {
	attribute = "sockets",
	-- twardy sufit zapisu - nic nie dostanie wiecej socketow, nawet przez GM
	maxPerItem = 3,

	chiselId = 60150,  -- "socket chisel": dodaje pusty socket, do limitu typu
	removerId = 60151, -- "gem remover": wyjmuje wszystkie gemy i oddaje je graczowi

	-- ile gemow tego samego rodzaju i stopnia laczy sie w jeden lepszy
	combineCount = 3,

	tiers = {
		[1] = {key = "chipped", name = "Chipped"},
		[2] = {key = "polished", name = "Polished"},
		[3] = {key = "flawless", name = "Flawless"},
	},

	-- Kategorie przedmiotow, od ktorych zalezy bonus gema.
	categories = {
		weapon = "Weapons",
		armor = "Armour",
		jewel = "Shields & Jewellery",
	},
	categoryOrder = {"weapon", "armor", "jewel"},

	-- Gemy. KLUCZA (key) nie zmieniac po wypuszczeniu - jest zapisany na przedmiotach.
	-- mod to klucz z atrybutu "mods" (slownik w rarity_affixes.lua / ItemMods::parse),
	-- values = wartosc dla stopnia 1/2/3, label = linia w podpowiedzi (%s = wartosc).
	-- Strength/Dexterity/Intelligence to skill1/skill4/stat3 - te same skille, ktore
	-- kupuje sie punktami w oknie Character (lib/core/skillpoints.lua).
	gems = {
		{
			key = "ruby", name = "Ruby", color = "#ff6b6b", ids = {60132, 60133, 60134},
			weapon = {mod = "physinc", label = "%s%% increased Physical Damage", values = {4, 8, 14}},
			armor = {mod = "stat0", label = "+%s Maximum Health", values = {15, 35, 70}},
			jewel = {mod = "res3", label = "+%s%% Fire Resistance", values = {3, 6, 10}},
		},
		{
			key = "sapphire", name = "Sapphire", color = "#6fa8ff", ids = {60135, 60136, 60137},
			weapon = {mod = "stat3", label = "+%s Intelligence", values = {1, 2, 3}},
			armor = {mod = "stat1", label = "+%s Maximum Mana", values = {15, 35, 70}},
			jewel = {mod = "res9", label = "+%s%% Ice Resistance", values = {3, 6, 10}},
		},
		{
			key = "emerald", name = "Emerald", color = "#5fe08c", ids = {60138, 60139, 60140},
			weapon = {mod = "skill4", label = "+%s Dexterity", values = {1, 2, 4}},
			armor = {mod = "eva", label = "+%s Evasion", values = {25, 60, 120}},
			jewel = {mod = "res2", label = "+%s%% Earth Resistance", values = {3, 6, 10}},
		},
		{
			key = "topaz", name = "Topaz", color = "#ffb547", ids = {60141, 60142, 60143},
			weapon = {mod = "skill0", label = "+%s Attack Speed", values = {1, 2, 3}},
			armor = {mod = "es", label = "+%s Energy Shield", values = {8, 20, 40}},
			jewel = {mod = "res1", label = "+%s%% Energy Resistance", values = {3, 6, 10}},
		},
		{
			key = "amethyst", name = "Amethyst", color = "#d29bff", ids = {60144, 60145, 60146},
			weapon = {mod = "skill1", label = "+%s Strength", values = {1, 2, 4}},
			armor = {mod = "armor", label = "+%s Armor", values = {30, 70, 140}},
			jewel = {mod = "res11", label = "+%s%% Death Resistance", values = {3, 6, 10}},
		},
		{
			key = "diamond", name = "Diamond", color = "#e8f4ff", ids = {60147, 60148, 60149},
			weapon = {mod = "acc", label = "+%s Accuracy", values = {20, 50, 100}},
			armor = {mod = "res0", label = "+%s%% Physical Resistance", values = {1, 2, 3}},
			jewel = {mod = "res10", label = "+%s%% Holy Resistance", values = {3, 6, 10}},
		},
	},

	-- Szanse na liczbe socketow przy dropie, wg stopnia rzadkosci: {0, 1, 2, 3} w procentach.
	-- Wynik i tak przycina limit typu przedmiotu (SOCKETS.maxSockets).
	dropSockets = {
		[0] = {70, 25, 5, 0},   -- common
		[1] = {45, 40, 15, 0},  -- magic
		[2] = {25, 40, 25, 10}, -- rare
		[3] = {10, 30, 35, 25}, -- legendary
	},

	-- Drop z potworow (exp > 0, bez summonow), w 1/10000 na zabicie - jak mapy dungeonow.
	gemDropChance = 150,     -- 1,5%
	chiselDropChance = 40,   -- 0,4%
	removerDropChance = 60,  -- 0,6%
	-- Wagi stopnia gema wg poziomu przedmiotu potwora (RARITY.monsterItemLevel);
	-- bierzemy ostatni wpis o ilvl <= poziom.
	gemTierWeights = {
		{ilvl = 1, weights = {100, 0, 0}},
		{ilvl = 15, weights = {75, 25, 0}},
		{ilvl = 35, weights = {45, 45, 10}},
		{ilvl = 60, weights = {25, 50, 25}},
	},
}

-- Kolor podpisu narzedzi (dluto, remover) na etykietach lootu i w podpowiedzi.
SOCKETS.toolColor = "#9fe3d8"

local GEM_BY_KEY = {}
local GEM_BY_ID = {}
for _, gem in ipairs(SOCKETS.gems) do
	GEM_BY_KEY[gem.key] = gem
	for tier, id in ipairs(gem.ids) do
		GEM_BY_ID[id] = {gem = gem, tier = tier}
	end
end

-- === rozpoznanie ===

-- {gem = <definicja>, tier = <1..3>} dla przedmiotu-gema albo nil.
function SOCKETS.gemOf(itemOrId)
	local id = type(itemOrId) == "number" and itemOrId or (itemOrId and itemOrId:getId())
	return id and GEM_BY_ID[id] or nil
end

function SOCKETS.gemByKey(key)
	return GEM_BY_KEY[key]
end

function SOCKETS.isTool(itemOrId)
	local id = type(itemOrId) == "number" and itemOrId or (itemOrId and itemOrId:getId())
	return id == SOCKETS.chiselId or id == SOCKETS.removerId
end

-- Wszystkie id przedmiotow systemu: gemy, dluto i remover.
function SOCKETS.itemIds()
	local ids = {}
	for _, gem in ipairs(SOCKETS.gems) do
		for _, id in ipairs(gem.ids) do
			ids[#ids + 1] = id
		end
	end
	ids[#ids + 1] = SOCKETS.chiselId
	ids[#ids + 1] = SOCKETS.removerId
	return ids
end

-- Pelna nazwa gema: "Polished Ruby".
function SOCKETS.gemName(gem, tier)
	local data = SOCKETS.tiers[tier]
	return (data and data.name .. " " or "") .. gem.name
end

-- Kategoria przedmiotu dla bonusu gema: weapon, armor albo jewel (tarcza i bizuteria).
-- Kolejnosc ma znaczenie: bron wygrywa z reszta, pancerz z bizuteria.
function SOCKETS.categoryOf(itemType)
	local tags = RARITY.tagsOf(itemType)
	if not tags then
		return nil
	end
	if tags.weapon then
		return "weapon"
	elseif tags.armor then
		return "armor"
	elseif tags.shield or tags.jewel then
		return "jewel"
	end
	return nil
end

-- Limit socketow wg typu: zbroja i bron dwureczna 3, reszta broni, helm, nogi, buty
-- i tarcza 2, pierscien, amulet i pas 1.
function SOCKETS.maxSockets(itemType)
	local tags = RARITY.tagsOf(itemType)
	if not tags then
		return 0
	end
	local limit = 0
	if tags.body or (tags.weapon and itemType:isTwoHanded()) then
		limit = 3
	elseif tags.weapon or tags.shield or tags.head or tags.legs or tags.feet then
		limit = 2
	elseif tags.ring or tags.amulet or tags.belt then
		limit = 1
	end
	return math.min(limit, SOCKETS.maxPerItem)
end

-- Czy ta sztuka moze miec sockety. Odpadaja stackowalne i zuzywalne rzeczy (jak przy
-- rzadkosci) oraz stale unikaty: C++ pomija "mods" przedmiotow z rarity >= 4 w items.xml
-- (Item::getMods), wiec gem w takim przedmiocie nic by nie dawal.
function SOCKETS.canSocket(item)
	if not item or not RARITY.canRoll(item) then
		return false
	end
	if RARITY.uniques[item:getId()] or item:getRarity() >= RARITY.UNIQUE then
		return false
	end
	return SOCKETS.maxSockets(ItemType(item:getId())) > 0
end

-- === zapis ===

-- Sockety jako lista: {empty = true} albo {key = "ruby", tier = 2, gem = <definicja>}.
-- Gem o nieznanym kluczu zostaje na liscie (gem = nil) - nie gubimy go przy zapisie.
function SOCKETS.read(item)
	local packed = item and item:getCustomAttribute(SOCKETS.attribute)
	local entries = {}
	if type(packed) ~= "string" or packed == "" then
		return entries
	end
	for chunk in packed:gmatch("[^|]+") do
		if #entries >= SOCKETS.maxPerItem then
			break
		end
		local key, tier = chunk:match("^([%a_]+):(%d+)$")
		if key then
			tier = tonumber(tier)
			entries[#entries + 1] = {key = key, tier = tier, gem = GEM_BY_KEY[key]}
		else
			entries[#entries + 1] = {empty = true}
		end
	end
	return entries
end

function SOCKETS.count(item)
	return #SOCKETS.read(item)
end

-- Zapisuje sockety i przelicza "mods". Nie sprawdza zalozenia - robia to wolajacy.
function SOCKETS.write(item, entries)
	if #entries == 0 then
		item:removeCustomAttribute(SOCKETS.attribute)
	else
		local parts = {}
		for i = 1, math.min(#entries, SOCKETS.maxPerItem) do
			local entry = entries[i]
			parts[#parts + 1] = entry.empty and "-" or (entry.key .. ":" .. entry.tier)
		end
		item:setCustomAttribute(SOCKETS.attribute, table.concat(parts, "|"))
	end
	RARITY.rebuildMods(item)
end

-- Bonus jednego gema w danej kategorii: {mod, value, label} albo nil.
function SOCKETS.bonusOf(gem, tier, category)
	local bonus = gem and category and gem[category]
	local value = bonus and bonus.values[tier]
	if not value then
		return nil
	end
	return {mod = bonus.mod, value = value, label = bonus.label}
end

-- Czesci atrybutu "mods" z gemow tej sztuki ("stat0:35"...). Wola to RARITY.rebuildMods.
function SOCKETS.modParts(item)
	local parts = {}
	local entries = SOCKETS.read(item)
	if #entries == 0 then
		return parts
	end
	local category = SOCKETS.categoryOf(ItemType(item:getId()))
	for _, entry in ipairs(entries) do
		local bonus = not entry.empty and SOCKETS.bonusOf(entry.gem, entry.tier, category)
		if bonus then
			parts[#parts + 1] = bonus.mod .. ":" .. bonus.value
		end
	end
	return parts
end

-- === opis dla klienta ===

-- Sockety do podpowiedzi (opcode 61): lista {empty = true} albo
-- {name, color, clientId, text}. nil, gdy przedmiot nie ma socketow.
function SOCKETS.describe(item)
	local entries = SOCKETS.read(item)
	if #entries == 0 then
		return nil
	end
	local category = SOCKETS.categoryOf(ItemType(item:getId()))
	local list = {}
	for _, entry in ipairs(entries) do
		if entry.empty then
			list[#list + 1] = {empty = true}
		elseif entry.gem then
			local bonus = SOCKETS.bonusOf(entry.gem, entry.tier, category)
			local id = entry.gem.ids[entry.tier]
			list[#list + 1] = {
				name = SOCKETS.gemName(entry.gem, entry.tier),
				color = entry.gem.color,
				clientId = id and ItemType(id):getClientId() or nil,
				text = bonus and string.format(bonus.label, bonus.value) or SOCKETS.gemName(entry.gem, entry.tier)
			}
		else
			list[#list + 1] = {name = entry.key, color = "#808080", text = "Unknown gem"}
		end
	end
	return list
end

-- Linie opisu samego gema: co daje w kazdej kategorii.
function SOCKETS.gemLines(itemOrId)
	local info = SOCKETS.gemOf(itemOrId)
	if not info then
		return nil
	end
	local lines = {}
	for _, category in ipairs(SOCKETS.categoryOrder) do
		local bonus = SOCKETS.bonusOf(info.gem, info.tier, category)
		if bonus then
			lines[#lines + 1] = SOCKETS.categories[category] .. ": " .. string.format(bonus.label, bonus.value)
		end
	end
	return lines
end

-- Kolor nazwy w podpowiedzi i na etykiecie lootu (gemy i narzedzia) albo nil.
function SOCKETS.colorOf(item)
	local info = SOCKETS.gemOf(item)
	if info then
		return info.gem.color
	end
	if SOCKETS.isTool(item) then
		return SOCKETS.toolColor
	end
	return nil
end

-- Podpis kategorii w podpowiedzi ("Gem" / "Socket Tool") albo nil.
function SOCKETS.tooltipCategory(item)
	if SOCKETS.gemOf(item) then
		return "Gem"
	end
	if SOCKETS.isTool(item) then
		return "Socket Tool"
	end
	return nil
end

-- === zalozony ekwipunek ===

-- Wywoluje fn(item) dla kazdego aktywnego slotu - tak samo jak RARITY.isEquipped:
-- zwykly ekwipunek i pas, bez pol uniwersalnych.
local function forEquipped(player, fn)
	for slot = CONST_SLOT_HEAD, CONST_SLOT_LAST do
		if slot <= CONST_SLOT_AMMO or slot == CONST_SLOT_BELT then
			local item = player:getSlotItem(slot)
			if item then
				fn(item)
			end
		end
	end
end

-- Bonusy gemow z zalozonych przedmiotow: lista {label, value} w kolejnosci wystapienia,
-- zsumowana po etykiecie. Do sekcji Bonuses w oknie Character.
function SOCKETS.equippedBonuses(player)
	local order, sums = {}, {}
	forEquipped(player, function(item)
		local entries = SOCKETS.read(item)
		if #entries == 0 then
			return
		end
		local category = SOCKETS.categoryOf(ItemType(item:getId()))
		for _, entry in ipairs(entries) do
			local bonus = not entry.empty and SOCKETS.bonusOf(entry.gem, entry.tier, category)
			if bonus then
				if not sums[bonus.label] then
					sums[bonus.label] = 0
					order[#order + 1] = bonus.label
				end
				sums[bonus.label] = sums[bonus.label] + bonus.value
			end
		end
	end)
	local list = {}
	for _, label in ipairs(order) do
		list[#list + 1] = {label = label, value = sums[label]}
	end
	return list
end

-- Suma jednego klucza "mods" z gemow zalozonego ekwipunku.
function SOCKETS.equippedMod(player, mod)
	local total = 0
	forEquipped(player, function(item)
		local entries = SOCKETS.read(item)
		if #entries == 0 then
			return
		end
		local category = SOCKETS.categoryOf(ItemType(item:getId()))
		for _, entry in ipairs(entries) do
			local bonus = not entry.empty and SOCKETS.bonusOf(entry.gem, entry.tier, category)
			if bonus and bonus.mod == mod then
				total = total + bonus.value
			end
		end
	end)
	return total
end

-- Ile punktow statu z okna Character pochodzi z gemow. Strength i Dexterity to skille
-- (skill<id>), Intelligence to magic level (stat3). Vitality i Spirit siedza w storage -
-- gemy daja zamiast nich plaskie zycie i mane, wiec tu zawsze 0.
function SOCKETS.statBonus(player, stat)
	if not stat or stat.storage or not stat.skill then
		return 0
	end
	if stat.skill == SKILL_MAGLEVEL then
		return SOCKETS.equippedMod(player, "stat" .. STAT_MAGICPOINTS)
	end
	return SOCKETS.equippedMod(player, "skill" .. stat.skill)
end

-- === akcje gracza ===

-- Cel "Use with" bywa przedmiotem, potworem, graczem albo kratka. Brakujaca metoda
-- na userdata daje nil, nie blad - stad pytanie o samo pole przed wywolaniem.
local function isItem(thing)
	local kind = type(thing)
	return (kind == "userdata" or kind == "table") and thing.isItem ~= nil and thing:isItem() == true
end

-- Cel musi byc noszony przez gracza (ekwipunek albo plecak) - nie wkladamy niczego
-- w cudzy loot na ziemi ani w depozyt.
local function isCarried(player, item)
	return item:getTopParent() == player
end

local function effect(player)
	player:getPosition():sendMagicEffect(CONST_ME_MAGIC_GREEN)
end

-- Podpowiedzi w kliencie sa cache'owane per przedmiot; zmiana atrybutu nie wysyla
-- zadnego pakietu, wiec prosimy klienta o wyrzucenie cache (modules/game_itemtooltip).
function SOCKETS.refreshTooltips(player)
	if player.sendExtendedOpcode then
		player:sendExtendedOpcode(61, json.encode({action = "invalidate"}))
	end
end

-- Wspolne warunki dla celu, ktory zmieniamy. Zwraca komunikat bledu albo nil.
local function targetError(player, target, needsUnequipped)
	if not isItem(target) then
		return "Use it on an item."
	end
	if not isCarried(player, target) then
		return "The item must be in your inventory."
	end
	if not SOCKETS.canSocket(target) then
		return "This item cannot have sockets."
	end
	if needsUnequipped and RARITY.isEquipped(target) then
		return "Take the item off first."
	end
	return nil
end

-- Trzy gemy tego samego rodzaju i stopnia -> jeden stopien wyzej. Gem moze byc uzyty
-- na sobie samym (stos >= 3) albo na drugim stosie tego samego gema.
function SOCKETS.combine(player, gem, target)
	local info = SOCKETS.gemOf(gem)
	local targetInfo = SOCKETS.gemOf(target)
	if not info or not targetInfo or targetInfo.gem ~= info.gem or targetInfo.tier ~= info.tier then
		player:sendCancelMessage("You can only combine gems of the same kind and quality.")
		return false
	end
	local nextId = info.gem.ids[info.tier + 1]
	if not nextId then
		player:sendCancelMessage("This gem cannot be improved any further.")
		return false
	end
	if not isCarried(player, gem) or not isCarried(player, target) then
		player:sendCancelMessage("The gems must be in your inventory.")
		return false
	end

	local need = SOCKETS.combineCount
	local same = gem == target
	local available = same and gem:getCount() or (gem:getCount() + target:getCount())
	if available < need then
		player:sendCancelMessage(string.format("You need %d gems of the same kind and quality.", need))
		return false
	end

	-- Najpierw nowy gem (gdy nie ma miejsca, nic nie zabieramy), dopiero potem zuzycie.
	local result = Game.createItem(nextId, 1)
	if not result then
		return false
	end
	if player:addItemEx(result) ~= RETURNVALUE_NOERROR then
		result:remove()
		player:sendCancelMessage("You do not have enough room.")
		return false
	end

	if same then
		gem:remove(need)
	else
		local fromGem = math.min(gem:getCount(), need)
		local rest = need - fromGem
		-- najpierw cel: gem uzywany moze byc tym samym obiektem, ktory zaraz zniknie
		if rest > 0 then
			target:remove(rest)
		end
		gem:remove(fromGem)
	end
	effect(player)
	player:sendTextMessage(MESSAGE_INFO_DESCR, string.format("You combine %d gems into a %s.",
		need, SOCKETS.gemName(info.gem, info.tier + 1):lower()))
	return true
end

-- Gem uzyty na przedmiocie: wklada sie w pierwszy wolny socket.
function SOCKETS.insert(player, gem, target)
	local info = SOCKETS.gemOf(gem)
	if not info then
		return false
	end
	if isItem(target) and SOCKETS.gemOf(target) then
		return SOCKETS.combine(player, gem, target)
	end
	if not isCarried(player, gem) then
		player:sendCancelMessage("The gem must be in your inventory.")
		return false
	end
	local problem = targetError(player, target, true)
	if problem then
		player:sendCancelMessage(problem)
		return false
	end

	local entries = SOCKETS.read(target)
	if #entries == 0 then
		player:sendCancelMessage("This item has no sockets.")
		return false
	end
	local free = nil
	for index, entry in ipairs(entries) do
		if entry.empty then
			free = index
			break
		end
	end
	if not free then
		player:sendCancelMessage("This item has no free socket.")
		return false
	end

	entries[free] = {key = info.gem.key, tier = info.tier, gem = info.gem}
	SOCKETS.write(target, entries)
	gem:remove(1)
	effect(player)
	local bonus = SOCKETS.bonusOf(info.gem, info.tier, SOCKETS.categoryOf(ItemType(target:getId())))
	player:sendTextMessage(MESSAGE_INFO_DESCR, string.format("You socket a %s into the %s%s.",
		SOCKETS.gemName(info.gem, info.tier):lower(), target:getName(),
		bonus and (" (" .. string.format(bonus.label, bonus.value) .. ")") or ""))
	SOCKETS.refreshTooltips(player)
	return true
end

-- Gem remover: wyjmuje wszystkie gemy i oddaje je graczowi (do plecaka, a gdy nie ma
-- miejsca - pod nogi, jak zwykle przy player:addItem). Remover sie zuzywa.
function SOCKETS.extract(player, remover, target)
	if not isCarried(player, remover) then
		player:sendCancelMessage("The gem remover must be in your inventory.")
		return false
	end
	local problem = targetError(player, target, true)
	if problem then
		player:sendCancelMessage(problem)
		return false
	end

	local entries = SOCKETS.read(target)
	local returned = {}
	for index, entry in ipairs(entries) do
		if not entry.empty and entry.gem and entry.gem.ids[entry.tier] then
			returned[#returned + 1] = entry
			entries[index] = {empty = true}
		end
	end
	if #returned == 0 then
		player:sendCancelMessage("There are no gems in this item.")
		return false
	end

	SOCKETS.write(target, entries)
	remover:remove(1)
	for _, entry in ipairs(returned) do
		player:addItem(entry.gem.ids[entry.tier], 1)
	end
	effect(player)
	player:sendTextMessage(MESSAGE_INFO_DESCR, string.format("You remove %d %s from the %s.",
		#returned, #returned == 1 and "gem" or "gems", target:getName()))
	SOCKETS.refreshTooltips(player)
	return true
end

-- Dluto: dodaje pusty socket do limitu typu. Pusty socket nie zmienia "mods", wiec
-- wolno go dodac takze do zalozonego przedmiotu.
function SOCKETS.addSocket(player, chisel, target)
	if not isCarried(player, chisel) then
		player:sendCancelMessage("The socket chisel must be in your inventory.")
		return false
	end
	local problem = targetError(player, target, false)
	if problem then
		player:sendCancelMessage(problem)
		return false
	end
	-- skorumpowany przedmiot ma sockety zamrozone (gemy wolno wymieniac)
	if CORRUPTION and CORRUPTION.isCorrupted(target) then
		player:sendCancelMessage("Corrupted items cannot be modified.")
		return false
	end

	local entries = SOCKETS.read(target)
	local limit = SOCKETS.maxSockets(ItemType(target:getId()))
	if #entries >= limit then
		player:sendCancelMessage(string.format("This item already has the maximum number of sockets (%d).", limit))
		return false
	end

	entries[#entries + 1] = {empty = true}
	SOCKETS.write(target, entries)
	chisel:remove(1)
	effect(player)
	player:sendTextMessage(MESSAGE_INFO_DESCR, string.format("The %s now has %d %s.",
		target:getName(), #entries, #entries == 1 and "socket" or "sockets"))
	SOCKETS.refreshTooltips(player)
	return true
end

-- === drop ===

local function weightedIndex(weights)
	local total = 0
	for _, weight in ipairs(weights) do
		total = total + weight
	end
	if total <= 0 then
		return 1
	end
	local roll = math.random(total)
	for index, weight in ipairs(weights) do
		roll = roll - weight
		if roll <= 0 then
			return index
		end
	end
	return #weights
end

-- Liczba socketow swiezo wylosowanego przedmiotu. tier = stopien rzadkosci z RARITY.roll.
-- Nie rusza przedmiotu, ktory juz ma sockety.
function SOCKETS.rollSockets(item, tier)
	if not SOCKETS.canSocket(item) or SOCKETS.count(item) > 0 then
		return 0
	end
	local chances = SOCKETS.dropSockets[tier] or SOCKETS.dropSockets[0]
	local count = math.min(weightedIndex(chances) - 1, SOCKETS.maxSockets(ItemType(item:getId())))
	if count <= 0 then
		return 0
	end
	local entries = {}
	for i = 1, count do
		entries[i] = {empty = true}
	end
	SOCKETS.write(item, entries)
	return count
end

function SOCKETS.rollGemTier(ilvl)
	local weights = SOCKETS.gemTierWeights[1].weights
	for _, entry in ipairs(SOCKETS.gemTierWeights) do
		if entry.ilvl <= (ilvl or 1) then
			weights = entry.weights
		end
	end
	return weightedIndex(weights)
end

-- Gemy i narzedzia z zabitego potwora. Zwraca liste przedmiotow bez rodzica
-- (SCRAP.dropMonsterLoot rozklada je na ziemi razem z reszta lootu).
function SOCKETS.rollDrops(monster)
	local items = {}
	local mType = monster and monster:getType()
	if not mType or monster:getMaster() or mType:experience() <= 0 then
		return items
	end

	local function add(id)
		local item = Game.createItem(id, 1)
		if item then
			items[#items + 1] = item
		end
	end

	if math.random(10000) <= SOCKETS.gemDropChance then
		local gem = SOCKETS.gems[math.random(#SOCKETS.gems)]
		add(gem.ids[SOCKETS.rollGemTier(RARITY.monsterItemLevel(mType))])
	end
	if math.random(10000) <= SOCKETS.chiselDropChance then
		add(SOCKETS.chiselId)
	end
	if math.random(10000) <= SOCKETS.removerDropChance then
		add(SOCKETS.removerId)
	end
	return items
end
