-- Czary z czasem rzucania (cast time). Nad kazda postacia, ktora wlasnie laduje czar,
-- wisi nazwa czaru ("Energy Strike") i pasek postepu - takze nad innymi graczami, bo serwer
-- rozsyla pakiet wszystkim, ktorzy castujacego widza.
--
-- Serwer (data/lib/core/casting.lua) przysyla opcode 66:
--   {action = "start", id = <id stwora>, name = "Energy Strike", time = 2000}
--   {action = "cancel", id = ...}  - czar przerwany (ruch, utrata celu)
--   {action = "finish", id = ...}  - czar poszedl
-- "time" to czas, ktory ZOSTAL: kto podejdzie w polowie ladowania, dostanie polowe.
-- Reszte odlicza klient, wiec w trakcie ladowania nie leci ani jeden pakiet.
--
-- Pasek podpina sie do kratki castujacego (tile:setWidget -> Tile::drawWidget), tak
-- samo jak etykiety lootu - dzieki temu trzyma sie postaci takze wtedy, gdy to MY
-- chodzimy i cala mapa przesuwa sie pod kamera. Kratka przyjmuje jeden widget, wiec
-- game_lootlabels pyta nas przez isTileBusy() i na czas ladowania odpuszcza ta kratke.

local OPCODE = 66

-- 'bar' albo 'ring'. Pierscien wokol postaci (cast_ring.png z client/make-castring.py)
-- zostaje w module do przyszlych zastosowan - przelacza go ta jedna stala.
local STYLE = 'bar'

-- Pasek: szerokosc w kratkach, zeby pasowal do postaci niezaleznie od rozmiaru okna.
local BAR_TILES = 0.8
local BAR_MIN_WIDTH = 24
local BAR_HEIGHT = 5
-- Srodek paska trafia dokladnie w polowe wysokosci kratki/postaci.
local BAR_CENTER_Y = 0.5

local LABEL_HEIGHT = 14
local LABEL_GAP = 1
-- Caly blok czaru ma byc o jedna linie wyzej: napis, pasek i odliczanie. Nazwa
-- zostaje bezposrednio nad paskiem zamiast unosic sie nad nim z duza przerwa.
local SPELL_BLOCK_LIFT = LABEL_HEIGHT
local CAST_LABEL_GAP = LABEL_GAP
local TIMER_HEIGHT = 14
local TIMER_GAP = 1

-- Pierscien: srednica w kratkach i o ile kratki wyzej niz srodek kratki (srodek postaci).
local RING_TILES = 2.4
local RING_LIFT = 0.3
-- arkusz klatek: siatka 6x6 po 128 px, klatka 0 = pusty pierscien, ostatnia = pelny
local FRAME_SIZE = 128
local FRAME_COLS = 6
local FRAMES = 36

-- Silnik centruje widget kratki w punkcie "kratka + rozmiar sprite'a" (32 px) i odejmuje
-- marginesy: srodek = kratka + 32 + (marginLeft - marginRight, marginTop - marginBottom).
-- Patrz Tile::drawWidget i game_lootlabels.
local SPRITE_SIZE = 32

local UPDATE_MS = 33
local INSTANT_NAME_MS = 1000

-- Cast bary sa pod kluczem id stwora i sledza jego pozycje. Nazwy czarow natychmiastowych
-- sa pod kluczem kratki i zostaja tam, gdzie czar zostal rzucony.
-- names sa ulozone od najstarszej do najnowszej, wiec najnowszy czar jest na dole.
local casts = {}
local updateEvent = nil

local function posKey(pos)
  return pos.x .. ':' .. pos.y .. ':' .. pos.z
end

-- Ile pikseli ekranu ma jedna kratka. Liczone tak samo jak w game_lootlabels: UIMap
-- wpasowuje mape w swoj prostokat (bez 1 px ramki) i przy keepAspectRatio skaluje
-- jednakowo w obu osiach.
local function tileScreenSize(mapPanel)
  local dimension = mapPanel:getVisibleDimension()
  local rect = mapPanel:getPaddingRect()
  local tsX = (rect.width - 2) / math.max(1, dimension.width)
  local tsY = (rect.height - 2) / math.max(1, dimension.height)
  if mapPanel:isKeepAspectRatioEnabled() then
    local ts = math.min(tsX, tsY)
    tsX, tsY = ts, ts
  end
  return tsX, tsY
