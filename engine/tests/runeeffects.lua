-- Test lib/core/runeeffects.lua na atrapie gracza: odblokowanie, zakladanie, limit wiadomosci, cooldown,
-- a od 22.11.2026 takze rejestr efektow 14-97 (komplet, stale id, pliki tekstur w drzewie klienta).
--   cd ~/tfs1098/server && lua5.4 tests/runeeffects.lua
json = dofile("data/lib/compat/json.lua") or json
dofile("data/lib/core/runeeffects.lua")

local TEXTURE_DIR = "../client/otcv8-dev-master/data/images/runeeffects/"

local sent, storage = {}, {}
local player = {
	getGroup = function() return {getAccess = function() return false end} end,
	getStorageValue = function(_, key) return storage[key] or -1 end,
	setStorageValue = function(_, key, value) storage[key] = value end,
	sendExtendedOpcode = function(_, opcode, text)
		sent[#sent + 1] = text
		assert(opcode == RUNE_EFFECTS.opcode)
		assert(#text < 8192, "wiadomosc ponad limit 8192 B")
	end,
	getId = function() return 1 end,
	getOutfit = function() return {lookType = 128, lookRuneEffect = storage.worn or 0} end,
	setOutfit = function(_, outfit) storage.worn = outfit.lookRuneEffect end,
}

assert(not RUNE_EFFECTS.has(player, 1))
assert(RUNE_EFFECTS.grant(player, 1) and RUNE_EFFECTS.grant(player, 13))
assert(not RUNE_EFFECTS.grant(player, 500), "nieistniejacy efekt nie moze sie odblokowac")
assert(RUNE_EFFECTS.has(player, 13) and not RUNE_EFFECTS.has(player, 2))
assert(RUNE_EFFECTS.wear(player, 13) and storage.worn == 13 and storage[RUNE_EFFECTS.storageCurrent] == 13)
assert(not RUNE_EFFECTS.wear(player, 2), "nieodblokowanego efektu nie da sie zalozyc")
assert(RUNE_EFFECTS.revoke(player, 13) and storage.worn == 0 and storage[RUNE_EFFECTS.storageCurrent] == -1)
assert(RUNE_EFFECTS.find("ice rune") == 3 and RUNE_EFFECTS.find("7") == 7 and RUNE_EFFECTS.find("nope") == nil)

-- nowy efekt przechodzi te sama droge co stare: odblokowanie, zalozenie, zdjecie
assert(not RUNE_EFFECTS.wear(player, 61))
assert(RUNE_EFFECTS.grant(player, 61) and RUNE_EFFECTS.wear(player, 61) and storage.worn == 61)
assert(RUNE_EFFECTS.wear(player, 0) and storage.worn == 0)
assert(RUNE_EFFECTS.revoke(player, 61) and not RUNE_EFFECTS.has(player, 61))

sent = {}
RUNE_EFFECTS.handleOpcode(player, json.encode({action = "sync"}))
local count, longest, definitions = #sent, 0, 0
for _, text in ipairs(sent) do
	longest = math.max(longest, #text)
	local message = json.decode(text)
	if message.action == "def" then
		definitions = definitions + 1
		assert(#message.layers >= 1 and #message.layers <= 16)
		for _, layer in ipairs(message.layers) do
			assert(layer.texture or layer.effect, "warstwa bez obrazka i bez efektu")
			assert(not layer.texture or layer.texture:match("^[%w_%-]+$"), "niedozwolona nazwa pliku")
		end
	end
end
assert(json.decode(sent[1]).action == "begin" and json.decode(sent[count]).action == "done")
assert(#json.decode(sent[count]).list == 1)
RUNE_EFFECTS.handleOpcode(player, json.encode({action = "sync"}))
assert(#sent == count, "druga prosba w czasie cooldownu nie moze dac odpowiedzi")
RUNE_EFFECTS.handleOpcode(player, "{zly json")
RUNE_EFFECTS.handleOpcode(player, json.encode({action = "nieznana"}))
assert(#sent == count)

-- === rejestr: 13 efektow z Honey + 84 wlasne (14-50 plaskie i mieszane, 51-61 przestrzenne,
-- 62 = lej z 51 w wiekszej skali + wir na ziemi z 27, 63-97 przestrzenne z wlasna ziemia) ===

-- Id sa stale (siedza w storage graczy): efekty 1-13 sa u graczy od 21.11.2026 i nie wolno ich
-- przenumerowac ani przemianowac po cichu.
local honey = {"Arcane Circle", "Fire Seal", "Ice Rune", "Shadow Sigil", "Holy Glyph", "Dual Flame", "Holy Storm",
	"Triple Orbit", "Arcane Burst", "Inferno Vortex", "Void Sigil", "Prismatic Nova", "Astral Seal"}
for id, name in ipairs(honey) do
	assert(RUNE_EFFECTS.definitions[id].name == name, "efekt " .. id .. " zmienil nazwe")
end

local FIRST_OWN, LAST_OWN = 14, 98
local total = 0
for id in pairs(RUNE_EFFECTS.definitions) do
	total = total + 1
	assert(math.type(id) == "integer" and id >= 1 and id <= LAST_OWN, "id poza zakresem 1-" .. LAST_OWN .. ": " .. tostring(id))
end
assert(total == LAST_OWN and definitions == LAST_OWN, "ma byc " .. LAST_OWN .. " efektow, jest " .. total)

-- kazda nazwa jest inna i /rune <nazwa> trafia we wlasciwy efekt
local names = {}
for id, definition in pairs(RUNE_EFFECTS.definitions) do
	local key = definition.name:lower()
	assert(not names[key], "powtorzona nazwa: " .. definition.name)
	names[key] = id
	assert(RUNE_EFFECTS.find(definition.name) == id and RUNE_EFFECTS.find(key:upper()) == id)
	assert(RUNE_EFFECTS.find(tostring(id)) == id)
end

-- Warstwy, ktore nie leza plasko na ziemi (cos stoi, unosi sie, opada albo otacza sylwetke), sa
-- narysowane pod rzut gry i obrocone przestalyby miec sens - nie wolno dac im predkosci.
local upright = {
	["storm-sparks"] = true, ["ember-rise"] = true, ["petal-drift"] = true, ["orrery-rings"] = true,
	["orrery-planets"] = true, ["wraithfire-back"] = true, ["wraithfire-front"] = true, ["hearts-rise"] = true,
	["mana-bubble"] = true, ["spires-back"] = true, ["spires-front"] = true, ["spire-glints"] = true,
	["ravens"] = true, ["fireflies"] = true, ["ritual-floor"] = true, ["ritual-flames"] = true,
	["compass-rose"] = true, ["compass-needle"] = true, ["fortune-pointer"] = true, ["watchers"] = true,
	["coins"] = true, ["consecration"] = true,
	["cyclone-back"] = true, ["cyclone-front"] = true, ["halo-ring"] = true, ["halo-motes"] = true,
	["firering-back"] = true, ["firering-front"] = true, ["icecage-back"] = true, ["icecage-front"] = true,
	["icecage-glints"] = true, ["helix"] = true, ["ascension"] = true, ["thunderstrike"] = true,
	["raincloud"] = true, ["damocles"] = true, ["geyser"] = true, ["runestones-back"] = true, ["runestones-front"] = true,
	["tornado-back"] = true, ["tornado-front"] = true,
	-- 63-97: wszystko, co stoi albo leci, oraz ziemia z rzeczami, ktore maja wysokosc (kepki trawy,
	-- podgrzewacze, nagrobki, kamienie, rurki, paliki, choinki w kuli)
	["blood-rage"] = true,
	["meteor-shower"] = true, ["medusae"] = true, ["void-debris"] = true, ["void-core"] = true, ["earthshatter"] = true,
	["fairy-back"] = true, ["fairy-front"] = true, ["fairy-glow"] = true, ["fairy-moss"] = true,
	["sky-lanterns"] = true, ["lantern-candles"] = true, ["aegis-dome"] = true, ["tesla-back"] = true, ["tesla-front"] = true,
	["tesla-arcs"] = true, ["globe-back"] = true, ["globe-glass"] = true, ["blade-ward"] = true, ["tsunami"] = true,
	["floating-islands"] = true, ["island-craters"] = true, ["stairway"] = true, ["jade-serpent"] = true,
	["pumpkins-back"] = true, ["pumpkins-front"] = true, ["hallow-night"] = true,
	["butterflies"] = true, ["meadow"] = true, ["arcane-tome"] = true, ["cauldron"] = true, ["rift-rim"] = true,
	["rift-shards"] = true, ["koi-leap"] = true, ["chronomancer"] = true, ["celestial"] = true, ["grasping-dead"] = true,
	["graveyard"] = true, ["totems-back"] = true, ["totems-front"] = true, ["totem-spirits"] = true, ["bamboo"] = true,
	["zen-sand"] = true, ["roots-back"] = true, ["roots-front"] = true, ["root-glow"] = true, ["serenade"] = true,
	["arcana"] = true, ["hologram"] = true, ["fireworks"] = true, ["firework-tubes"] = true, ["kraken"] = true,
	["jackpot"] = true, ["balloons"] = true, ["balloon-pegs"] = true, ["braziers-back"] = true, ["braziers-front"] = true,
	["brazier-fire"] = true, ["prism"] = true,
}

-- Efekty przestrzenne 51-61: kazda warstwa poza plaska plama swiatla jest z listy upright, a to,
-- co ma byc przed postacia, naprawde jest nad nia (front) - inaczej sylwetka zaslonilaby polowe rysunku.
for id = 51, 61 do
	local front = false
	for _, layer in ipairs(RUNE_EFFECTS.definitions[id].layers) do
		assert(upright[layer.texture] or layer.texture == "halo-light", "efekt " .. id .. ": warstwa " .. layer.texture .. " spoza listy upright")
		front = front or layer.front == true
	end
	assert(front, "efekt " .. id .. " nie ma warstwy nad postacia")
end

-- 62 Tornado laczy oba rodzaje: lej stoi (upright, blizsza polowka nad postacia), a wir wiatru
-- lezy plasko na ziemi i jako jedyny w tym efekcie sie kreci. Warstwa, ktora ani nie stoi, ani
-- sie nie kreci, bylaby tu pomylka.
do
	local front, spinning = false, 0
	for _, layer in ipairs(RUNE_EFFECTS.definitions[62].layers) do
		local spins = (layer.speed or 0) ~= 0
		assert((upright[layer.texture] == true) ~= spins, "efekt 62: warstwa " .. layer.texture .. " ma stac albo sie krecic")
		spinning = spinning + (spins and 1 or 0)
		front = front or layer.front == true
	end
	assert(front, "efekt 62 nie ma warstwy nad postacia")
	assert(spinning >= 1, "efekt 62 nie ma wiru na ziemi")
end
-- 63-97 (23.11.2026): kazdy efekt to element przestrzenny (warstwa upright nad postacia) plus wlasny
-- efekt pod postacia (zwykle ziemia przesunieta na stopy: x = y = 10). User odrzucil laczenie tekstur
-- istniejacych efektow ("polaczyles aury ktore byly"), wiec zadna tekstura 63-97 nie jest uzywana
-- przez inny efekt. Krecic wolno tylko warstwy plaskie (lista upright nie moze miec predkosci).
do
	local users63 = {}
	for id, definition in pairs(RUNE_EFFECTS.definitions) do
		for _, layer in ipairs(definition.layers) do
			if layer.texture then
				users63[layer.texture] = (users63[layer.texture] or 0) + 1
			end
		end
	end
	for id = 63, 98 do -- 98 Blood Rage (24.11.2026) trzyma sie tych samych zasad
		local definition = RUNE_EFFECTS.definitions[id]
		assert(definition, "brak efektu " .. id)
		local standing, ground = false, false
		for _, layer in ipairs(definition.layers) do
			assert(users63[layer.texture] == 1, "efekt " .. id .. ": tekstura " .. layer.texture .. " jest uzywana takze gdzie indziej")
			standing = standing or (layer.front == true and upright[layer.texture] == true)
			ground = ground or layer.front ~= true          -- ziemia albo dno pod postacia (71: sniezne dno kuli)
		end
		assert(standing, "efekt " .. id .. " nie ma stojacej warstwy nad postacia")
		assert(ground, "efekt " .. id .. " nie ma wlasnej warstwy pod postacia")
	end
end

local allowed = {texture = "string", x = "number", y = "number", speed = "number", scale = "number", opacity = "number",
	color = "string", flicker = "number", shift = "number", order = "number", front = "boolean"}
local limits = {x = 256, y = 256, speed = 10, order = 100}   -- to samo przycina modul klienta

local function pngSize(path)
	local file = io.open(path, "rb")
	if not file then
		return nil
	end
	local head = file:read(24)
	file:close()
	if not head or #head < 24 or head:sub(1, 8) ~= "\137PNG\r\n\26\n" then
		return nil
	end
	return string.unpack(">I4I4", head, 17)
end

local users = {}   -- tekstura -> lista efektow, ktore jej uzywaja
for id = FIRST_OWN, LAST_OWN do
	local definition = RUNE_EFFECTS.definitions[id]
	assert(definition, "brak efektu " .. id)
	assert(definition.name:match("^[%a][%a ']+$"), "nazwa dla gracza ma byc po angielsku, same litery: " .. definition.name)
	assert(#definition.layers >= 1 and #definition.layers <= 16)
	for _, layer in ipairs(definition.layers) do
		for key, value in pairs(layer) do
			assert(allowed[key] == type(value), string.format("efekt %d: pole %s", id, tostring(key)))
			if limits[key] then
				assert(math.abs(value) <= limits[key], string.format("efekt %d: %s poza zakresem", id, key))
			end
		end
		assert(layer.texture and layer.texture:match("^[%w_%-]+$"), "efekt " .. id .. ": warstwa bez wlasnej tekstury")
		for _, key in ipairs({"opacity", "flicker", "shift"}) do
			assert(layer[key] == nil or (layer[key] >= 0 and layer[key] <= 1), "efekt " .. id .. ": " .. key)
		end
		local width, height = pngSize(TEXTURE_DIR .. layer.texture .. ".png")
		assert(width, string.format("efekt %d: brak pliku %s.png w drzewie klienta", id, layer.texture))
		assert(width <= 512 and height <= 512, layer.texture .. ": tekstura ponad 512 px")
		assert(not upright[layer.texture] or (layer.speed or 0) == 0, layer.texture .. ": ta warstwa nie moze sie obracac")
		users[layer.texture] = users[layer.texture] or {}
		users[layer.texture][id] = true
	end
end

-- Efekty maja sie roznic rysunkiem, nie tylko barwa: kazdy ma teksture, ktorej nie ma zaden inny.
for id = FIRST_OWN, LAST_OWN do
	local own = false
	for _, layer in ipairs(RUNE_EFFECTS.definitions[id].layers) do
		local shared = 0
		for _ in pairs(users[layer.texture]) do
			shared = shared + 1
		end
		own = own or shared == 1
	end
	assert(own, "efekt " .. id .. " nie ma zadnej wlasnej tekstury")
end

-- efekty 1-13 tez musza miec swoje pliki (nikt ich nie skasowal przy okazji)
for id = 1, FIRST_OWN - 1 do
	for _, layer in ipairs(RUNE_EFFECTS.definitions[id].layers) do
		assert(not layer.texture or pngSize(TEXTURE_DIR .. layer.texture .. ".png"), "brak pliku " .. tostring(layer.texture))
	end
end

-- Efekty zlozone (24.11.2026): kilka czarow naraz na jednej postaci = jeden efekt z warstw wszystkich.
do
	local online = {player}
	Game = {getPlayers = function() return online end}
	sent = {}
	local combo = RUNE_EFFECTS.compose({52, 21})
	assert(combo and combo >= RUNE_EFFECTS.compositeFirstId and combo <= RUNE_EFFECTS.compositeLastId)
	assert(RUNE_EFFECTS.compose({21, 52}) == combo and RUNE_EFFECTS.compose({21, 52, 21}) == combo, "ta sama para = to samo id")
	assert(RUNE_EFFECTS.compose({21}) == 21 and RUNE_EFFECTS.compose({21, 21}) == 21, "jeden efekt nie potrzebuje zlozonego")
	assert(RUNE_EFFECTS.compose({21, 4000}) == nil, "nieistniejacy efekt")
	assert(#sent == 1, "definicja idzie do graczy raz")
	local message = json.decode(sent[1])
	local expected = #RUNE_EFFECTS.definitions[21].layers + #RUNE_EFFECTS.definitions[52].layers
	assert(message.action == "add" and message.id == combo and #message.layers == expected and #message.layers <= 16)
	assert(message.name == "Consecration + " .. RUNE_EFFECTS.definitions[52].name)
	-- zlozonego nie da sie odblokowac, zalozyc ani znalezc; w pelnej synchronizacji jest
	assert(not RUNE_EFFECTS.grant(player, combo) and not RUNE_EFFECTS.has(player, combo) and RUNE_EFFECTS.find(combo) == nil)
	assert(RUNE_EFFECTS.compose({combo, 21}) == nil, "zlozonych sie nie sklada")
	local big = RUNE_EFFECTS.compose({63, 67, 74, 78, 86, 96})
	assert(big and #RUNE_EFFECTS.definitions[big].layers <= RUNE_EFFECTS.maxLayers, "limit warstw exe")

	-- RUNE_OVERRIDE: dwa czary naraz nosza efekt zlozony, po zgaszeniu jednego zostaje drugi
	dofile("data/lib/core/rune_override.lua")
	storage.worn = 0
	RUNE_OVERRIDE.set(player, "aura:Blessing", 21)
	assert(storage.worn == 21)
	RUNE_OVERRIDE.set(player, "Seraphic Ascension", 52)
	assert(storage.worn == combo, "dwa czary = efekt zlozony")
	RUNE_OVERRIDE.clear(player, "Seraphic Ascension")
	assert(storage.worn == 21)
	RUNE_OVERRIDE.clear(player, "aura:Blessing")
	assert(storage.worn == 0, "wraca wlasny efekt gracza (zaden)")

	-- przebranie warunkiem outfitu (Colossus, dusza): apply nie rusza outfitu, bo setOutfit utrwalilby przebranie
	CONDITION_OUTFIT = 99
	local disguise
	player.hasCondition = function(_, kind, subId) return kind == CONDITION_OUTFIT and subId == disguise end
	disguise = 10113
	storage.worn = 0
	RUNE_OVERRIDE.set(player, "aura:Iron Skin", 14)
	assert(storage.worn == 0, "w przebraniu outfit zostaje nietkniety")
	disguise = nil
	RUNE_OVERRIDE.apply(player)
	assert(storage.worn == 14, "po przebraniu efekt wraca przy nastepnym apply")
	RUNE_OVERRIDE.clear(player, "aura:Iron Skin")
	assert(storage.worn == 0)

	-- /reload global: zlozone przezywaja ponowne wczytanie pliku
	dofile("data/lib/core/runeeffects.lua")
	assert(RUNE_EFFECTS.compose({21, 52}) == combo and RUNE_EFFECTS.definitions[combo].composite)
end

print(string.format("runeeffects ok: %d wiadomosci, %d definicji (w tym %d wlasnych), najdluzsza %d B",
	count, definitions, LAST_OWN - FIRST_OWN + 1, longest))
