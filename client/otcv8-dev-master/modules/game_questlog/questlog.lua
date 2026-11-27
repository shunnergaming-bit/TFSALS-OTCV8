questLogButton = nil
questTrackerButton = nil
window = nil
trackerWindow = nil
settings = {}

local trackerDock = nil
local orbButton = nil
local trackerCollapsed = false
local trackedQuestId = nil
local directionArrow = nil
local directionDistanceLabel = nil
local directionArrowRetryEvent = nil
local QUEST_TARGETS = {
  [1] = { x = 4134, y = 2948, z = 6, name = 'The Beggining', kind = 'main' },
  [2] = { x = 4133, y = 3066, z = 6, name = 'Leave the City', kind = 'main' },
  [3] = { x = 4133, y = 3066, z = 6, name = 'The Begging 2', kind = 'side' }
}
local QUEST_DIALOG_OPCODE = 67
local questNpcDialog = nil
local questDialogTextEvent = nil
local QUEST_DIALOG_TEXT = 'Hello. Your adventure starts '
local questDialogText = QUEST_DIALOG_TEXT
local questDialogKind = 'quest'
local QUEST_DIALOG_TEXT_DELAY = 35
-- Wspolne okno NPC (akcja "say", serwer: NPC_DIALOG w data/npc/lib/npc.lua): kazda wypowiedz NPC
-- do gracza, slowa w {klamrach} jako klikalne odpowiedzi.
local QUEST_DIALOG_HEIGHT = 92       -- wysokosc okna w trybie questa (jak w .otui)
local NPC_DIALOG_TEXT_DELAY = 18     -- ms na znak; wypowiedzi NPC sa dluzsze niz tekst questa
local NPC_DIALOG_MAX_LINKS = 6
local NPC_DIALOG_MAX_TEXT = 1000
local npcDialogSerial = 0            -- rosnie z kazda wypowiedzia: opoznione zamkniecie nie gasi nowszej
local pendingTrackerQuestId = nil

local callDelay = 1000 -- each call delay is also increased by random values (0-callDelay/2)
local dispatcher = {}
-- uchwyt petli refreshQuests: relog w ciagu sekundy nie moze zostawic dwoch petli naraz
local refreshEvent = nil
-- obslugi list okna questow podpina sie raz na zycie modulu, a nie przy kazdym wejsciu do gry
local listHandlersConnected = false

function init()
  g_ui.importStyle('questlogwindow')
  if g_resources.getLayout() == 'mobile' then
    g_ui.importStyle('/layouts/mobile/modules/game_questlog/questtracker.otui')
  end

  window = g_ui.createWidget('QuestLogWindow', rootWidget)
  window:hide()
  questNpcDialog = g_ui.createWidget('QuestNpcDialog', rootWidget)
  questNpcDialog:hide()
  local mapPanel = modules.game_interface.getMapPanel()
  trackerDock = g_ui.createWidget('QuestTrackerDock', mapPanel)
  trackerWindow = trackerDock.questTracker
  if g_resources.getLayout() == 'mobile' then
    connect(trackerWindow.contentsPanel.list, { onLayoutUpdate = updateTrackerGeometry })
  end
  trackerDock:hide()
  connect(mapPanel, { onGeometryChange = updateTrackerGeometry })
  -- czat zmienia wysokosc przy przeciaganiu splittera, a dok stoi nad nim
  connect(modules.game_interface.getBottomPanel(), { onGeometryChange = updateTrackerGeometry })
  -- w widoku rozszerzonym kula hp stoi przy paskach akcji i idzie za ich geometria
  connect(modules.game_interface.getBottomActionPanel(), { onGeometryChange = updateTrackerGeometry })
  
  if not g_app.isMobile() then
    questLogButton = modules.client_topmenu.addLeftGameButton('questLogButton', tr("Quest's"), '/images/topbuttons/questlog', toggle, false, 8)
  end
  
  connect(g_game, { onQuestLog = onGameQuestLog,
                    onQuestLine = onGameQuestLine,
                    onGameEnd = offline,
                    onGameStart = online})
  connect(LocalPlayer, { onPositionChange = updateDirectionArrow })
  ProtocolGame.registerExtendedOpcode(QUEST_DIALOG_OPCODE, onQuestDialogOpcode)
  online()
end