end

-- Tile::removeWidget niszczy widget, wiec przy kazdym przepieciu robimy nowy.
-- Castujacy stoi (krok przerywa czar), wiec zdarza sie to rzadko.
local function detach(entry)
  local removedFromTile = false
  if entry.tileKey and entry.position then
    local tile = g_map.getTile(entry.position)
    -- removeWidget() niszczy przypiety widget. Sprawdzamy wlasciciela, bo na tej
    -- samej kratce mogl juz pojawic sie panel lootu albo inny widzet.
    if tile and tile:getWidget() == entry.widget then
      tile:removeWidget()
      removedFromTile = true
    end
  end
  entry.tileKey = nil
  entry.position = nil
  if not removedFromTile and entry.widget and not entry.widget:isDestroyed() then
    entry.widget:destroy()
  end
  entry.widget = nil
end

local function removeCast(id)
  local entry = casts[id]
  if not entry then
    return
  end
  casts[id] = nil
  detach(entry)
end

local function clearCasts()
  for id in pairs(casts) do
    removeCast(id)
  end
  casts = {}
end

local function attach(entry, mapPanel, tile, pos)
  detach(entry)
  entry.widget = g_ui.createWidget(STYLE == 'ring' and 'CastRing' or 'CastBar', mapPanel)
  entry.widget:getChildById('text'):setText(entry.text or '')
  if STYLE == 'bar' then
    local showBar = entry.showBar ~= false
    entry.widget:getChildById('back'):setVisible(showBar)
    entry.widget:getChildById('timer'):setVisible(showBar)
  end
  tile:setWidget(entry.widget)
  entry.tileKey = posKey(pos)
  entry.position = {x = pos.x, y = pos.y, z = pos.z}
end

