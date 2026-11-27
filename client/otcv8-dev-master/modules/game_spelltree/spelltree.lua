-- Okno Spells: trzy pionowe drzewka czarow wokacji, po jednym na podklase.
-- Uklad, nazwy i punkty przychodza z serwera (data/lib/core/spelltree.lua, opcode 71);
-- klient rysuje drzewka i odsyla klikniecia, a o tym, co wolno, decyduje serwer.
--
-- Lewy klik w czar: +1 punkt, prawy: -1. Klik w naglowek ramki wybiera drzewko.
-- Wybrana ramka i czary z punktami sa podswietlone, dwie pozostale ramki wyszarzone.
--
-- Ta sama ramka (buildFrame/paintFrame) rysuje tez pomniejszony podglad wybranego
-- drzewka w kolumnie Spells okna Info i Inspect (renderPreview, game_skillpoints).

local OPCODE = 71

-- Ikony czarow: <ICON_DIR><id>.png, rysuje je client/make-spell-icons.py
-- (notes/28-czary-profesji.md). Czar bez wlasnej ikony dostaje placeholder.
local ICON_DIR = '/images/game/spelltree/'

-- Geometria ramki w oknie Spells (px): naglowek, potem 8 rzedow po rowH. Czar to kwadratowa
-- ikona nodeW x nodeH; trzy kolumny rozstawione tak, zeby ukosne strzalki mialy miejsce.
local FULL = {nodeW = 46, nodeH = 46, colX = {24, 104, 184}, rowY0 = 52, rowH = 62,
  frameW = 254, frameH = 546, arrowLen = 7, levelY = 16}
local FRAME_GAP, LEVEL_W = 10, 46

-- Pomniejszona ramka do kolumny Spells w oknie Info - kolumny dopasowane do szerokosci.
local function compactGeometry(width)
  width = math.max(200, math.floor(width))
  local icon, pad = 34, 14
  local gap = math.floor((width - 2 * pad - 3 * icon) / 2)
  return {nodeW = icon, nodeH = icon, colX = {pad, pad + icon + gap, pad + 2 * (icon + gap)},
    rowY0 = 42, rowH = 46, frameW = width, frameH = 42 + 7 * 46 + icon + 12, arrowLen = 6}
end

local COLORS = {
  frameBorder = '#3a3d42', frameChosen = '#4a9eff', frameBg = '#15171acc', frameChosenBg = '#182333dd',
  -- ikona: zablokowana przyciemniona, dostepna lekko przygaszona, z punktami w pelnym kolorze
  iconLocked = '#5c5c5c', iconOpen = '#c4c4c4', iconOn = '#ffffff',
  nodeBorder = '#3c3c3c', nodeText = '#8c8c8c',
  nodeOpenBorder = '#3b82d6', nodeOpenText = '#d6d6d6',
  nodeOnBorder = '#5aa9ff', nodeOnText = '#e6f2ff', nodeMaxBorder = '#ffd166',
  link = '#5c5c5c', linkOn = '#5aa9ff',
}

local function iconPath(id)
  local path = ICON_DIR .. tostring(id)
  if g_resources.fileExists(path .. '.png') then
    return path
  end
  return ICON_DIR .. 'placeholder'
end

local window, treesPanel, pointsLabel, messageLabel
local views = {}         -- klucz drzewka -> ramka okna Spells (buildFrame)
local layoutSignature

local atan2 = math.atan2 or math.atan

-- ------------------------------------------------------------------

local function send(data)
  local protocol = g_game.getProtocolGame()
  if protocol then
    protocol:sendExtendedOpcode(OPCODE, json.encode(data))
  end
end

local function requestState()
  send({action = 'get'})
end

-- Ostatni stan z serwera - pasek akcji (Assign Spell) bierze z niego czary z punktami.
local lastState
local stateListeners = {}

function refreshState()
  requestState()
end

function getState()
  return lastState
end

-- Sluchacz nowego stanu (np. otwarte okno Assign Spell); zwraca funkcje, ktora go wypisuje.
function addStateListener(fn)
  stateListeners[fn] = true
  return function() stateListeners[fn] = nil end
