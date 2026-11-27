--- Edytor czastek w grze (Ctrl+Alt+P).
---
--- Okno trzyma kopie edytowanego efektu, a nie sama definicje z biblioteki -
--- dopiero "Save" wkleja ja do ParticleEffects (i do particles.json w profilu).
--- "Copy Lua" wypisuje efekt w postaci, ktora wkleja sie wprost do effects.lua;
--- tedy wlasny efekt trafia do wszystkich graczy.
---
--- Wiersze wlasciwosci powstaja raz, z opisu COLUMN_A / COLUMN_B, i tylko
--- przelaczaja wartosci - budowanie ich od nowa przy kazdym kliknieciu w liste
--- emiterow gubilo ustawienie kursora w polach tekstowych.

ParticleEditor = {}

local window = nil
local rows = {}
local currentName = nil
local current = nil
local selectedEmitter = 1
local previewId = nil
local targetMode = 'player'
local updating = false
local applyEvent = nil
local statsEvent = nil

-- Okno jest lekko przezroczyste, zeby bylo widac efekt na postaci pod nim;
-- "See-through" na dole zdejmuje je prawie calkiem na czas ogladania.
local WINDOW_OPACITY = 0.88
local WINDOW_OPACITY_FADED = 0.32

-- Opis pol. group = naglowek sekcji; reszta to wiersze.
--   kind:  number | text | color | choice | bool
--   scope: 'effect' dla pol calego efektu, domyslnie emiter
local SHAPES = {
  {'point', 'point'}, {'circle', 'circle'}, {'square', 'square'}, {'line', 'line'}
}
local DIRECTION_MODES = {
  {'fixed (angle below)', 'fixed'}, {'outward from center', 'outward'}, {'inward to center', 'inward'}
}

local COLUMN_A = {
  {group = 'EFFECT'},
  {key = 'name', label = 'Effect name', kind = 'text', scope = 'effect'},
  {key = 'loop', label = 'Loop effect', kind = 'bool', scope = 'effect'},
  {key = 'interval', label = 'Loop every (ms)', kind = 'number', step = 100, min = 0, scope = 'effect'},

  {group = 'EMITTER'},
  {key = 'name', label = 'Emitter name', kind = 'text'},
  {key = 'enabled', label = 'Enabled', kind = 'bool'},
  {key = 'texture', label = 'Texture', kind = 'choice', options = 'textures'},
  {key = 'follow', label = 'Follow the anchor', kind = 'bool'},
  {key = 'smooth', label = 'Smooth scaling', kind = 'bool'},

  {group = 'EMISSION'},
  {key = 'delay', label = 'Delay (ms)', kind = 'number', step = 50, min = 0},
  {key = 'duration', label = 'Duration (0 = endless)', kind = 'number', step = 100, min = 0},
  {key = 'rate', label = 'Rate (particles/s)', kind = 'number', step = 5, min = 0},
  {key = 'burst', label = 'Burst at start', kind = 'number', step = 1, min = 0},
  {key = 'maxAlive', label = 'Max alive', kind = 'number', step = 10, min = 1},
  {key = 'lifeMin', label = 'Lifetime min (ms)', kind = 'number', step = 50, min = 16},
  {key = 'lifeMax', label = 'Lifetime max (ms)', kind = 'number', step = 50, min = 16},

  {group = 'SPAWN AREA'},
  {key = 'offsetX', label = 'Offset X (px)', kind = 'number', step = 2},
  {key = 'offsetY', label = 'Offset Y (px)', kind = 'number', step = 2},
  {key = 'shape', label = 'Shape', kind = 'choice', options = SHAPES},
  {key = 'areaW', label = 'Area width (px)', kind = 'number', step = 2, min = 0},
  {key = 'areaH', label = 'Area height (px)', kind = 'number', step = 2, min = 0},
  {key = 'edgeOnly', label = 'Edge only', kind = 'bool'},
}

