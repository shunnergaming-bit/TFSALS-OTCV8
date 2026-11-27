-- Mikstury jak flaszki z PoE (serwer: data/lib/core/potions.lua, opcode 74).
--
-- Dwie rzeczy po stronie klienta:
--   1. Mikstura jest w Tibia.dat przedmiotem "use with", wiec klient wyciagal celownik.
--      Serwer i tak ignoruje cel (pije zawsze ten, kto uzywa), dlatego uzycie idzie od
--      razu: game_interface.startUseWith pyta tutaj useDirectly(). Obejmuje to prawy
--      klik, menu, skroty klawiszowe i pasek akcji - wszystkie koncza w startUseWith.
--      Do serwera leci "use with" na sobie, NIE zwykle "use": Game::playerUseItem
--      odrzuca przedmioty z flaga useable w items.otb ("You cannot use this object").
--   2. Po lyku pole na mikstury (sloty 12 i 14 w oknie ekwipunku) dostaje zegar
--      cooldownu. Czas podaje serwer - klient niczego nie zgaduje.
--
--   3. Skroty klawiszowe pol: akcje "Use left / right potion slot" w oknie Hotkeys
--      (modules/game_hotkeys) wolaja tutaj useSlot(). Domyslnie klawisze 1 i 2.
--
-- Liste mikstur (client id) tez podaje serwer w odpowiedzi na "init", wiec nowa
-- mikstura na serwerze nie wymaga publikacji klienta. Dopoki odpowiedz nie przyjdzie
-- (albo serwer jest starszy), wszystko dziala po staremu, z celownikiem.

local OPCODE = 74
local TICK_MS = 50          -- co ile odswiezamy zegar
local INIT_DELAY_MS = 300   -- prosba o liste zaraz po wejsciu do gry
local INIT_RETRY_MS = 3000  -- jedna powtorka, gdyby odpowiedz nie doszla
local OVERLAY_ID = 'potionCooldown'

local potionIds = {}        -- client id -> true
local potionSlots = {}      -- slot -> true
local cooldowns = {}        -- slot -> {finish = g_clock.millis(), total = ms, event = uchwyt}
local initialized = false
local initEvent = nil

local function send(data)
  local protocol = g_game.getProtocolGame()
  if protocol then
    protocol:sendExtendedOpcode(OPCODE, json.encode(data))
  end
end

-- === uzycie bez celownika ===

function isPotion(thing)
  return thing ~= nil and thing:isItem() and potionIds[thing:getId()] == true
end

-- Wolane z game_interface.startUseWith. true = mikstura, uzycie juz poszlo do serwera
-- (ten sam pakiet, co klikniecie celownikiem w siebie; gdy mikstura nie siedzi w polu
-- na mikstury, serwer odpowiada komunikatem). Dziala tez dla przedmiotu "wirtualnego"
-- ze skrotu klawiszowego - Game::useWith wysyla wtedy uzycie po id.
function useDirectly(thing)
  if not isPotion(thing) then
    return false
  end
  local player = g_game.getLocalPlayer()
  if not player then
    return false
  end
  g_game.useWith(thing, player)
  return true
end

-- === zegar cooldownu ===

local function slotWidget(slot)
  local inventory = modules.game_inventory
  local panel = inventory and inventory.inventoryPanel
  if not panel then
    return nil
  end
  return panel:getChildById('slot' .. slot)
end

local function overlayOf(slot, create)
  local widget = slotWidget(slot)
  if not widget then
    return nil
  end
  local overlay = widget:getChildById(OVERLAY_ID)
  if not overlay and create then
    overlay = g_ui.createWidget('PotionCooldown', widget)
  end
  return overlay
end

local function stopCooldown(slot)
  local entry = cooldowns[slot]
  if entry then
    removeEvent(entry.event)
    cooldowns[slot] = nil
  end
  local overlay = overlayOf(slot, false)
  if overlay then
    overlay:destroy()
  end
end

-- Zdarzenie trzyma swoj uchwyt w `entry`, a przed praca sprawdza, czy wpis dalej
-- jest aktualny - wylogowanie albo nowy cooldown moglo go juz podmienic.
local function tickCooldown(slot, entry)
  if cooldowns[slot] ~= entry then
    return
  end
  entry.event = nil

  local left = entry.finish - g_clock.millis()
  if left <= 0 then
    stopCooldown(slot)
    return
  end

  -- Okno ekwipunku moze jeszcze nie istniec - wtedy zegar pojawi sie, gdy powstanie.
  local overlay = overlayOf(slot, true)
  if overlay then
    overlay:setPercent(math.max(0, math.min(100, 100 - left * 100 / entry.total)))
  end
  entry.event = scheduleEvent(function() tickCooldown(slot, entry) end, TICK_MS)
