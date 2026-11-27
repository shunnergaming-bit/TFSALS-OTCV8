-- Efekty runiczne (notes/24-efekty-runiczne.md): warstwy obrazkow i efektow rysowane przez
-- klienta pod i nad postacia. Serwer: lib/core/runeeffects.lua, opcode 72.
--
-- Outfit niesie tylko id efektu (pole runeeffect). Definicje warstw i lista odblokowanych
-- efektow przychodza tutaj i ida do C++ przez g_game.addRuneEffectLayer. Starszy exe nie ma
-- tych funkcji - wtedy modul tylko trzyma dane, a okno outfitow nie pokazuje zakladki.

local OPCODE = 72
local TEXTURE_DIR = '/images/runeeffects/'

local definitions = {} -- id -> {name = , layers = {...}}
local incoming = nil   -- definicje w trakcie odbierania (begin -> def... -> done)
local owned = {}       -- id odblokowanych efektow, rosnaco

local function supported()
  return g_game.addRuneEffectLayer ~= nil and g_game.clearRuneEffects ~= nil
end

local function number(value, default, min, max)
  value = tonumber(value) or default
  if value < min then return min end
  if value > max then return max end
  return value
end

-- Serwerowi nie ufamy na slowo: nazwa pliku tylko z bezpiecznych znakow, liczby w zakresach.
local function applyDefinition(id, definition)
    for _, layer in ipairs(definition.layers) do
      local texture = ''
      if type(layer.texture) == 'string' and layer.texture:match('^[%w_%-]+$') then
        texture = TEXTURE_DIR .. layer.texture
      end
      local color = ''
      if type(layer.color) == 'string' and layer.color:match('^#%x%x%x%x%x%x$') then
        color = layer.color
      end
      local effect = number(layer.effect, 0, 0, 65535)
      if texture ~= '' or effect > 0 then
        g_game.addRuneEffectLayer(id, texture, effect,
          number(layer.x, 0, -256, 256), number(layer.y, 0, -256, 256),
          number(layer.speed, 0, -10, 10), number(layer.scale, 1, 0.01, 20),
          number(layer.opacity, 1, 0, 1), color,
          number(layer.flicker, 0, 0, 1), number(layer.shift, 0, 0, 1),
          number(layer.order, 0, -100, 100), layer.front ~= true)
      end
    end
end

local function applyDefinitions()
  if not supported() then return end
  g_game.clearRuneEffects()
  for id, definition in pairs(definitions) do
    applyDefinition(id, definition)
  end
end

local function readLayers(list)
  local layers = {}
  for index, layer in ipairs(list) do
    if index > 16 then break end
    if type(layer) == 'table' then
      layers[#layers + 1] = layer
    end
  end
  return layers
end

local function setOwned(list)
  owned = {}
  if type(list) ~= 'table' then return end
  for _, id in ipairs(list) do
    id = tonumber(id)
    if id and definitions[id] then
      owned[#owned + 1] = id
    end
  end
  table.sort(owned)
end

local function onOpcode(protocol, opcode, buffer)
  local ok, data = pcall(json.decode, buffer)
  if not ok or type(data) ~= 'table' then return end

  if data.action == 'begin' then
    incoming = {}
  elseif data.action == 'def' then
    local id = tonumber(data.id)
    if incoming and id and id >= 1 and id <= 999 and type(data.layers) == 'table' then
      incoming[id] = {name = tostring(data.name or ('Rune ' .. id)), layers = readLayers(data.layers)}
    end
  elseif data.action == 'add' then
    -- efekt zlozony z kilku czarow naraz: serwer dosyla jedna definicje w trakcie gry. Tylko nowe id -
    -- warstw raz dodanych w C++ nie da sie podmienic bez czyszczenia wszystkich.
    local id = tonumber(data.id)
    if id and id >= 1 and id <= 999 and type(data.layers) == 'table' then
      local definition = {name = tostring(data.name or ('Rune ' .. id)), layers = readLayers(data.layers)}
      if incoming then
        incoming[id] = definition -- pelna synchronizacja w toku: trafi do klienta razem z reszta
      elseif not definitions[id] then
        definitions[id] = definition
        if supported() then
          applyDefinition(id, definition)
        end
      end
    end
  elseif data.action == 'done' then
    if incoming then
      definitions = incoming
      incoming = nil
      applyDefinitions()
    end
    setOwned(data.list)
  elseif data.action == 'owned' then
    setOwned(data.list)
  end
end

local function requestSync()
  local protocol = g_game.getProtocolGame()
  if protocol and g_game.isOnline() then
    protocol:sendExtendedOpcode(OPCODE, json.encode({action = 'sync'}))
  end
end

local function onGameStart()
  requestSync()
end

local function onGameEnd()
  owned = {}
  incoming = nil
end

function init()
  ProtocolGame.registerExtendedOpcode(OPCODE, onOpcode)
  connect(g_game, {onGameStart = onGameStart, onGameEnd = onGameEnd})
  if g_game.isOnline() then
    requestSync()
  end
end

function terminate()
  ProtocolGame.unregisterExtendedOpcode(OPCODE)
  disconnect(g_game, {onGameStart = onGameStart, onGameEnd = onGameEnd})
end

-- API dla okna outfitow --------------------------------------------------------------

-- Czy ten klient i ten serwer obsluguja efekty runiczne w outficie.
function isAvailable()
  return supported() and GameRuneEffects ~= nil and g_game.getFeature(GameRuneEffects)
end

-- Lista odblokowanych efektow w formacie list okna outfitow: { {id, nazwa}, ... }.
function getOwnedList()
  local list = {}
  for _, id in ipairs(owned) do
    list[#list + 1] = {id, definitions[id].name}
  end
  return list
end

function getName(id)
  return definitions[id] and definitions[id].name or nil
end