end

function iconFor(treeId)
  return iconPath(treeId)
end

-- Czary drzewka, ktore mozna przypisac do paska: z punktem w oknie Spells i z wpisem w spells.xml
-- (pole cast, serwer: PROFESSION_SPELLS.castInfo). Pasywy i czary bez skryptu tu nie trafiaja.
function getAssignableSpells()
  local result = {}
  for _, tree in ipairs(lastState and lastState.trees or {}) do
    for _, node in ipairs(tree.nodes or {}) do
      if (node.points or 0) > 0 and type(node.cast) == 'table' and node.cast.words then
        table.insert(result, {
          treeId = node.id, name = node.name, points = node.points, tree = tree.name,
          id = node.cast.sid, words = node.cast.words, mana = node.cast.mana or 0,
          cooldown = node.cast.cd or 0, group = node.cast.group,
          icon = iconPath(node.id),
        })
      end
    end
  end
  table.sort(result, function(a, b) return a.treeId < b.treeId end)
  return result
end

-- Id czaru w drzewku dla spellid silnika (pasek cooldownow; sztandary maja stare id 210-213).
function treeIdForSpellId(spellId)
  for _, tree in ipairs(lastState and lastState.trees or {}) do
    for _, node in ipairs(tree.nodes or {}) do
      if type(node.cast) == 'table' and node.cast.sid == spellId then
        return node.id
      end
    end
  end
  return nil
end

function requestReset()
  send({action = 'reset'})
end

local function setPosition(widget, x, y)
  widget:setMarginLeft(math.floor(x))
  widget:setMarginTop(math.floor(y))
end

-- Odcinek od (x1, y1) do (x2, y2): widget o dlugosci linii, ustawiony srodkiem
-- w polowie odcinka i obrocony (tak samo jak placeLine w game_fate).
local function placeLine(widget, x1, y1, x2, y2)
  local dx, dy = x2 - x1, y2 - y1
  local length = math.sqrt(dx * dx + dy * dy)
  widget:setSize({width = math.max(1, math.ceil(length)), height = 2})
  setPosition(widget, (x1 + x2 - length) / 2, (y1 + y2) / 2 - 1)
  widget:setRotation(math.deg(atan2(dy, dx)))
end