-- Ustawia rozmiary, postep i marginesy jednego paska. Marginesy licza sie od kratki,
-- wiec przeliczamy je przy kazdej klatce - wielkosc kratki zmienia sie po kazdej
-- zmianie ukladu okien.
local function layoutEntry(entry, tsX, tsY, progress, remainingMs)
  local widget = entry.widget
  local text = widget:getChildById('text')
  local lineCount = math.max(1, entry.names and #entry.names or 1)
  local labelBlockHeight = lineCount * LABEL_HEIGHT
  text:setHeight(labelBlockHeight)
  local textWidth = text:getTextSize().width + 4

  if STYLE == 'ring' then
    local size = math.floor(math.max(tsX, tsY) * RING_TILES)
    local ring = widget:getChildById('ring')
    ring:setWidth(size)
    ring:setHeight(size)

    local frame = math.floor(progress * FRAMES)
    if frame > FRAMES - 1 then frame = FRAMES - 1 end
    ring:setImageClip({x = (frame % FRAME_COLS) * FRAME_SIZE,
      y = math.floor(frame / FRAME_COLS) * FRAME_SIZE,
      width = FRAME_SIZE, height = FRAME_SIZE})

    local header = labelBlockHeight + LABEL_GAP
    widget:setWidth(math.max(size, textWidth))
    widget:setHeight(header + size)
    widget:setMarginRight(math.floor(SPRITE_SIZE - tsX / 2))
    -- srodek pierscienia (nie calego kontenera) ma wypasc na srodku postaci
    widget:setMarginBottom(math.floor(SPRITE_SIZE - tsY / 2 + tsY * RING_LIFT + header / 2))
    return
  end

  -- Nazwy czarow natychmiastowych nie maja paska ani timera. Nadal pojawiaja
  -- sie tuz nad srodkiem postaci, w tym samym miejscu co nazwa ladowanego czaru.
  if entry.showBar == false then
    widget:setWidth(textWidth)
    widget:setHeight(labelBlockHeight)
    widget:setMarginRight(math.floor(SPRITE_SIZE - tsX / 2))
    local nameCenterY = tsY * BAR_CENTER_Y - LABEL_GAP - SPELL_BLOCK_LIFT
      - labelBlockHeight / 2
    widget:setMarginBottom(math.floor(SPRITE_SIZE - nameCenterY))
    return
  end

  local barWidth = math.max(math.floor(tsX * BAR_TILES), BAR_MIN_WIDTH)
  local back = widget:getChildById('back')
  local timer = widget:getChildById('timer')
  back:setWidth(barWidth)
  back:setHeight(BAR_HEIGHT)
  back:setMarginTop(CAST_LABEL_GAP)
  back:getChildById('fill'):setWidth(math.floor((barWidth - 2) * progress))

  -- Zaokraglamy w gore do dziesiatej sekundy, zeby 0.0 s nie pojawilo sie przed
  -- faktycznym zakonczeniem castu. Aktualizacja co 33 ms daje stabilne kroki 0.1 s.
  local remainingTenths = math.max(1, math.ceil(math.max(0, remainingMs or 0) / 100))
  timer:setText(string.format('%.1f s', remainingTenths / 10))
  local timerWidth = timer:getTextSize().width + 4
  timer:setWidth(timerWidth)

  -- Kolejnosc w kontenerze: nazwa, pasek, timer. Wyliczamy polozenie calego
  -- kontenera tak, aby srodek samego paska wypadal na srodku postaci.
  local height = labelBlockHeight + CAST_LABEL_GAP + BAR_HEIGHT + TIMER_GAP + TIMER_HEIGHT
  widget:setWidth(math.max(barWidth, textWidth, timerWidth))
  widget:setHeight(height)
  widget:setMarginRight(math.floor(SPRITE_SIZE - tsX / 2))
  local castCenterY = tsY * BAR_CENTER_Y - SPELL_BLOCK_LIFT
  local widgetTopY = castCenterY - labelBlockHeight - CAST_LABEL_GAP
    - BAR_HEIGHT / 2
  local widgetCenterY = widgetTopY + height / 2
  widget:setMarginBottom(math.floor(SPRITE_SIZE - widgetCenterY))
end

local function update()
  local mapPanel = modules.game_interface and modules.game_interface.getMapPanel()
  local localPlayer = g_game.getLocalPlayer()
  if not mapPanel or not localPlayer then
    return
  end

  local tsX, tsY = tileScreenSize(mapPanel)
  local floor = localPlayer:getPosition().z
  local now = g_clock.millis()

  for id, entry in pairs(casts) do
    if not entry.showBar and entry.names then
      while entry.names[1] and entry.names[1].endsAt <= now do
        table.remove(entry.names, 1)
      end
      if #entry.names == 0 then
        removeCast(id)
      else
        local lines = {}
        for index, spell in ipairs(entry.names) do
          lines[index] = spell.text
        end
        entry.text = table.concat(lines, '\n')
        entry.endsAt = entry.names[#entry.names].endsAt
        if entry.widget and not entry.widget:isDestroyed() then
          entry.widget:getChildById('text'):setText(entry.text)
        end
      end
    end

    if casts[id] then
      local total = entry.endsAt - entry.startedAt
      local progress = total > 0 and (now - entry.startedAt) / total or 1
      if progress >= 1 then
        -- serwer i tak przysle "finish", ale pasek nie ma po co czekac na pakiet
        removeCast(id)
      else
        if progress < 0 then progress = 0 end
        local creature = not entry.fixedPosition and g_map.getCreatureById(id) or nil
        local pos = entry.fixedPosition or (creature and creature:getPosition())
        local tile = pos and pos.z == floor and g_map.getTile(pos) or nil
        if not tile then
          -- castujacy zszedl z ekranu albo na inne pietro: chowamy pasek, ale wpis
          -- zostaje - gdy wroci w pole widzenia, pasek wroci razem z nim
          detach(entry)
        else
          if entry.tileKey ~= posKey(pos) or not entry.widget or entry.widget:isDestroyed() then
            attach(entry, mapPanel, tile, pos)
          end
          layoutEntry(entry, tsX, tsY, progress, entry.endsAt - now)
        end
      end
    end
  end

  if next(casts) == nil and updateEvent then
    removeEvent(updateEvent)
    updateEvent = nil
  end
end

local function startCast(id, name, time, text)
  id = tonumber(id)
  time = tonumber(time)
  if not id or not time or time <= 0 then
    return
  end

  removeCast(id)
  local now = g_clock.millis()
  -- napis nad paskiem to nazwa czaru; serwer moze podac wlasny tekst (pole "text")
  local label = text or name or ''
  casts[id] = {startedAt = now, endsAt = now + time, name = name, showBar = true,
    names = {{text = label, endsAt = now + time}}, text = label}

  if not updateEvent then
    updateEvent = cycleEvent(update, UPDATE_MS)
  end
  update()
end

local function showSpellName(id, name, time)
  id = tonumber(id)
  if not id then
    return
  end

  local castEntry = casts[id]
  if castEntry and castEntry.showBar then
    -- Czar z cast time wysyla najpierw "start"; jego etykieta i pasek juz istnieja.
    return
  end

  local creature = g_map.getCreatureById(id)
  local position = creature and creature:getPosition()
  if not position then
    return
  end

  position = {x = position.x, y = position.y, z = position.z}
  local entryKey = 'spell:' .. posKey(position)
  local entry = casts[entryKey]

  local duration = tonumber(time) or INSTANT_NAME_MS
  local now = g_clock.millis()
  local spell = {text = name or '', endsAt = now + duration}
  if entry then
    table.insert(entry.names, spell)
    local lines = {}
    for index, visibleSpell in ipairs(entry.names) do
      lines[index] = visibleSpell.text
    end
    entry.text = table.concat(lines, '\n')
    entry.endsAt = spell.endsAt
    if entry.widget and not entry.widget:isDestroyed() then
      entry.widget:getChildById('text'):setText(entry.text)
    end
  else
    casts[entryKey] = {startedAt = now, endsAt = spell.endsAt, name = name,
      names = {spell}, text = spell.text, showBar = false, fixedPosition = position}
  end

  if not updateEvent then
    updateEvent = cycleEvent(update, UPDATE_MS)
  end
  update()
end

-- Czy na tej kratce trwa wlasnie ladowanie czaru. Pyta o to game_lootlabels: kratka
-- przyjmuje jeden widget, wiec etykiety lootu ustepuja paskowi na te pare sekund.
function isTileBusy(pos)
  if not pos then
    return false
  end
  local key = posKey(pos)
  for _, entry in pairs(casts) do
    if entry.tileKey == key then
      return true
    end
  end
  return false
end

-- Nazwa czaru, ktory laduje dany stwor (nil, gdy nic nie laduje).
function getCastName(id)
  local entry = casts[tonumber(id) or 0]
  return entry and entry.name
end

function onCastOpcode(protocol, opcode, buffer)
  local ok, data = pcall(json.decode, buffer)
  if not ok or type(data) ~= 'table' then
    return
  end

  if data.action == 'start' then
    startCast(data.id, data.name, data.time, data.text)
  elseif data.action == 'spell' then
    showSpellName(data.id, data.name, data.time)
  else
    -- "cancel" i "finish" zdejmuja pasek tak samo; roznice widac po komunikacie
    -- i efekcie, ktore wysyla serwer
    removeCast(tonumber(data.id) or 0)
  end
end

function onGameEnd()
  clearCasts()
  if updateEvent then
    removeEvent(updateEvent)
    updateEvent = nil
  end
end

function init()
  g_ui.importStyle('castbar')
  connect(g_game, {onGameEnd = onGameEnd})
  ProtocolGame.registerExtendedOpcode(OPCODE, onCastOpcode)
  if STYLE == 'ring' then
    g_textures.preload('/images/game/castbar/cast_ring')
  end
end

function terminate()
  disconnect(g_game, {onGameEnd = onGameEnd})
  ProtocolGame.unregisterExtendedOpcode(OPCODE)
  onGameEnd()
end