function terminate()
  disconnect(g_game, { onQuestLog = onGameQuestLog,
                       onQuestLine = onGameQuestLine,
                       onGameEnd = offline,
                       onGameStart = online})
  disconnect(LocalPlayer, { onPositionChange = updateDirectionArrow })
  ProtocolGame.unregisterExtendedOpcode(QUEST_DIALOG_OPCODE)

  offline()
  disconnect(modules.game_interface.getMapPanel(), { onGeometryChange = updateTrackerGeometry })
  disconnect(modules.game_interface.getBottomPanel(), { onGeometryChange = updateTrackerGeometry })
  disconnect(modules.game_interface.getBottomActionPanel(), { onGeometryChange = updateTrackerGeometry })
  if g_resources.getLayout() == 'mobile' then
    disconnect(trackerWindow.contentsPanel.list, { onLayoutUpdate = updateTrackerGeometry })
  end
  if orbButton and not orbButton:isDestroyed() then
    orbButton:destroy()
  end
  orbButton = nil
  trackerDock:destroy()
  trackerDock = nil
  trackerWindow = nil
  window:destroy()
  window = nil
  listHandlersConnected = false
  if questLogButton then
    questLogButton:destroy()
  end
  if questTrackerButton then
    questTrackerButton:destroy()
  end
  if directionArrow then
    directionArrow:destroy()
    directionArrow = nil
  end
  if directionDistanceLabel then
    directionDistanceLabel:destroy()
    directionDistanceLabel = nil
  end
  if directionArrowRetryEvent then
    removeEvent(directionArrowRetryEvent)
    directionArrowRetryEvent = nil
  end
  if questNpcDialog then
    closeQuestNpcDialog()
    questNpcDialog:destroy()
    questNpcDialog = nil
  end
end

function onQuestDialogOpcode(protocol, opcode, buffer)
  local status, data = pcall(function() return json.decode(buffer) end)
  if not status or type(data) ~= 'table' then return end

  if data.action == 'say' then
    showNpcSpeech(tostring(data.npc or 'NPC'), tostring(data.text or ''))
  elseif data.action == 'open' then
    npcDialogSerial = npcDialogSerial + 1
    questNpcDialog.npcText:hide()
    questNpcDialog.npcLinks:hide()
    questNpcDialog.speechLine:show()
    questNpcDialog:setHeight(QUEST_DIALOG_HEIGHT)
    questDialogKind = data.kind == 'trade' and 'trade' or 'quest'
    local isTrade = questDialogKind == 'trade'
    questDialogText = isTrade and 'Hello. Browse my wares: ' or QUEST_DIALOG_TEXT
    questNpcDialog.npcName:setText(isTrade and 'Eryn says:' or 'QUEST NPC says:')
    questNpcDialog.speechLine.adventureOption:setText(isTrade and 'trade' or 'here')
    questNpcDialog.speechLine.adventureOption:setWidth(isTrade and 40 or 30)
    questNpcDialog.speechLine.adventureOption:setTooltip(isTrade and tr('Click to trade') or tr('Click to accept the quest'))
    questNpcDialog:show()
    questNpcDialog:raise()
    questNpcDialog:focus()
    startQuestNpcDialogText()
  elseif data.action == 'accepted' then
    closeQuestNpcDialog()
    trackedQuestId = tonumber(data.questId) or 2
    updateTrackerSelection()
    updateTrackButton()
    updateDirectionArrow()
  elseif data.action == 'close' then
    if not data.kind or data.kind == questDialogKind then
      local delay = tonumber(data.delay) or 0
      if delay > 0 and questDialogKind == 'npc' then
        -- pozegnanie przyszlo tuz przed tym: niech da sie je przeczytac
        local serial = npcDialogSerial
        scheduleEvent(function()
          if serial == npcDialogSerial and questDialogKind == 'npc' then
            closeQuestNpcDialog()
          end
        end, math.min(delay, 10000))
      else
        closeQuestNpcDialog()
      end
    end
  elseif data.action == 'openTracker' then
    local questId = tonumber(data.questId) or 3
    local mission = tostring(data.mission or (questId .. '.1'))
    local playerName = g_game.getCharacterName()
    settings[playerName] = settings[playerName] or {}
    settings[playerName][mission] = true
    trackedQuestId = questId
    setTrackerCollapsed(false)
    updateTrackerSelection()
    updateTrackButton()
    updateDirectionArrow()
    save()
    g_game.requestQuestLine(questId)
  end
end

local function cancelQuestDialogTextEvent()
  if questDialogTextEvent then
    removeEvent(questDialogTextEvent)
    questDialogTextEvent = nil
  end
end

function finishQuestNpcDialogText()
  cancelQuestDialogTextEvent()
  if not questNpcDialog then return end
  if questDialogKind == 'npc' then
    questNpcDialog.npcText:setText(questDialogText)
    questNpcDialog.npcLinks:show()
    return
  end
  questNpcDialog.speechLine.speechPrefix:setText(questDialogText)
  questNpcDialog.speechLine.adventureOption:show()
end

-- Klik w slowo z okna: to samo, co wpisanie go w kanale NPC.
local function sayToNpc(word)
  if g_game.isOnline() then
    g_game.talkChannel(MessageModes.NpcTo, 0, word)
  end
end