-- Strzalka z dolu czaru wymaganego do gory czaru docelowego, z grotem z dwoch odcinkow.
local function createArrow(frame, g, from, to)
  local x1, y1 = g.colX[from.col + 1] + g.nodeW / 2, g.rowY0 + from.row * g.rowH + g.nodeH
  local x2, y2 = g.colX[to.col + 1] + g.nodeW / 2, g.rowY0 + to.row * g.rowH - 1
  local angle = atan2(y2 - y1, x2 - x1)
  local parts = {}
  local shaft = g_ui.createWidget('SpellTreeLink', frame)
  placeLine(shaft, x1, y1, x2, y2)
  parts[#parts + 1] = shaft
  for _, side in ipairs({1, -1}) do
    local wing = g_ui.createWidget('SpellTreeLink', frame)
    local a = angle + side * math.rad(150)
    placeLine(wing, x2 + g.arrowLen * math.cos(a), y2 + g.arrowLen * math.sin(a), x2, y2)
    parts[#parts + 1] = wing
  end
  return parts
end

-- Ramka jednego drzewka: naglowek, strzalki, czary. onNode(node, button) dostaje klikniecia
-- czarow, onHeader() klik w naglowek.
local function buildFrame(parent, tree, g, onNode, onHeader)
  local frame = g_ui.createWidget('SpellTreeFrame', parent)
  frame:setSize({width = g.frameW, height = g.frameH})
  frame.header.title:setText(tree.name or '')
  frame.header.subtitle:setText(tree.info or '')
  frame.header.onClick = function() if onHeader then onHeader() end end
  local view = {frame = frame, nodes = {}, links = {}}

  local byId = {}
  for _, node in ipairs(tree.nodes or {}) do byId[node.id] = node end

  -- Najpierw linie, potem czary - czary maja przykryc konce strzalek.
  for _, node in ipairs(tree.nodes or {}) do
    local parts = {}
    for _, requiredId in ipairs(node.requires or {}) do
      local required = byId[requiredId]
      if required then
        for _, part in ipairs(createArrow(frame, g, required, node)) do parts[#parts + 1] = part end
      end
    end
    view.links[node.id] = parts
  end

  for _, node in ipairs(tree.nodes or {}) do
    local widget = g_ui.createWidget('SpellTreeNode', frame)
    widget:setSize({width = g.nodeW, height = g.nodeH})
    widget:setImageSource(iconPath(node.id))
    setPosition(widget, g.colX[node.col + 1], g.rowY0 + node.row * g.rowH)
    widget.onClick = function() if onNode then onNode(node, MouseLeftButton) end end
    widget.onMouseRelease = function(self, mousePos, mouseButton)
      if mouseButton == MouseRightButton and onNode then
        onNode(node, MouseRightButton)
        return true
      end
      return false
    end
    view.nodes[node.id] = widget
  end
  return view
end

-- Opis czaru do dymka (spell_descriptions.lua, generuje client/make-spell-descriptions.py
-- z rozpisek notes/28-czary-*.md). {n} = wartosc dla aktualnych punktow: para {1 pkt, 10 pkt},
-- liniowo jak base + perPoint * punkty; bez punktow pokazujemy wartosc dla 1 punktu.
local DESCRIPTION_WIDTH = 58

local function formatValue(v)
  if math.abs(v - math.floor(v + 0.5)) < 0.05 then
    return tostring(math.floor(v + 0.5))
  end
  return string.format('%.1f', v)
end

local function wrapText(text, width)
  local lines, line = {}, ''
  for word in text:gmatch('%S+') do
    if line ~= '' and #line + 1 + #word > width then
      lines[#lines + 1] = line
      line = word
    else
      line = line == '' and word or (line .. ' ' .. word)
    end
  end
  if line ~= '' then lines[#lines + 1] = line end
  return lines
end

function describeSpell(id, points, maxPoints)
  local entry = SPELL_DESCRIPTIONS and SPELL_DESCRIPTIONS[id]
  if not entry then return nil end
  local p = math.max(1, math.min(points or 0, maxPoints or 10))
  local span = math.max(1, (maxPoints or 10) - 1)
  local text = entry.text:gsub('{(%d+)}', function(n)
    local pair = entry.values[tonumber(n)]
    if not pair then return '?' end
    return formatValue(pair[1] + (pair[2] - pair[1]) * (p - 1) / span)
  end)
  return entry, wrapText(text, DESCRIPTION_WIDTH)
end

-- Kolory i napisy ramki wedlug stanu. chosenKey: klucz wybranego drzewka albo nil;
-- rowLevels i hint trafiaja do dymka czaru.
local function paintFrame(view, tree, maxPoints, chosenKey, rowLevels, hint)
  local frame = view.frame
  local isChosen = tree.key == chosenKey
  frame:setBorderColor(isChosen and COLORS.frameChosen or COLORS.frameBorder)
  frame:setBorderWidth(isChosen and 2 or 1)
  frame:setBackgroundColor(isChosen and COLORS.frameChosenBg or COLORS.frameBg)
  frame:setOpacity((chosenKey and not isChosen) and 0.4 or 1)

  local nameById, pointsById = {}, {}
  for _, node in ipairs(tree.nodes or {}) do
    nameById[node.id] = node.name
    pointsById[node.id] = node.points or 0
  end

  for _, node in ipairs(tree.nodes or {}) do
    local points = node.points or 0
    local widget = view.nodes[node.id]
    if widget then
      local badge = widget:getChildById('points')
      badge:setText(tostring(points))
      local entry, description = describeSpell(node.id, points, maxPoints)
      local lines = {node.name .. ((entry and entry.kind ~= '') and ('  (' .. entry.kind .. ')') or '')}
      for _, text in ipairs(description or {}) do lines[#lines + 1] = text end
      if entry and entry.cost ~= '' then lines[#lines + 1] = entry.cost end
      lines[#lines + 1] = tr('Points') .. ': ' .. points .. '/' .. maxPoints
      if rowLevels then
        lines[#lines + 1] = tr('Requires level') .. ' ' .. tostring(rowLevels[node.row + 1] or '?')
      end
      local names = {}
      for _, id in ipairs(node.requires or {}) do names[#names + 1] = nameById[id] or '?' end
      if #names > 0 then lines[#lines + 1] = tr('Requires') .. ': ' .. table.concat(names, ', ') end
      if hint then lines[#lines + 1] = hint end
      widget:setTooltip(table.concat(lines, '\n'))
      -- Ramka ikony i plakietki: zolta przy maksimum, niebieska z punktami albo gdy punkt
      -- mozna dodac, szara, gdy czar jest jeszcze zablokowany.
      local border, text, image
      if points > 0 then
        border = points >= maxPoints and COLORS.nodeMaxBorder or COLORS.nodeOnBorder
        text, image = COLORS.nodeOnText, COLORS.iconOn
      elseif node.canAdd then
        border, text, image = COLORS.nodeOpenBorder, COLORS.nodeOpenText, COLORS.iconOpen
      else
        border, text, image = COLORS.nodeBorder, COLORS.nodeText, COLORS.iconLocked
      end
      widget:setImageColor(image)
      widget:setBorderColor(border)
      widget:setBorderWidth(points > 0 and 2 or 1)
      badge:setBorderColor(border)
      badge:setColor(points >= maxPoints and COLORS.nodeMaxBorder or text)
    end

    -- Strzalka swieci, gdy obie strony maja punkty (3 odcinki na kazde wymaganie).
    local lit = points > 0
    for i, part in ipairs(view.links[node.id] or {}) do
      local requiredId = node.requires[math.floor((i - 1) / 3) + 1]
      part:setBackgroundColor((lit and (pointsById[requiredId] or 0) > 0) and COLORS.linkOn or COLORS.link)
    end
  end
end

-- Podglad wybranego drzewka w oknie Info/Inspect (game_skillpoints) - tylko do ogladania,
-- klik w ramke otwiera okno Spells. Zwraca widget dodany do parent (wysokosc ramki).
function renderPreview(parent, tree, maxPoints)
  local width = parent:getWidth()
  if not width or width < 200 then width = 236 end
  local g = compactGeometry(width)
  local holder = g_ui.createWidget('UIWidget', parent)
  holder:setHeight(g.frameH)
  local open = function() show() end
  local view = buildFrame(holder, tree, g, open, open)
  setPosition(view.frame, 0, 0)
  paintFrame(view, tree, maxPoints or 10, tree.key, nil, tr('Click to open the Spells window'))
  return holder
end

-- ------------------------------------------------------------------
-- Okno Spells
-- ------------------------------------------------------------------

local function clearTrees()
  treesPanel:destroyChildren()
  views = {}
end

-- Podpis ukladu: przebudowa widgetow tylko, gdy zmienia sie zestaw drzewek lub czarow.
local function signatureOf(state)
  local parts = {}
  for _, tree in ipairs(state.trees or {}) do
    parts[#parts + 1] = tree.key
    for _, node in ipairs(tree.nodes) do
      parts[#parts + 1] = node.id .. ':' .. node.row .. ':' .. node.col
    end
  end
  return table.concat(parts, ',')
end

local function buildTrees(state)
  clearTrees()
  if #(state.trees or {}) == 0 then
    local label = g_ui.createWidget('Label', treesPanel)
    label:addAnchor(AnchorHorizontalCenter, 'parent', AnchorHorizontalCenter)
    label:addAnchor(AnchorVerticalCenter, 'parent', AnchorVerticalCenter)
    label:setText(tr('Your vocation has no spell trees yet.'))
    label:setTextAutoResize(true)
    return
  end

  for row, level in ipairs(state.rowLevels or {}) do
    local label = g_ui.createWidget('SpellTreeLevel', treesPanel)
    label:setText('lvl ' .. level)
    setPosition(label, 0, FULL.rowY0 + (row - 1) * FULL.rowH + FULL.levelY)
  end

  for index, tree in ipairs(state.trees) do
    local view = buildFrame(treesPanel, tree, FULL,
      function(node, button)
        send({action = button == MouseRightButton and 'remove' or 'add', node = node.id})
      end,
      function() send({action = 'choose', tree = tree.key}) end)
    setPosition(view.frame, LEVEL_W + (index - 1) * (FULL.frameW + FRAME_GAP), 0)
    views[tree.key] = view
  end
end

local function refresh(state)
  local remaining = math.max(0, state.available - state.spent)
  pointsLabel:setText(tr('Spell points') .. ': ' .. remaining .. ' / ' .. state.available)
  messageLabel:setText(state.message or '')

  local chosen = state.chosen ~= '' and state.chosen or nil
  for _, tree in ipairs(state.trees or {}) do
    local view = views[tree.key]
    if view then
      paintFrame(view, tree, state.maxPoints, chosen, state.rowLevels, tr('Left click: +1, right click: -1'))
      view.frame.header:setTooltip(chosen and '' or tr('Choose the') .. ' ' .. tree.name .. ' ' .. tr('tree'))
    end
  end
end

local function onOpcode(protocol, opcode, buffer)
  local ok, state = pcall(function() return json.decode(buffer) end)
  if not ok or type(state) ~= 'table' or state.action ~= 'state' then
    return
  end
  lastState = state
  for fn in pairs(stateListeners) do
    local ok, err = pcall(fn, state)
    if not ok then g_logger.error('[game_spelltree] listener: ' .. tostring(err)) end
  end
  local signature = signatureOf(state)
  if signature ~= layoutSignature then
    buildTrees(state)
    layoutSignature = signature
  end
  refresh(state)
end

-- ------------------------------------------------------------------

-- Okno otwiera sie tylko w strefie chronionej, tak samo jak wlasne Fate
-- (game_fate, toggle). Przycisk w oknie postaci jest wtedy wyszarzony
-- (game_skillpoints, updateSpellsButton); ten warunek lapie kazde inne wejscie.
-- Otwarte okno zostaje otwarte po wyjsciu z PZ - tak samo zachowuje sie Fate.
local function inProtectionZone()
  local player = g_game.getLocalPlayer()
  return player ~= nil and bit32.band(player:getStates(), PlayerStates.Pz) ~= 0
end

function show()
  if not g_game.isOnline() then return end
  if not inProtectionZone() then return end
  window:show()
  window:raise()
  window:focus()
  requestState()
end

function hide()
  if window then window:hide() end
end

function toggle()
  if window:isVisible() then hide() else show() end
end

local function onLevelChange()
  if window and window:isVisible() then
    requestState()
  end
end

local stateRequestEvent

-- Po wejsciu do gry jeden pakiet o stan (z opoznieniem - nie dokladac do serii pakietow przy
-- logowaniu, notes/10-pulapki.md), zeby Assign Spell mial liste bez otwierania okna Spells.
local function online()
  removeEvent(stateRequestEvent)
  stateRequestEvent = scheduleEvent(function()
    stateRequestEvent = nil
    if g_game.isOnline() then requestState() end
  end, 3000)
end

local function offline()
  removeEvent(stateRequestEvent)
  stateRequestEvent = nil
  lastState = nil
  hide()
  layoutSignature = nil
  if treesPanel then clearTrees() end
end

function init()
  g_ui.importStyle('spelltree')
  window = g_ui.createWidget('SpellTreeWindow', rootWidget)
  window:hide()
  treesPanel = window:getChildById('treesPanel')
  pointsLabel = window:getChildById('pointsLabel')
  messageLabel = window:getChildById('messageLabel')

  ProtocolGame.registerExtendedOpcode(OPCODE, onOpcode)
  connect(g_game, {onGameStart = online, onGameEnd = offline})
  connect(LocalPlayer, {onLevelChange = onLevelChange})
end

function terminate()
  ProtocolGame.unregisterExtendedOpcode(OPCODE)
  disconnect(g_game, {onGameStart = online, onGameEnd = offline})
  disconnect(LocalPlayer, {onLevelChange = onLevelChange})
  if window then
    window:destroy()
    window = nil
  end
end
