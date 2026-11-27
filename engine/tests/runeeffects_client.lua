-- Test modulu klienta game_runeeffects na atrapie OTClienta: to, co wysyla serwer
-- (lib/core/runeeffects.lua), musi po stronie klienta dac komplet warstw z istniejacymi plikami.
--   cd ~/tfs1098/server && lua5.4 tests/runeeffects_client.lua

local MODULE = "../client/otcv8-dev-master/modules/game_runeeffects/runeeffects.lua"
local IMAGES = "../client/otcv8-dev-master/data"

local passed, failed = 0, 0
local function check(label, condition)
	if condition then
		passed = passed + 1
	else
		failed = failed + 1
		print("BLAD: " .. label)
	end
end

-- === serwer: prawdziwa biblioteka, atrapa gracza ===
json = dofile("data/lib/compat/json.lua") or json
dofile("data/lib/core/runeeffects.lua")

local wire = {}
local player = {
	getGroup = function() return {getAccess = function() return true end} end,   -- GM: ma wszystkie efekty
	getStorageValue = function() return -1 end,
	setStorageValue = function() end,
	sendExtendedOpcode = function(_, opcode, text) wire[#wire + 1] = {opcode = opcode, text = text} end,
	getId = function() return 7 end,
}

-- === klient: atrapa silnika ===
local layers, cleared, handler, sentByClient = {}, 0, nil, {}
local online = true
GameRuneEffects = 128
g_game = {
	isOnline = function() return online end,
	getFeature = function(feature) return feature == GameRuneEffects end,
	getProtocolGame = function()
		return {sendExtendedOpcode = function(_, opcode, text) sentByClient[#sentByClient + 1] = {opcode = opcode, text = text} end}
	end,
	clearRuneEffects = function()
		layers = {}
		cleared = cleared + 1
	end,
	addRuneEffectLayer = function(id, texture, effect, x, y, speed, scale, opacity, color, flicker, shift, order, behind)
		layers[id] = layers[id] or {}
		table.insert(layers[id], {texture = texture, effect = effect, x = x, y = y, speed = speed, scale = scale,
			opacity = opacity, color = color, flicker = flicker, shift = shift, order = order, behind = behind})
	end,
}
ProtocolGame = {
	registerExtendedOpcode = function(opcode, callback) handler = {opcode = opcode, callback = callback} end,
	unregisterExtendedOpcode = function() handler = nil end,
}
function connect() end
function disconnect() end

local environment = setmetatable({}, {__index = _G})
local chunk = assert(loadfile(MODULE, "t", environment))
chunk()
environment.init()

check("modul rejestruje opcode serwera", handler and handler.opcode == RUNE_EFFECTS.opcode)
check("po wlaczeniu prosi o definicje", #sentByClient == 1 and json.decode(sentByClient[1].text).action == "sync")

-- prosba klienta trafia do serwera, odpowiedz serwera do klienta
RUNE_EFFECTS.handleOpcode(player, sentByClient[1].text)
for _, message in ipairs(wire) do
	handler.callback(nil, message.opcode, message.text)
end

local count = 0
for _ in pairs(layers) do
	count = count + 1
end
check("klient ma 98 efektow, ma " .. count, count == 98)
check("definicje podmienione jednym ruchem", cleared == 1)

local function exists(resource)
	local file = io.open(IMAGES .. resource .. ".png", "rb")
	if file then
		file:close()
	end
	return file ~= nil
end

for id, definition in pairs(RUNE_EFFECTS.definitions) do
	local got = layers[id] or {}
	check(string.format("efekt %d: %d warstw u klienta, %d na serwerze", id, #got, #definition.layers), #got == #definition.layers)
	for index, layer in ipairs(definition.layers) do
		local seen = got[index]
		if seen then
			if layer.texture then
				check(string.format("efekt %d: sciezka tekstury %s", id, seen.texture), seen.texture == "/images/runeeffects/" .. layer.texture)
				check(string.format("efekt %d: plik %s.png", id, seen.texture), exists(seen.texture))
			end
			check(string.format("efekt %d: przesuniecie", id), seen.x == (layer.x or 0) and seen.y == (layer.y or 0))
			check(string.format("efekt %d: predkosc", id), seen.speed == (layer.speed or 0))
			check(string.format("efekt %d: nad / pod postacia", id), seen.behind == (layer.front ~= true))
			check(string.format("efekt %d: kolejnosc", id), seen.order == (layer.order or 0))
		end
	end
	check(string.format("efekt %d: nazwa w oknie outfitow", id), environment.getName(id) == definition.name)
end

local owned = environment.getOwnedList()
check("lista dla okna outfitow: 98 pozycji", #owned == 98)
check("lista jest rosnaca i zaczyna sie od 1", owned[1] and owned[1][1] == 1 and owned[98] and owned[98][1] == 98)
check("ostatnia pozycja to Blood Rage, Tornado zostal pod 62", owned[98] and owned[98][2] == "Blood Rage" and environment.getName(62) == "Tornado")
check("Cyclone wrocil pod nowym id", environment.getName(51) == "Cyclone" and environment.getName(27) == "Whirlwind")
check("efekty dostepne (klient i serwer z ta funkcja)", environment.isAvailable() == true)

-- smieci z sieci nie psuja stanu
handler.callback(nil, RUNE_EFFECTS.opcode, "{zly json")
handler.callback(nil, RUNE_EFFECTS.opcode, json.encode({action = "def", id = 5000, layers = {}}))
check("smieci nie ruszaja definicji", #environment.getOwnedList() == 98 and environment.getName(31) == "Ouroboros")

-- efekt zlozony dosylany w trakcie gry (akcja "add")
handler.callback(nil, RUNE_EFFECTS.opcode, json.encode({action = "add", id = 800, name = "A + B", layers = {{texture = "1"}, {texture = "2"}}}))
check("add: nowy efekt trafia do klienta", environment.getName(800) == "A + B" and layers[800] ~= nil)
check("add: nie pojawia sie w oknie outfitow", #environment.getOwnedList() == 98)
handler.callback(nil, RUNE_EFFECTS.opcode, json.encode({action = "add", id = 800, name = "Inny", layers = {{texture = "3"}}}))
check("add: istniejacego id nie podmienia", environment.getName(800) == "A + B")
handler.callback(nil, RUNE_EFFECTS.opcode, json.encode({action = "add", id = 5000, name = "X", layers = {{texture = "3"}}}))
check("add: id poza zakresem odrzucone", environment.getName(5000) == nil)

environment.terminate()
check("wyladowanie zdejmuje opcode", handler == nil)

print(string.format("runeeffects_client: %d ok, %d bledow", passed, failed))
os.exit(failed == 0 and 0 or 1)