end

local function startCooldown(slot, ms, total)
  if type(slot) ~= 'number' or type(ms) ~= 'number' or not potionSlots[slot] then
    return
  end
  stopCooldown(slot)
  if ms <= 0 then
    return
  end
  if type(total) ~= 'number' or total < ms then
    total = ms
  end
  local entry = {finish = g_clock.millis() + ms, total = total}
  cooldowns[slot] = entry
  tickCooldown(slot, entry)
end

local function clearCooldowns()
  local slots = {}
  for slot in pairs(cooldowns) do
    slots[#slots + 1] = slot
  end
  for _, slot in ipairs(slots) do
    stopCooldown(slot)
  end
end

-- === skroty klawiszowe pol ===

-- Uzywa mikstury z pola (12 = lewe, 14 = prawe); wolane przez akcje z okna Hotkeys
-- (game_hotkeys/hotkeys_extra.lua). Bierze DOKLADNIE sztuke z pola, a nie "pierwsza
-- taka miksture" jak skrot po id przedmiotu - dwie takie same mikstury w obu polach
-- maja wiec osobne klawisze.
-- W trakcie cooldownu nic nie wysyla: serwer i tak by odmowil, a kazde wcisniecie
-- konczyloby sie komunikatem "not ready yet". Zegar klienta rusza z opoznieniem lacza,
-- wiec nigdy nie konczy sie przed serwerowym.
function useSlot(slot)
  if not g_game.isOnline() or cooldowns[slot] then
    return false
  end
  local player = g_game.getLocalPlayer()
  local item = player and player:getInventoryItem(slot)
  if not item then
    return false
  end
  -- "use with" na sobie dla przedmiotow useable (zwykle "use" serwer odrzuca),
  -- zwykle "use" dla reszty (berserk, mastermind, bullseye)
  if item:isMultiUse() then
    g_game.useWith(item, player)
  else
    g_game.use(item)
  end
  return true
end

-- === serwer ===

local function onOpcode(protocol, opcode, buffer)
  local ok, data = pcall(json.decode, buffer)
  if not ok or type(data) ~= 'table' then
    return
  end

  if data.action == 'init' then
    initialized = true
    potionIds, potionSlots = {}, {}
    for _, id in ipairs(type(data.ids) == 'table' and data.ids or {}) do
      if type(id) == 'number' then
        potionIds[id] = true
      end
    end
    for _, slot in ipairs(type(data.slots) == 'table' and data.slots or {}) do
      if type(slot) == 'number' then
        potionSlots[slot] = true
      end
    end
    clearCooldowns()
    for _, entry in ipairs(type(data.cooldowns) == 'table' and data.cooldowns or {}) do
      if type(entry) == 'table' then
        startCooldown(entry.slot, entry.ms, entry.total)
      end
    end
  elseif data.action == 'cooldown' then
    startCooldown(data.slot, data.ms, data.total)
  end
end

local function requestInit(retry)
  initEvent = nil
  if not g_game.isOnline() or initialized then
    return
  end
  send({action = 'init'})
  if retry then
    initEvent = scheduleEvent(function() requestInit(false) end, INIT_RETRY_MS)
  end
end

local function online()
  removeEvent(initEvent)
  initialized = false
  initEvent = scheduleEvent(function() requestInit(true) end, INIT_DELAY_MS)
end

local function offline()
  removeEvent(initEvent)
  initEvent = nil
  initialized = false
  clearCooldowns()
  potionIds, potionSlots = {}, {}
end

function init()
  g_ui.importStyle('potions')
  ProtocolGame.registerExtendedOpcode(OPCODE, onOpcode)
  connect(g_game, {onGameStart = online, onGameEnd = offline})
  if g_game.isOnline() then
    online()
  end
end

function terminate()
  disconnect(g_game, {onGameStart = online, onGameEnd = offline})
  -- Bezwarunkowo (nie pod flaga ani isOnline): inaczej nastepne logowanie konczy sie
  -- bledem "opcode already registered".
  ProtocolGame.unregisterExtendedOpcode(OPCODE)
  offline()
end