local COLUMN_B = {
  {group = 'MOTION'},
  {key = 'directionMode', label = 'Direction', kind = 'choice', options = DIRECTION_MODES},
  {key = 'direction', label = 'Angle (0 = north)', kind = 'number', step = 15},
  {key = 'spread', label = 'Spread (deg)', kind = 'number', step = 10, min = 0, max = 360},
  {key = 'speedMin', label = 'Speed min (px/s)', kind = 'number', step = 5},
  {key = 'speedMax', label = 'Speed max (px/s)', kind = 'number', step = 5},
  {key = 'accelX', label = 'Acceleration X', kind = 'number', step = 10},
  {key = 'accelY', label = 'Acceleration Y', kind = 'number', step = 10},
  {key = 'gravity', label = 'Gravity (px/s2)', kind = 'number', step = 20},
  {key = 'drag', label = 'Drag (1/s)', kind = 'number', step = 0.5, min = 0},

  {group = 'RENDER'},
  {key = 'sizeMin', label = 'Size min (px)', kind = 'number', step = 1, min = 1},
  {key = 'sizeMax', label = 'Size max (px)', kind = 'number', step = 1, min = 1},
  {key = 'sizeEnd', label = 'End size (x start)', kind = 'number', step = 0.1, min = 0},
  {key = 'color', label = 'Colour', kind = 'color'},
  {key = 'colorEnd', label = 'Colour at end', kind = 'color'},
  {key = 'opacity', label = 'Opacity (0-1)', kind = 'number', step = 0.05, min = 0, max = 1},
  {key = 'fadeIn', label = 'Fade in (0-1)', kind = 'number', step = 0.05, min = 0, max = 1},
  {key = 'fadeOut', label = 'Fade out (0-1)', kind = 'number', step = 0.05, min = 0, max = 1},

  {group = 'ROTATION'},
  {key = 'angleMin', label = 'Start angle min', kind = 'number', step = 15},
  {key = 'angleMax', label = 'Start angle max', kind = 'number', step = 15},
  {key = 'spinMin', label = 'Spin min (deg/s)', kind = 'number', step = 15},
  {key = 'spinMax', label = 'Spin max (deg/s)', kind = 'number', step = 15},
}

local KIND_STYLE = {
  number = 'ParticleNumberRow',
  text = 'ParticleTextRow',
  color = 'ParticleColorRow',
  choice = 'ParticleChoiceRow',
  bool = 'ParticleBoolRow',
}

local TARGETS = {
  {'Player', 'player'},
  {'Player tile', 'tile'},
  {'Tile under cursor', 'cursor'},
  {'Attacked creature', 'target'},
}

-- ------------------------------------------------------------------
-- pomocnicze
-- ------------------------------------------------------------------

local function currentEmitter()
  if not current or not current.emitters then return nil end
  return current.emitters[selectedEmitter]
end

--- Wartosc pola: z efektu albo z emitera, z podmianka na domyslna.
local function valueOf(entry)
  if entry.scope == 'effect' then
    if entry.key == 'name' then return currentName or '' end
    local value = current and current[entry.key]
    if value == nil then
      if entry.kind == 'number' then return 0 end
      if entry.kind == 'bool' then return false end
      return ''
    end
    return value
  end
  local emitter = currentEmitter()
  if not emitter then return nil end
  local value = emitter[entry.key]
  if value == nil then value = ParticleEngine.EMITTER_DEFAULTS[entry.key] end
  return value
end

local function formatNumber(value)
  value = tonumber(value) or 0
  if math.abs(value - math.floor(value + 0.5)) < 0.001 then
    return tostring(math.floor(value + 0.5))
  end
  return string.format('%.2f', value)
end

-- ------------------------------------------------------------------
-- podglad
-- ------------------------------------------------------------------

local function stopPreview()
  if previewId then
    ParticleEngine.stop(previewId, true)
    previewId = nil
  end
