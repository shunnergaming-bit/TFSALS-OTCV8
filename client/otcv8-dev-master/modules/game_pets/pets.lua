-- Okno Set Pet (prosba usera 25.11.2026): wybor latajacego peta rysowanego przy postaci.
-- Otwiera sie z menu postaci (pozycja Set Pet pod Set Outfit, game_interface). Liste posiadanych
-- petow i noszonego peta trzyma serwer (lib/core/pets.lua, opcode 76) - klient tylko prosi:
--   -> {action = "list"}            <- {action = "list", pets = {{id, name, looktype}, ...}, current = id, message = tekst albo nil}
--   -> {action = "set", id = N}     (0 = bez peta); odpowiedz to znowu "list"
--   -> {action = "autoloot", enabled = bool, minRarity = N, kinds = {"weapons", ...}}   (bez odpowiedzi)
-- "list" niesie tez autoloot = {enabled, minRarity, range, rarities = {{id, name}}, kinds = {{key, name, on}}}.
-- Klik w kafel tylko zaznacza; peta zaklada dopiero Confirm (albo dwuklik / Enter). Okno buduje sie
-- raz, przy otwarciu - odpowiedz na "set" niczego nie przebudowuje, wiec lista nie skacze na gore.
-- Autoloot Settings (na lewo od Confirm) poszerza okno w lewo o panel ustawien; zapisuje je Confirm.
-- Samego peta rysuje klient z pola wings outfitu (Outfit::draw), bez udzialu tego modulu.
local OPCODE = 76

-- Podglad stwora w UI (DrawQueue::correctOutfit) wpisuje w widzet pole 64x64 px: kratke postaci
-- i po 32 px w lewo i w gore od niej. Outfity petow maja plotno 3x3 z rysunkiem daleko poza srodkiem
-- tego pola, wiec bez poprawki podglad wypada w lewym gornym rogu. Ponizej srodek rysunku kazdego
-- peta w tym polu (kierunek S, wszystkie klatki, piksele z alfa >= 64) - pomiar z Tibia.spr,
-- opis w notes/32-pety.md. Nowy pet bez wpisu dostaje wartosc srednia.
local PREVIEW_BOX = 64
local PREVIEW_CENTER = {
  [10643] = {6, 7}, [10644] = {12, 8}, [10647] = {8, 8}, [10652] = {14, 1}, [10653] = {12, 6},
  [10654] = {12, 6}, [10655] = {14, 1}, [10656] = {8, -4}, [10657] = {8, -4}, [10658] = {16, 11},
  [10685] = {10, 15}, [10686] = {10, 15}, [10687] = {10, 4}, [10688] = {10, 4}, [10876] = {7, 10},
  [10877] = {4, 5}, [10972] = {6, -2}, [10973] = {6, -2}, [10986] = {11, -2}, [10987] = {11, -2},
}
local DEFAULT_CENTER = {10, 4}

-- Srodek pola na podglad w kaflu PetCell (128x112, na dole 33 px na nazwe)
local CELL_CENTER = {x = 64, y = 40}

-- O tyle okno rosnie w lewo po kliknieciu Autoloot Settings (panel 200 px + odstep)
local AUTOLOOT_WIDTH = 212

local window
local infoBox
local waiting = false -- kliknieto Set Pet i czekamy na liste z serwera
local selected = 0    -- kafel zaznaczony w oknie (zatwierdza go dopiero Confirm)
local expanded = false     -- panel ustawien autoloota jest rozwiniety
local autolootReady = false -- serwer przyslal ustawienia autoloota (starszy serwer ich nie zna)

local function send(data)
  local protocol = g_game.getProtocolGame()
  if not protocol then
    return false
  end
  protocol:sendExtendedOpcode(OPCODE, json.encode(data))
  return true
end

local function closeInfo()
  if infoBox then
    infoBox:destroy()
    infoBox = nil
  end
end

local function showInfo(text)
  closeInfo()
  infoBox = displayInfoBox(tr('Set Pet'), text)
  infoBox.onDestroy = function(widget)
    if infoBox == widget then
      infoBox = nil
    end
  end
end

function hide()
  if window then
    window:destroy()
    window = nil
  end
  expanded = false
  autolootReady = false
end

-- Wypelnia panel ustawien autoloota danymi z serwera.
local function fillAutoloot(data)
  local panel = window:getChildById('autolootPanel')
  local button = window:getChildById('autolootButton')
  if type(data) ~= 'table' then
    button:setVisible(false)
    return
  end
  autolootReady = true
  panel:getChildById('autolootEnabled'):setChecked(data.enabled ~= false)
  panel:getChildById('autolootInfo'):setText(tr('Your active pet picks up your own loot within %d tiles when you have room for it.',
    tonumber(data.range) or 4))

  local combo = panel:getChildById('autolootRarity')
  combo:clearOptions()
  for _, rarity in ipairs(type(data.rarities) == 'table' and data.rarities or {}) do
    if type(rarity) == 'table' and type(rarity.id) == 'number' then
      combo:addOption(tostring(rarity.name or rarity.id), rarity.id)
    end
  end
  combo:setCurrentOptionByData(tonumber(data.minRarity) or 0, true)

  local kinds = panel:getChildById('autolootKinds')
  kinds:destroyChildren()
  for _, kind in ipairs(type(data.kinds) == 'table' and data.kinds or {}) do
    if type(kind) == 'table' and type(kind.key) == 'string' then
      local box = g_ui.createWidget('CheckBox', kinds)
      box:setText(tostring(kind.name or kind.key))
      box:setChecked(kind.on == true)
      box.kindKey = kind.key
    end
  end
end