-- Wypowiedz dowolnego NPC: nazwa, tekst pisany znak po znaku, pod nim slowa z {klamer} jako przyciski.
function showNpcSpeech(npcName, text)
  if not questNpcDialog then return end
  cancelQuestDialogTextEvent()
  npcDialogSerial = npcDialogSerial + 1
  questDialogKind = 'npc'

  local words, seen = {}, {}
  for word in text:gmatch('{(.-)}') do
    local key = word:lower()
    if word ~= '' and #word <= 30 and not seen[key] and #words < NPC_DIALOG_MAX_LINKS then
      seen[key] = true
      words[#words + 1] = word
    end
  end
  local plain = text:gsub('[{}]', '')
  if #plain > NPC_DIALOG_MAX_TEXT then
    plain = plain:sub(1, NPC_DIALOG_MAX_TEXT)
  end
  questDialogText = plain

  local dialog = questNpcDialog
  dialog.npcName:setText(npcName:sub(1, 40) .. ' says:')
  dialog.speechLine:hide()
  dialog.npcLinks:destroyChildren()
  for _, word in ipairs(words) do
    local link = g_ui.createWidget('QuestDialogLink', dialog.npcLinks)
    link:setText(word)
    link:setWidth(#word * 7 + 12)
    link:setTooltip(tr('Click to say "%s"', word))
    link.onClick = function() sayToNpc(word) end
  end
  dialog.npcLinks:hide()

  -- wysokosc okna z pelnego tekstu, zanim zacznie sie pisanie - okno nie rosnie w trakcie
  dialog.npcText:show()
  dialog.npcText:setText(plain)
  -- zapas: gdyby etykieta nie zdazyla sie przeliczyc, wysokosc z szacunku (ok. 62 znaki na wiersz, 14 px)
  local textHeight = math.max(dialog.npcText:getHeight(), math.ceil(#plain / 62) * 14)
  dialog:setHeight(math.max(QUEST_DIALOG_HEIGHT, 30 + textHeight + 38))
  dialog.npcText:setText('')

  dialog:show()
  dialog:raise()

  local character = 0
  local serial = npcDialogSerial
  local function typeNextCharacter()
    if serial ~= npcDialogSerial or not questNpcDialog or not questNpcDialog:isVisible() then
      return
    end
    character = math.min(#plain, character + 2)
    questNpcDialog.npcText:setText(plain:sub(1, character))
    if character >= #plain then
      questDialogTextEvent = nil
      questNpcDialog.npcLinks:show()
      return
    end
    questDialogTextEvent = scheduleEvent(typeNextCharacter, NPC_DIALOG_TEXT_DELAY)
  end
  questDialogTextEvent = scheduleEvent(typeNextCharacter, NPC_DIALOG_TEXT_DELAY)
end

function startQuestNpcDialogText()
  cancelQuestDialogTextEvent()
  if not questNpcDialog then return end

  local speech = questNpcDialog.speechLine.speechPrefix
  local link = questNpcDialog.speechLine.adventureOption
  local character = 0
  speech:setText('')
  link:hide()

  local function typeNextCharacter()
    if not questNpcDialog or not questNpcDialog:isVisible() then
      questDialogTextEvent = nil
      return
    end

    character = character + 1
    speech:setText(questDialogText:sub(1, character))
    if character >= #questDialogText then
      questDialogTextEvent = nil
      link:show()
      return
    end
    questDialogTextEvent = scheduleEvent(typeNextCharacter, QUEST_DIALOG_TEXT_DELAY)
  end

  questDialogTextEvent = scheduleEvent(typeNextCharacter, QUEST_DIALOG_TEXT_DELAY)
end

function closeQuestNpcDialog()
  cancelQuestDialogTextEvent()
  npcDialogSerial = npcDialogSerial + 1
  if questNpcDialog then
    questNpcDialog:hide()
  end
end

function acceptQuestNpcDialog()
  if not g_game.isOnline() or not questNpcDialog or not questNpcDialog:isVisible() then return end
  if questDialogKind == 'trade' then
    g_game.talkChannel(MessageModes.NpcTo, 0, 'trade')
    closeQuestNpcDialog()
    return
  end
  g_game.getProtocolGame():sendExtendedOpcode(QUEST_DIALOG_OPCODE, json.encode({action = 'accept'}))
end

-- Kula hp z game_healthinfo: ORB_MARGIN i ORB_SIZE musza sie zgadzac ze stalymi
-- w tamtym module, bo dok questow stoi na dolnej linii kuli i zaczyna sie tuz za
-- jej prawa krawedzia (czyli za przyciskiem Q).
local ORB_MARGIN = 6
local ORB_SIZE = 128
local DOCK_GAP = 4
-- Pasek cooldownow (game_cooldown/cooldownbar.otui) jest wysrodkowany u dolu mapy
-- i lezy na tej samej linii co dolny wiersz doku - dok zatrzymuje sie przed nim.
local COOLDOWN_BAR_WIDTH = 417
-- wysokosc paska cooldownow (game_cooldown/cooldownbar.otui)
local COOLDOWN_BAR_HEIGHT = 28
local COOLDOWN_BAR_GAP = 8

-- Przycisk Q. Jest dzieckiem kuli hp, wiec jezdzi razem z nia i nie trzeba mu
-- przeliczac pozycji. Kula powstaje pozniej niz ten modul (game_questlog jest
-- wyzej na liscie load-later w game_interface), wiec guzik dokladamy przy pierwszym
-- uzyciu, a nie w init().
local function getOrbButton()
  if orbButton and not orbButton:isDestroyed() then return orbButton end
  orbButton = nil

  local healthinfo = modules.game_healthinfo
  local orb = healthinfo and healthinfo.healthOrb
  if not orb or orb:isDestroyed() then return nil end

  orbButton = g_ui.createWidget('QuestOrbButton', orb)
  return orbButton
end

local function updateOrbButton()
  local button = getOrbButton()
  if not button then return end
  button:setVisible(g_game.isOnline())
  button:setOn(not trackerCollapsed)
  button:setTooltip(trackerCollapsed and tr('Show quests') or tr('Hide quests'))
end

-- Sprzezenie zwrotne, ktore zasypywalo kolejke zdarzen klienta ("ATTENTION the
-- event list is not getting empty"):
--
--   lista (ScrollablePanel) przelicza layout -> onLayoutUpdate ->
--   updateTrackerGeometry -> setWidth/setHeight/setMarginTop na doku ->
--   kotwice zmieniaja rozmiar i polozenie listy -> lista przelicza layout...
--
-- W layoucie Flash doklada sie do tego wysokosc liczona z kart, a karty maja
-- text-wrap: zmiana szerokosci o piksel przelamuje tekst i zmienia ich wysokosc.
-- Do tego setMarginTop budzi layout rodzica ZAWSZE, nawet gdy wartosc sie nie
-- zmienila. Uklad nie ma punktu stalego i klient krecil sie w kolko, stojac w
-- miejscu.
--
-- Dlatego przeliczenie idzie najwyzej raz na TRACKER_GEOMETRY_MS, a wartosci
-- ustawiamy tylko wtedy, gdy naprawde sie zmienily.
local TRACKER_GEOMETRY_MS = 50
local trackerGeometryEvent = nil
-- dwie ostatnio zastosowane wysokosci doku - do wykrycia wahadla
local trackerHeights = {0, 0}

local function setIfChanged(widget, getter, setter, value)
  if widget[getter](widget) == value then return end
  widget[setter](widget, value)
end

local function applyTrackerGeometry()
  if not trackerDock then return end
  local mapPanel = modules.game_interface.getMapPanel()
  local height = mapPanel:getHeight()
  local width = mapPanel:getWidth()

  -- Dolna krawedz doku = dolna krawedz kuli hp, a lewa zaczyna sie za guzikiem Q.
  -- Kula stoi w rogu czatu (game_healthinfo, updateOrbMargins), wiec dok liczy sie
  -- od tego samego miejsca - inaczej w widoku rozszerzonym zjechalby pod czat albo
  -- odkleil sie od kuli.
  local interface = modules.game_interface
  local bottomOffset = interface.getBottomOverlayOffset and interface.getBottomOverlayOffset() or 0
  local leftInset, rightInset = 0, 0
  if interface.getBottomOverlayInsets then
    leftInset, rightInset = interface.getBottomOverlayInsets()
  end

  -- Widok rozszerzony: kula hp stoi przy srodkowym bloku, a na prawo od niej sa
  -- paski akcji - dok nie ma tam miejsca i otwiera sie NAD kula, rowno z jej lewa
  -- krawedzia. Gdy srodkowy blok z paskiem cooldownow jest wyzszy niz kula (trzy
  -- paski akcji), dok staje nad nim, bo siega w prawo dalej niz kula.
  local hud = interface.getBottomHud and interface.getBottomHud()
  local left, bottom, expandedWidth
  if hud then
    left = math.max(ORB_MARGIN, hud.healthOrbX - mapPanel:getX())
    bottom = math.max(ORB_MARGIN + ORB_SIZE, bottomOffset + COOLDOWN_BAR_HEIGHT) + DOCK_GAP
    expandedWidth = math.min(286, math.max(180, width - left - 12))
    if g_resources.getLayout() == 'mobile' then expandedWidth = expandedWidth - 10 end
  else
    left = math.max(ORB_MARGIN, leftInset) + ORB_SIZE + DOCK_GAP
    bottom = ORB_MARGIN + bottomOffset
  end
  setIfChanged(trackerDock, 'getMarginLeft', 'setMarginLeft', left)
  setIfChanged(trackerDock, 'getMarginBottom', 'setMarginBottom', bottom)

  -- Miejsce miedzy gora mapy a dolna linia doku. Przy niskim oknie i wysokim czacie
  -- moze go nie starczyc na pelny dok - wtedy dok jest po prostu nizszy, a lista
  -- i tak ma suwak. Bez tego zacisku dok wychodzilby mapie nad gorna krawedz.
  local available = height - bottom
  local dockHeight = math.min(270, math.max(60, available - 30))
  dockHeight = math.max(0, math.min(dockHeight, available))
  if not hud then
    -- Dok nie wychodzi poza prawa krawedz czatu.
    local chatRight = width - rightInset
    expandedWidth = math.min(286, math.max(180, chatRight - left - 12))
    -- Flash removes the inner right gutter too, preserving card/scrollbar geometry.
    if g_resources.getLayout() == 'mobile' then expandedWidth = expandedWidth - 10 end
    -- Pasek cooldownow jest wysrodkowany na CZACIE i stoi tuz nad nim, czyli na tej
    -- samej linii co dolny wiersz doku - zatrzymujemy sie przed nim. Na bardzo waskim
    -- czacie wygrywa czytelnosc doku: schodzimy najwyzej do 180 px i wchodzimy na
    -- przezroczysty, lewy zapas paska.
    local barLeft = leftInset + math.floor((chatRight - leftInset - COOLDOWN_BAR_WIDTH) / 2)
                    - COOLDOWN_BAR_GAP
    expandedWidth = math.max(180, math.min(expandedWidth, barLeft - left))
  end
  setIfChanged(trackerDock, 'getWidth', 'setWidth', expandedWidth)
  if g_resources.getLayout() == 'mobile' and not trackerCollapsed then
    local contentHeight = 0
    for _, card in ipairs(trackerWindow.contentsPanel.list:getChildren()) do
      if card:isExplicitlyVisible() then
        contentHeight = contentHeight + card:getHeight() + card:getMarginTop() + card:getMarginBottom()
      end
    end
    -- Top inset + gap + footer + bottom inset. Long lists keep scrolling.
    dockHeight = math.min(dockHeight, contentHeight + 8 + 8 + 24 + 10)
  end
  -- Wahadlo: karta z text-wrap przy jednej wysokosci doku lamie sie na dwie
  -- linie, przy drugiej na trzy - i uklad skacze miedzy dwoma wartosciami bez
  -- konca. Jesli wracamy do wysokosci sprzed jednej zmiany, zostajemy przy
  -- wiekszej; dok stoi, a lista i tak ma suwak.
  if dockHeight ~= trackerHeights[1] and dockHeight == trackerHeights[2] then
    dockHeight = math.max(dockHeight, trackerHeights[1])
  end
  if dockHeight ~= trackerHeights[1] then
    trackerHeights[2] = trackerHeights[1]
    trackerHeights[1] = dockHeight
  end

  setIfChanged(trackerDock, 'getHeight', 'setHeight', dockHeight)
end

--- Przelicza geometrie doku. Wolana z sygnalow (onLayoutUpdate listy,
--- onGeometryChange mapy) jest zlewana do jednego przeliczenia na klatke;
--- immediate = true robi to od razu (zwijanie/rozwijanie, wejscie do gry).
function updateTrackerGeometry(immediate)
  if not trackerDock then return end
  if immediate == true then
    if trackerGeometryEvent then
      removeEvent(trackerGeometryEvent)
      trackerGeometryEvent = nil
    end
    applyTrackerGeometry()
    return
  end
  if trackerGeometryEvent then return end
  trackerGeometryEvent = scheduleEvent(function()
    trackerGeometryEvent = nil
    applyTrackerGeometry()
  end, TRACKER_GEOMETRY_MS)
end

function setTrackerCollapsed(collapsed)
  trackerCollapsed = collapsed
  updateOrbButton()
  if not trackerDock then return end
  trackerWindow:setVisible(not collapsed)
  updateTrackerGeometry(true)
  -- Zwiniety dok znika w calosci - jedyna raczka jest teraz przycisk Q na kuli.
  trackerDock:setVisible(g_game.isOnline() and not collapsed)
  if questLogButton then questLogButton:setOn(not collapsed) end
end

function toggle()
  setTrackerCollapsed(not trackerCollapsed)
end

function toggleQuestLog()
  if window:isVisible() then
    window:hide()
  else
    g_game.requestQuestLog()
  end
end

function offline()
  if window then
    window:hide()
  end
  if trackerDock then
    trackerDock:hide()
  end
  if orbButton and not orbButton:isDestroyed() then
    orbButton:hide()
  end
  closeQuestNpcDialog()
  save()
  if refreshEvent then
    removeEvent(refreshEvent)
    refreshEvent = nil
  end
  -- reset tracker
  trackerWindow.contentsPanel.list:destroyChildren()
  -- etykiety misji tez: sa per postac, a lista zyje do zamkniecia klienta
  if window then
    window.missionlog.missionList:destroyChildren()
    window.missionlog.currentQuest = nil
  end
  stopQuestTracking()
end

function online()
  local playerName = g_game.getCharacterName()
  if not playerName then return end -- just to be sure
  load()
  setTrackerCollapsed(trackerCollapsed)
  if refreshEvent then
    removeEvent(refreshEvent)
    refreshEvent = nil
  end
  refreshQuests()
  refreshTrackerWidgets()

  local playerName = g_game.getCharacterName()
  settings[playerName] = settings[playerName] or {}
  local settings = settings[playerName]
  local missionList = window.missionlog.missionList
  local missionDescription = window.missionlog.missionDescription

  -- Listy zyja tak dlugo jak okno, wiec obslugi podpinamy raz. Wczesniej kazde wejscie do gry
  -- dokladalo kolejna kopie i po N relogach klikniecie na liscie wolalo N obslug
  -- (audyt 26.11.2026, znalezisko 13-02).
  if not listHandlersConnected then
    listHandlersConnected = true
    connect(missionList, {
      onChildFocusChange = function(self, focusedChild)
        if focusedChild == nil then return end
        missionDescription:setText(focusedChild.description)
      end
    })

    local questList = window.questlog.questList
    connect(questList, {
      onChildFocusChange = function(self, focusedChild)
        local canTrack = focusedChild and QUEST_TARGETS[focusedChild.questId] ~= nil
        window.trackButton:setEnabled(canTrack)
        if canTrack then
          trackedQuestId = focusedChild.questId
          updateTrackerSelection()
          updateDirectionArrow()
        end
        updateTrackButton()
      end
    })
  end

  -- Start guiding immediately after login; opening the quest log is not needed.
  trackedQuestId = 1
  updateTrackerSelection()
  updateDirectionArrow()
end

function show(questlog)
  if questlog then
    window:raise()
    window:show()
    window:focus()
    window.missionlog.currentQuest = nil -- reset current quest
    window.questlog:setVisible(true)
    window.missionlog:setVisible(false)
    window.closeButton:setText('Close')
    window.showButton:setVisible(true)
    window.trackButton:setVisible(true)
    window.missionlog.missionDescription:setText('')
  else
    window.questlog:setVisible(false)
    window.missionlog:setVisible(true)
    window.closeButton:setText('Back')
    window.showButton:setVisible(false)
    window.trackButton:setVisible(false)
  end
end

function updateTrackButton()
  if not window or not window.trackButton then return end
  local selected = window.questlog.questList:getFocusedChild()
  local isTracked = selected and isQuestInTracker(selected.questId)
  window.trackButton:setText(isTracked and tr('Untrack') or tr('Track'))
end

function isQuestInTracker(questId)
  local data = settings[g_game.getCharacterName()] or {}
  local prefix = tostring(questId) .. '.'
  for missionId, enabled in pairs(data) do
    if enabled and missionId:sub(1, #prefix) == prefix then
      return true
    end
  end
  return false
end

function stopQuestTracking()
  trackedQuestId = nil
  if directionArrowRetryEvent then
    removeEvent(directionArrowRetryEvent)
    directionArrowRetryEvent = nil
  end
  if directionArrow then
    directionArrow:hide()
  end
  if directionDistanceLabel then
    directionDistanceLabel:hide()
  end
  updateTrackerSelection()
  updateTrackButton()
end

function trackSelectedQuest()
  local selected = window.questlog.questList:getFocusedChild()
  if not selected or not QUEST_TARGETS[selected.questId] then return end

  local questId = selected.questId
  local data = settings[g_game.getCharacterName()]
  local prefix = tostring(questId) .. '.'
  if isQuestInTracker(questId) then
    for missionId, enabled in pairs(data) do
      if missionId:sub(1, #prefix) == prefix then
        data[missionId] = false
        local widget = trackerWindow.contentsPanel.list[missionId]
        if widget then widget:hide() end
      end
    end
    save()
    updateTrackButton()
    return
  end

  pendingTrackerQuestId = questId
  g_game.requestQuestLine(questId)
end

function updateTrackerSelection()
  if not trackerWindow then return end
  for _, widget in ipairs(trackerWindow.contentsPanel.list:getChildren()) do
    local selected = widget.questId == trackedQuestId
    widget:setOn(selected)
    if selected and widget.questId ~= 1 then
      widget:setTooltip(tr('Click again to stop navigating'))
    elseif selected and widget.questId == 1 then
      widget:setTooltip(tr('The Beggining must always remain selected'))
    else
      widget:setTooltip(tr('Click to navigate to this quest'))
    end
  end
end

function selectTrackerQuest(questId)
  questId = tonumber(questId)
  if not questId or not QUEST_TARGETS[questId] then return end

  if trackedQuestId == questId then
    if questId == 1 then return end
    stopQuestTracking()
    return
  end

  trackedQuestId = questId
  updateTrackerSelection()
  updateTrackButton()
  updateDirectionArrow()
end

local function getDirection(dx, dy)
  local absX, absY = math.abs(dx), math.abs(dy)
  if absX == 0 and absY == 0 then return nil end

  -- Split the circle into eight equal sectors without relying on atan2.
  if absX * 1000 < absY * 414 then
    return dy > 0 and 180 or 0, 0, dy > 0 and 1 or -1
  elseif absY * 1000 < absX * 414 then
    return dx > 0 and 90 or 270, dx > 0 and 1 or -1, 0
  end

  if dx > 0 and dy > 0 then return 135, 1, 1 end
  if dx > 0 and dy < 0 then return 45, 1, -1 end
  if dx < 0 and dy > 0 then return 225, -1, 1 end
  return 315, -1, -1
end

function updateDirectionArrow()
  if not trackedQuestId or not g_game.isOnline() then return end

  local player = g_game.getLocalPlayer()
  local target = QUEST_TARGETS[trackedQuestId]
  local mapPanel = modules.game_interface and modules.game_interface.getMapPanel()
  if not player or not target or not mapPanel then return end

  local position = player:getPosition()
  if not position then
    -- The protocol can report an online game before the first map position has
    -- arrived. Retrying keeps this init callback from aborting all modules that
    -- game_interface loads after the quest log (including ground loot labels).
    if not directionArrowRetryEvent then
      directionArrowRetryEvent = scheduleEvent(function()
        directionArrowRetryEvent = nil
        updateDirectionArrow()
      end, 100)
    end
    return
  end

  if position.x == target.x and position.y == target.y and position.z == target.z then
    stopQuestTracking()
    return
  end

  local rotation, offsetX, offsetY = getDirection(target.x - position.x, target.y - position.y)
  if not rotation then
    -- Same x/y on another floor: keep a visible marker until the exact target
    -- floor is reached. The tooltip still exposes the destination z level.
    rotation, offsetX, offsetY = 0, 0, -1
  end

  if not directionArrow then
    directionArrow = g_ui.createWidget('QuestDirectionArrow', mapPanel)
  end
  if not directionDistanceLabel then
    directionDistanceLabel = g_ui.createWidget('QuestDistanceLabel', mapPanel)
  end

  -- On a square grid a diagonal step also enters one adjacent SQM, so the
  -- remaining walking distance is the larger of the horizontal/vertical gaps.
  local distance = math.max(math.abs(target.x - position.x), math.abs(target.y - position.y))

  directionArrow:setRotation(rotation)
  directionArrow:setMarginLeft(offsetX * 36)
  directionArrow:setMarginTop(offsetY * 36)
  directionArrow:setImageColor(target.kind == 'side' and '#7dff72ff' or '#ff9f2fff')
  directionArrow:setTooltip(string.format('%s: %d, %d, %d', target.name, target.x, target.y, target.z))
  directionDistanceLabel:setText(string.format('%d SQM left', distance))
  directionDistanceLabel:setMarginLeft(offsetX * 36)
  directionDistanceLabel:setMarginTop(offsetY * 36 - 27)
  directionDistanceLabel:setTooltip(directionArrow:getTooltip())
  directionArrow:show()
  directionDistanceLabel:show()
  directionArrow:raise()
  directionDistanceLabel:raise()
end

function back()
  if window:isVisible() then
    if window.questlog:isVisible() then
      window:hide()
    else
      show(true)
    end
  end
end

function showQuestLine()
  local questList = window.questlog.questList
  local child = questList:getFocusedChild()

  g_game.requestQuestLine(child.questId)
  window.missionlog.questName:setText(child.questName)
  window.missionlog.currentQuest = child.questId
end

function onGameQuestLog(quests)
  show(true)

  local questList = window.questlog.questList

  questList:destroyChildren()
  for i,questEntry in pairs(quests) do
    local id, name, completed = unpack(questEntry)

    local questLabel = g_ui.createWidget('QuestLabel', questList)
    questLabel:setChecked(i % 2 == 0)
    questLabel.questId = id -- for quest tracker
    questLabel.questName = name
    name = completed and name.." (completed)" or name
    questLabel:setText(name)
    questLabel.onDoubleClick = function()
      window.missionlog.currentQuest = id
      g_game.requestQuestLine(id)
      window.missionlog.questName:setText(questLabel.questName)
    end
  end
  questList:focusChild(questList:getFirstChild())
  local focused = questList:getFocusedChild()
  window.trackButton:setEnabled(focused and QUEST_TARGETS[focused.questId] ~= nil)
  updateTrackButton()

  -- The starting quest is tracked immediately, without requiring the player to
  -- press Track in the quest log first.
  if focused and QUEST_TARGETS[focused.questId] and not trackedQuestId then
    trackedQuestId = focused.questId
    updateTrackerSelection()
    updateTrackButton()
    updateDirectionArrow()
  end
end

function onGameQuestLine(questId, questMissions)
  -- Background refreshes used by Quest Tracker must not open the Quest Log.
  -- Only Show/double-click sets currentQuest and intentionally opens missions.
  if questId == window.missionlog.currentQuest then
    show(false)
  end
  local missionList = window.missionlog.missionList
  local trackingWholeQuest = pendingTrackerQuestId == questId
  local playerSettings = settings[g_game.getCharacterName()]

  if questId == window.missionlog.currentQuest then
    missionList:destroyChildren()
  end
  for i,questMission in pairs(questMissions) do
    local name, description = unpack(questMission)
    local widgetId = questId..'.'..i

    --questlog
    -- Etykieta misji powstaje tylko dla linii otwartej w oknie questow. Odswiezanie trackera
    -- (refreshQuests, co ok. 1-1,5 s na sledzona misje) tez tu trafia: wczesniej kazda taka
    -- odpowiedz dokladala do listy ukryta etykiete, ktorej nikt nie usuwal - kilka tysiecy na
    -- godzine, do zamkniecia klienta (audyt 26.11.2026, znalezisko 13-02).
    if questId == window.missionlog.currentQuest then
      local missionLabel = g_ui.createWidget('QuestLabel', missionList)
      missionLabel:setChecked(i % 2 == 0)
      missionLabel:setId(widgetId)
      missionLabel.questId = questId
      missionLabel.trackData = widgetId
      missionLabel:setText(name)
      missionLabel.description = description
    end

    --tracker
    local trackerLabel = trackerWindow.contentsPanel.list[widgetId]
    trackerLabel = trackerLabel or g_ui.createWidget('QuestTrackerLabel', trackerWindow.contentsPanel.list)
    trackerLabel:setId(widgetId)
    trackerLabel.questId = questId
    trackerLabel.questName:setText(QUEST_TARGETS[questId] and QUEST_TARGETS[questId].name or ('Quest ' .. questId))
    trackerLabel.description:setText(description)
    trackerLabel:setOn(questId == trackedQuestId)
    trackerLabel.onClick = function()
      selectTrackerQuest(questId)
    end
    trackerLabel:setTooltip(tr('Click to navigate to this quest'))
    if trackingWholeQuest then
      playerSettings[widgetId] = true
    end
    trackerLabel:setVisible(description:len() > 0 and playerSettings[widgetId])
  end
  local focusTarget = missionList:getFirstChild()
  if focusTarget and focusTarget:isVisible() then
    missionList:focusChild(focusTarget)
  end

  if trackingWholeQuest then
    pendingTrackerQuestId = nil
    setTrackerCollapsed(false)
    save()
    updateTrackButton()
  end
end

function refreshQuests()
  if not g_game.isOnline() then return end
  local data = settings[g_game.getCharacterName()]
  data = data or {}

  -- do not execute when questlost is in use
  if not window:isVisible() then
    for questData, track in pairs(data) do
      local id = string.split(questData, ".")[1]

      if not track then
        dispatcher[questData] = nil -- remove from dispatcher if no longer tracked
      else
        dispatcher[questData] = dispatcher[questData] or g_clock.millis()
      end

      if dispatcher[questData] and g_clock.millis() > dispatcher[questData] + callDelay + math.random(callDelay/2) then
        dispatcher[questData] = g_clock.millis()
        scheduleEvent(function()
          g_game.requestQuestLine(id) -- request update
        end, math.random(callDelay/2) )
      end
    end
  end

  refreshEvent = scheduleEvent(refreshQuests, callDelay)
end

function refreshTrackerWidgets()
  if not g_game.isOnline() then return end
  local data = settings[g_game.getCharacterName()]
  data = data or {}

  for questData, enabled in pairs(data) do
    local data = string.split(questData, ".")
    local id = tonumber(data[1])

    local widget = trackerWindow.contentsPanel.list[questData]
    if not widget then
      g_game.requestQuestLine(id)
    end
  end
end

-- json handlers
function load()
  local file = "/settings/questlog.json"
  if g_resources.fileExists(file) then
    local status, result = pcall(function()
        return json.decode(g_resources.readFileContents(file))
    end)
    if not status then
        return g_logger.error(
                   "Error while reading profiles file. To fix this problem you can delete storage.json. Details: " ..
                       result)
    end
    settings = result
  end
end

function save()
  local file = "/settings/questlog.json"
  local status, result = pcall(function() return json.encode(settings, 2) end)
  if not status then
      return g_logger.error(
                 "Error while saving profile settings. Data won't be saved. Details: " ..
                     result)
  end
  if result:len() > 100 * 1024 * 1024 then
      return g_logger.error(
                 "Something went wrong, file is above 100MB, won't be saved")
  end
  g_resources.writeFileContents(file, result)
end