end

local function currentAnchor()
  local player = g_game.getLocalPlayer()
  if targetMode == 'cursor' then
    local mapPanel = modules.game_interface.getMapPanel()
    if mapPanel then
      local pos = mapPanel:getPosition(g_window.getMousePosition())
      if pos and pos.x and pos.x < 65535 then return {position = pos} end
    end
  elseif targetMode == 'target' then
    local creature = g_game.getAttackingCreature() or g_game.getFollowingCreature()
    if creature then return {creature = creature} end
  end
  if not player then return nil end
  if targetMode == 'tile' then return {position = player:getPosition()} end
  return {creature = player}
end

local function play()
  stopPreview()
  if not current then return end
  local anchor = currentAnchor()
  if not anchor then return end
  local loop = window and window:getChildById('bottomBar'):getChildById('loopPreview'):isChecked()
  previewId = ParticleEngine.play(current, anchor, {loop = loop})
  if not previewId then
    -- lepiej powiedziec wprost niz zostawic puste liczniki na dole okna
    modules.game_textmessage.displayGameMessage(tr('Particle preview could not start - see the client log'))
  end
end

--- Zmiana w polu: odpalamy podglad z opoznieniem, zeby wpisywanie liczby nie
--- restartowalo efektu przy kazdej cyfrze.
local function scheduleApply()
  if not window or not window:isVisible() then return end
  local live = window:getChildById('bottomBar'):getChildById('liveApply'):isChecked()
  if not live then return end
  if applyEvent then
    removeEvent(applyEvent)
  end
  applyEvent = scheduleEvent(function()
    applyEvent = nil
    play()
  end, 250)
end

-- ------------------------------------------------------------------
-- listy
-- ------------------------------------------------------------------

local function refreshEmitterList()
  if not window then return end
  local list = window:getChildById('emitterList')
  list:destroyChildren()
  if not current then return end
  for index, emitter in ipairs(current.emitters or {}) do
    local item = g_ui.createWidget('ParticleListLabel', list)
    local label = (emitter.name or ('emitter ' .. index))
    if emitter.enabled == false then label = label .. ' (off)' end
    item:setText(index .. '. ' .. label)
    item.emitterIndex = index
    item.onClick = function()
      selectedEmitter = index
      ParticleEditor.refreshFields()
      refreshEmitterList()
    end
    if index == selectedEmitter then
      item:focus()
    end
  end
end

local function refreshEffectList()
  if not window then return end
  local list = window:getChildById('effectList')
  list:destroyChildren()
  for _, name in ipairs(ParticleEffects.list()) do
    local item = g_ui.createWidget('ParticleListLabel', list)
    local text = name
    if ParticleEffects.isModified(name) then
      -- gwiazdka = efekt ma wlasna wersje w particles.json
      text = '* ' .. name
    end
    item:setText(text)
    item.effectName = name
    item.onClick = function() ParticleEditor.selectEffect(name) end
    if name == currentName then
      item:focus()
    end
  end
end

-- ------------------------------------------------------------------
-- budowa pol
-- ------------------------------------------------------------------

local function applyValue(entry, value)
  if entry.scope == 'effect' then
    if entry.key == 'name' then
      currentName = value
      if current then current.name = value end
      refreshEffectList()
    else
      if current then current[entry.key] = value end
    end
  else
    local emitter = currentEmitter()
    if not emitter then return end
    emitter[entry.key] = value
    if entry.key == 'name' or entry.key == 'enabled' then
      refreshEmitterList()
    end
  end
  scheduleApply()
end

local function stepNumber(entry, direction)
  local emitterValue = tonumber(valueOf(entry)) or 0
  local step = entry.step or 1
  local value = emitterValue + step * direction
  if entry.min and value < entry.min then value = entry.min end
  if entry.max and value > entry.max then value = entry.max end
  -- 0.1 + 0.2 w Lua to nie 0.3; zaokraglamy do dwoch miejsc
  value = math.floor(value * 100 + 0.5) / 100
  applyValue(entry, value)
  local row = rows[entry]
  if row then
    updating = true
    row.field:setText(formatNumber(value))
    updating = false
  end