-- Stan panelu jako zadanie dla serwera.
local function autolootRequest()
  local panel = window:getChildById('autolootPanel')
  local option = panel:getChildById('autolootRarity'):getCurrentOption()
  local kinds = {}
  for _, box in ipairs(panel:getChildById('autolootKinds'):getChildren()) do
    if box.kindKey and box:isChecked() then
      kinds[#kinds + 1] = box.kindKey
    end
  end
  return {
    action = 'autoloot',
    enabled = panel:getChildById('autolootEnabled'):isChecked(),
    minRarity = option and tonumber(option.data) or 0,
    kinds = kinds,
  }
end

-- Przycisk Autoloot Settings: rozwija albo zwija panel ustawien. Okno rosnie w LEWO - prawa
-- krawedz (i lista petow) zostaje w miejscu.
function toggleAutoloot()
  if not window or not autolootReady then
    return
  end
  expanded = not expanded
  local shift = expanded and AUTOLOOT_WIDTH or -AUTOLOOT_WIDTH
  local position = window:getPosition()
  window:breakAnchors()
  window:setWidth(window:getWidth() + shift)
  window:setPosition({x = math.max(0, position.x - shift), y = position.y})
  local margin = expanded and AUTOLOOT_WIDTH or 0
  window:getChildById('hint'):setMarginLeft(margin)
  window:getChildById('petList'):setMarginLeft(margin)
  window:getChildById('autolootPanel'):setVisible(expanded)
end

-- Dla innych okien (sklep): przesuwa widzet UICreature z outfitem peta tak, zeby rysunek wypadl
-- w srodku wlasnego pola widzetu. Zwraca false dla looktype'u, ktory nie jest petem (nic nie rusza).
function alignPreview(widget, looktype)
  local center = PREVIEW_CENTER[looktype]
  if not center or not widget then
    return false
  end
  local width, height = widget:getWidth(), widget:getHeight()
  if width <= 0 or height <= 0 then
    return false
  end
  local scale = math.min(width, height) / PREVIEW_BOX
  local dx = math.floor(width / 2 - center[1] * scale + 0.5)
  local dy = math.floor(height / 2 - center[2] * scale + 0.5)
  widget:setMarginLeft(widget:getMarginLeft() + dx)
  widget:setMarginTop(widget:getMarginTop() + dy)
  widget:setMarginBottom(widget:getMarginBottom() - dy)
  return true
end

-- Podglad w kaflu okna Set Pet: widzet 64x64 (skala 1:1) zakotwiczony w lewym gornym rogu kafla.
local function placeInCell(creature, looktype)
  local center = PREVIEW_CENTER[looktype] or DEFAULT_CENTER
  creature:setMarginLeft(CELL_CENTER.x - center[1])
  creature:setMarginTop(CELL_CENTER.y - center[2])
end

local function mark()
  if not window then
    return
  end
  for _, cell in ipairs(window:getChildById('petList'):getChildren()) do
    cell:setOn(cell.petId == selected)
  end
end

local function choose(id)
  selected = id
  mark()
end

-- Zapisuje ustawienia autoloota, zaklada zaznaczonego peta (0 = zdejmuje) i zamyka okno.
function confirm()
  if not window then
    return
  end
  if autolootReady then
    send(autolootRequest())
  end
  send({action = 'set', id = selected})
  hide()
end

local function addCell(list, id, name, looktype)
  local cell = g_ui.createWidget('PetCell', list)
  cell:setId('pet' .. id)
  cell.petId = id
  cell:getChildById('name'):setText(name)
  local creature = cell:getChildById('creature')
  if looktype then
    creature:setOutfit({type = looktype})
    creature:setAnimate(true)
    placeInCell(creature, looktype)
  else
    creature:setVisible(false)
  end
  cell.onClick = function()
    choose(id)
  end
  cell.onDoubleClick = function()
    choose(id)
    confirm()
  end
  return cell
end

local function open(pets, current, autoloot)
  hide()
  window = g_ui.displayUI('pets')
  fillAutoloot(autoloot)
  local list = window:getChildById('petList')
  addCell(list, 0, tr('No pet'), nil)
  for _, pet in ipairs(pets) do
    if type(pet) == 'table' and type(pet.id) == 'number' and type(pet.looktype) == 'number' then
      addCell(list, pet.id, tostring(pet.name or ''), pet.looktype)
    end
  end
  choose(current)
  window:show()
  window:raise()
  window:focus()
end

local function onOpcode(protocol, opcode, buffer)
  local ok, data = pcall(json.decode, buffer)
  if not ok or type(data) ~= 'table' or data.action ~= 'list' then
    return
  end
  if type(data.message) == 'string' and data.message ~= '' then
    showInfo(data.message)
  end
  -- Odpowiedz na "set" (po Confirm okno jest juz zamkniete): nic nie otwieramy ani nie przebudowujemy.
  if not waiting then
    return
  end
  waiting = false
  local pets = type(data.pets) == 'table' and data.pets or {}
  if #pets == 0 then
    hide()
    showInfo(tr('You do not have any pets yet. You can get one in the Shop.'))
    return
  end
  open(pets, tonumber(data.current) or 0, data.autoloot)
end

-- Wolane z menu postaci (game_interface): pyta serwer o liste, okno otwiera sie po odpowiedzi.
function show()
  if not g_game.isOnline() then
    return
  end
  closeInfo()
  waiting = send({action = 'list'})
end

local function onGameEnd()
  waiting = false
  hide()
  closeInfo()
end

function init()
  ProtocolGame.registerExtendedOpcode(OPCODE, onOpcode)
  connect(g_game, {onGameEnd = onGameEnd})
end

function terminate()
  ProtocolGame.unregisterExtendedOpcode(OPCODE)
  disconnect(g_game, {onGameEnd = onGameEnd})
  onGameEnd()
end