end

local function buildRow(panel, entry)
  local row = g_ui.createWidget(KIND_STYLE[entry.kind], panel)
  row:getChildById('title'):setText(entry.label)
  local field = row:getChildById('field')
  rows[entry] = {row = row, field = field, entry = entry}

  if entry.kind == 'number' then
    field:setValidCharacters('0123456789.-')
    field.onTextChange = function(widget, text)
      if updating then return end
      local value = tonumber(text)
      if value == nil then return end
      if entry.min and value < entry.min then return end
      if entry.max and value > entry.max then return end
      applyValue(entry, value)
    end
    row:getChildById('up').onClick = function() stepNumber(entry, 1) end
    row:getChildById('down').onClick = function() stepNumber(entry, -1) end
  elseif entry.kind == 'text' then
    field.onTextChange = function(widget, text)
      if updating then return end
      applyValue(entry, text)
    end
  elseif entry.kind == 'color' then
    field.onTextChange = function(widget, text)
      if updating then return end
      applyValue(entry, text)
      local swatch = row:getChildById('swatch')
      if text == '' then
        swatch:setBackgroundColor('alpha')
      elseif text:len() >= 7 then
        swatch:setBackgroundColor(text)
      end
    end
  elseif entry.kind == 'choice' then
    local options = entry.options
    if options == 'textures' then
      options = {}
      for _, texture in ipairs(modules.game_particles.getTextures()) do
        table.insert(options, {texture, texture})
      end
    end
    for _, option in ipairs(options) do
      field:addOption(option[1], option[2])
    end
    field.onOptionChange = function(widget, text, data)
      if updating then return end
      applyValue(entry, data or text)
    end
  elseif entry.kind == 'bool' then
    field:setText('')
    field.onCheckChange = function(widget, checked)
      if updating then return end
      applyValue(entry, checked)
    end
  end
  return row
end

local function buildColumn(panel, entries)
  for _, entry in ipairs(entries) do
    if entry.group then
      local label = g_ui.createWidget('ParticleSectionLabel', panel)
      label:setText(entry.group)
    else
      buildRow(panel, entry)
    end
  end
end

function ParticleEditor.refreshFields()
  if not window then return end
  updating = true
  local emitter = currentEmitter()
  for entry, row in pairs(rows) do
    local value = valueOf(entry)
    if entry.kind == 'number' then
      row.field:setText(formatNumber(value))
      row.field:setEnabled(entry.scope == 'effect' or emitter ~= nil)
    elseif entry.kind == 'text' then
      row.field:setText(tostring(value or ''))
    elseif entry.kind == 'color' then
      local text = tostring(value or '')
      row.field:setText(text)
      local swatch = row.row:getChildById('swatch')
      if text:len() >= 7 then
        swatch:setBackgroundColor(text)
      else
        swatch:setBackgroundColor('alpha')
      end
    elseif entry.kind == 'choice' then
      -- drugi argument: bez wywolywania onOptionChange, inaczej odswiezanie
      -- pola zapisywaloby wartosc z powrotem do emitera
      row.field:setCurrentOptionByData(tostring(value or ''), true)
    elseif entry.kind == 'bool' then
      row.field:setChecked(value and true or false)
    end
  end
  updating = false
end

-- ------------------------------------------------------------------
-- efekty
-- ------------------------------------------------------------------

function ParticleEditor.selectEffect(name)
  local def = ParticleEffects.get(name)
  if not def then return end
  currentName = name
  current = ParticleEffects.copy(def)
  current.name = name
  current.emitters = current.emitters or {}
  selectedEmitter = 1
  refreshEffectList()
  refreshEmitterList()
  ParticleEditor.refreshFields()
  scheduleApply()
end

local function freeName(base)
  local name = base
  local index = 1
  while ParticleEffects.get(name) do
    index = index + 1
    name = base .. '_' .. index
  end
  return name
end

local function newEffect()
  local blank = ParticleEffects.get('blank')
  current = blank and ParticleEffects.copy(blank) or {emitters = {}}
  currentName = freeName('custom')
  current.name = currentName
  selectedEmitter = 1
  refreshEffectList()
  refreshEmitterList()
  ParticleEditor.refreshFields()
  scheduleApply()
end

local function cloneEffect()
  if not current then return end
  currentName = freeName(currentName .. '_copy')
  current.name = currentName
  refreshEffectList()
  ParticleEditor.refreshFields()
end

--- Cofa wlasna wersje efektu do postaci z effects.lua (albo przeladowuje zapis).
local function revertEffect()
  if not currentName then return end
  if ParticleEffects.isModified(currentName) and ParticleEffects.isBuiltIn(currentName) then
    ParticleEffects.remove(currentName)
  end
  local def = ParticleEffects.get(currentName)
  if def then
    ParticleEditor.selectEffect(currentName)
  else
    newEffect()
  end
end

local function saveEffect()
  if not current or not currentName or currentName == '' then return end
  ParticleEffects.save(currentName, current)
  refreshEffectList()
  modules.game_textmessage.displayGameMessage(tr('Particle effect saved: ') .. currentName)
end

-- ------------------------------------------------------------------
-- emitery
-- ------------------------------------------------------------------

local function addEmitter()
  if not current then return end
  current.emitters = current.emitters or {}
  table.insert(current.emitters, {
    name = 'emitter ' .. (#current.emitters + 1),
    texture = 'dot', duration = 600, rate = 60,
    lifeMin = 500, lifeMax = 900,
    shape = 'circle', areaW = 20, areaH = 20,
    directionMode = 'outward', spread = 360,
    speedMin = 20, speedMax = 50,
    sizeMin = 8, sizeMax = 14, sizeEnd = 0.4,
    color = '#ffffff',
  })
  selectedEmitter = #current.emitters
  refreshEmitterList()
  ParticleEditor.refreshFields()
  scheduleApply()
end

local function cloneEmitter()
  local emitter = currentEmitter()
  if not emitter then return end
  local copy = ParticleEffects.copy(emitter)
  copy.name = (copy.name or 'emitter') .. ' copy'
  table.insert(current.emitters, selectedEmitter + 1, copy)
  selectedEmitter = selectedEmitter + 1
  refreshEmitterList()
  ParticleEditor.refreshFields()
  scheduleApply()
end

local function removeEmitter()
  if not current or not current.emitters then return end
  if #current.emitters <= 1 then return end
  table.remove(current.emitters, selectedEmitter)
  selectedEmitter = math.min(selectedEmitter, #current.emitters)
  refreshEmitterList()
  ParticleEditor.refreshFields()
  scheduleApply()
end

-- ------------------------------------------------------------------
-- schowek
-- ------------------------------------------------------------------

local function quote(value)
  return "'" .. tostring(value):gsub("'", "\\'") .. "'"
end

--- Efekt w postaci wklejalnej do effects.lua. Pomijamy pola rowne domyslnym -
--- bez tego kazdy emiter to 35 linijek szumu.
local function serializeLua(def, name)
  local lines = {'register({'}
  table.insert(lines, '  name = ' .. quote(name) .. ',')
  if def.loop then
    table.insert(lines, '  loop = true,')
  end
  if (def.interval or 0) > 0 then
    table.insert(lines, '  interval = ' .. formatNumber(def.interval) .. ',')
  end
  table.insert(lines, '  emitters = {')
  for _, emitter in ipairs(def.emitters or {}) do
    local parts = {}
    for _, entry in ipairs({COLUMN_A, COLUMN_B}) do
      for _, field in ipairs(entry) do
        if not field.group and field.scope ~= 'effect' then
          local value = emitter[field.key]
          local default = ParticleEngine.EMITTER_DEFAULTS[field.key]
          if value ~= nil and value ~= default then
            if type(value) == 'string' then
              table.insert(parts, field.key .. ' = ' .. quote(value))
            elseif type(value) == 'boolean' then
              table.insert(parts, field.key .. ' = ' .. tostring(value))
            else
              table.insert(parts, field.key .. ' = ' .. formatNumber(value))
            end
          end
        end
      end
    end
    -- lamiemy po trzy pola w wierszu, zeby dalo sie to czytac
    local chunk = {}
    local buffer = {}
    for index, part in ipairs(parts) do
      table.insert(buffer, part)
      if index % 3 == 0 then
        table.insert(chunk, table.concat(buffer, ', '))
        buffer = {}
      end
    end
    if #buffer > 0 then table.insert(chunk, table.concat(buffer, ', ')) end
    table.insert(lines, '    { ' .. table.concat(chunk, ',\n      ') .. ' },')
  end
  table.insert(lines, '  }')
  table.insert(lines, '})')
  return table.concat(lines, '\n')
end

local function copyToClipboard()
  if not current then return end
  g_window.setClipboardText(serializeLua(current, currentName))
  modules.game_textmessage.displayGameMessage(tr('Particle effect copied as Lua'))
end

--- Tekst bez literalow napisowych albo nil, gdy napis sie nie domyka lub w tekscie
--- jest komentarz ("Copy Lua" komentarzy nie produkuje).
local function stripStringLiterals(text)
  local out, i, n = {}, 1, #text
  while i <= n do
    local c = text:sub(i, i)
    if c == "'" or c == '"' then
      local j = i + 1
      while j <= n do
        local d = text:sub(j, j)
        if d == c then break end
        if d == '\n' then return nil end
        j = j + (d == '\\' and 2 or 1)
      end
      if j > n then return nil end
      i = j + 1
    elseif c == '-' and text:sub(i + 1, i + 1) == '-' then
      return nil
    else
      out[#out + 1] = c
      i = i + 1
    end
  end
  return table.concat(out)
end

--- Tabela Lua ze schowka BEZ wykonywania kodu z niego. Po wycieciu napisow zostac moga
--- wylacznie znaki literalu tabeli - bez nawiasow okraglych nie ma wywolan ani funkcji -
--- a sam literal liczy sie w pustym srodowisku, wiec nie widzi zadnej globalnej.
local function decodeLuaTable(text)
  if not loadstring or not setfenv then return nil end
  if #text > 262144 then return nil end

  local body = text:match('^%s*register%s*%((.*)%)%s*$') or text
  local bare = stripStringLiterals(body)
  if not bare then return nil end
  if bare:find('[^%w%s_{}%[%],=%.%-%+]') or bare:find('%[%s*[%[=]') then return nil end

  local chunk = loadstring('return ' .. body)
  if not chunk then return nil end
  setfenv(chunk, {})
  local ok, result = pcall(chunk)
  if ok and type(result) == 'table' then
    return result
  end
  return nil
end

--- Wklejenie z schowka: probujemy JSON, potem tabele Lua (to, co wypluwa
--- "Copy Lua"). Nic nie ladujemy bez emiterow - lepiej nic niz pusty efekt.
local function pasteFromClipboard()
  local text = g_window.getClipboardText()
  if not text or text == '' then return end

  local def
  local status, decoded = pcall(function() return json.decode(text) end)
  if status and type(decoded) == 'table' and decoded.emitters then
    def = decoded
  else
    local result = decodeLuaTable(text)
    if result and result.emitters then
      def = result
    end
  end

  if not def then
    modules.game_textmessage.displayGameMessage(tr('Clipboard does not hold a particle effect'))
    return
  end

  current = def
  currentName = def.name or freeName('pasted')
  current.name = currentName
  selectedEmitter = 1
  refreshEffectList()
  refreshEmitterList()
  ParticleEditor.refreshFields()
  play()
end

-- ------------------------------------------------------------------
-- cykl zycia okna
-- ------------------------------------------------------------------

local function updateStats()
  if not window or not window:isVisible() then return end
  local stats = ParticleEngine.getStats()
  window:getChildById('bottomBar'):getChildById('statsLabel'):setText(
    string.format('%d effects   %d particles (max %d)',
                  stats.effects, stats.particles, stats.maxParticles))
end

function ParticleEditor.init()
  -- okno powstaje przy pierwszym otwarciu; edytor jest narzedziem, nie ma
  -- wisiec w pamieci u kazdego gracza
end

function ParticleEditor.terminate()
  stopPreview()
  if applyEvent then removeEvent(applyEvent) applyEvent = nil end
  if statsEvent then removeEvent(statsEvent) statsEvent = nil end
  if window then
    window:destroy()
    window = nil
  end
  rows = {}
end

local function createWindow()
  window = g_ui.displayUI('editor')
  window:hide()

  local bottom = window:getChildById('bottomBar')
  local targetBox = bottom:getChildById('targetBox')
  for _, target in ipairs(TARGETS) do
    targetBox:addOption(target[1], target[2])
  end
  targetBox.onOptionChange = function(widget, text, data)
    targetMode = data or 'player'
  end
  targetBox:setCurrentOption('Player', false)

  buildColumn(window:getChildById('columnA'), COLUMN_A)
  buildColumn(window:getChildById('columnB'), COLUMN_B)

  window:getChildById('newEffectButton').onClick = newEffect
  window:getChildById('cloneEffectButton').onClick = cloneEffect
  window:getChildById('revertEffectButton').onClick = revertEffect
  window:getChildById('addEmitterButton').onClick = addEmitter
  window:getChildById('cloneEmitterButton').onClick = cloneEmitter
  window:getChildById('removeEmitterButton').onClick = removeEmitter

  bottom:getChildById('playButton').onClick = play
  bottom:getChildById('stopButton').onClick = function()
    stopPreview()
    ParticleEngine.stopAll(true)
  end
  bottom:getChildById('saveButton').onClick = saveEffect
  bottom:getChildById('copyButton').onClick = copyToClipboard
  bottom:getChildById('pasteButton').onClick = pasteFromClipboard
  bottom:getChildById('closeButton').onClick = function() ParticleEditor.hide() end

  window:setOpacity(WINDOW_OPACITY)
  bottom:getChildById('seeThrough').onCheckChange = function(widget, checked)
    window:setOpacity(checked and WINDOW_OPACITY_FADED or WINDOW_OPACITY)
  end
end

function ParticleEditor.show()
  if not g_game.isOnline() then return end
  if not window then createWindow() end
  window:show()
  window:raise()
  window:focus()
  refreshEffectList()
  if not current then
    ParticleEditor.selectEffect(ParticleEffects.list()[1])
  else
    refreshEmitterList()
    ParticleEditor.refreshFields()
  end
  if not statsEvent then
    statsEvent = cycleEvent(updateStats, 500)
  end
  if updateEditorButton then updateEditorButton() end
end

function ParticleEditor.hide()
  stopPreview()
  if applyEvent then removeEvent(applyEvent) applyEvent = nil end
  if statsEvent then removeEvent(statsEvent) statsEvent = nil end
  if window then window:hide() end
  if updateEditorButton then updateEditorButton() end
end

function ParticleEditor.isVisible()
  return window ~= nil and window:isVisible()
end

function ParticleEditor.toggle()
  if ParticleEditor.isVisible() then
    ParticleEditor.hide()
  else
    ParticleEditor.show()
  end
end
