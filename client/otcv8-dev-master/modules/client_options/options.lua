local defaultOptions = {
  layout = DEFAULT_LAYOUT, -- set in init.lua
  uiFont = 'fontin-smallcaps',
  uiFontSize = 'large',
  vsync = true,
  showFps = true,
  showPing = true,
  fullscreen = false,
  classicView = not g_app.isMobile(),
  cacheMap = g_app.isMobile(),
  classicControl = not g_app.isMobile(),
  smartWalk = false,
  dash = false,
  autoChaseOverride = true,
  showStatusMessagesInConsole = true,
  showEventMessagesInConsole = true,
  showInfoMessagesInConsole = true,
  showTimestampsInConsole = true,
  showLevelsInConsole = true,
  showPrivateMessagesInConsole = true,
  showPrivateMessagesOnScreen = true,
  rightPanels = 1,
  leftPanels = g_app.isMobile() and 1 or 2,
  -- ile pikseli ponad szerokosc ze stylu dostaje kazdy pasek boczny
  sidePanelExtraWidth = 20,
  containerPanel = 8,
  backgroundFrameRate = 60,
  enableAudio = true,
  enableMusicSound = false,
  musicSoundVolume = 100,
  botSoundVolume = 100,
  enableLights = false,
  floorFading = 500,
  ambientLight = 100,
  optimizationLevel = 1,
  displayNames = true,
  displayHealth = true,
  displayMana = true,
  displayHealthOnTop = false,
  showHealthManaCircle = false,
  showHealthManaOrbs = not g_app.isMobile(),
  hidePlayerBars = false,
  highlightThingsUnderCursor = true,
  -- kursor myszy: indeksy do cursorStyles / cursorSizes ponizej
  mouseCursor = 3,
  mouseCursorSize = 2,
  topHealtManaBar = true,
  displayText = true,
  dontStretchShrink = false,
  turnDelay = 30,
  hotkeyDelay = 30,
    
  wsadWalking = false,
  -- widok rozszerzony: z czatu zostaje sam tekst, dopoki gracz nie wcisnie Enter (game_console)
  transparentChat = false,
  walkFirstStepDelay = 200,
  walkTurnDelay = 100,
  walkStairsDelay = 50,
  walkTeleportDelay = 200,
  walkCtrlTurnDelay = 150,

  topBar = true,

  -- etykiety lootu na ziemi (modules/game_lootlabels)
  lootLabels = true,
  lootLabelsHold = false,
  lootLabelsScrap = true,

  actionbar1 = true,
  actionbar2 = false,
  actionbar3 = false,
  actionbar4 = false,
  actionbar5 = false,
  actionbar6 = false,
  actionbar7 = false,
  actionbar8 = false,
  actionbar9 = false,

  actionbarLock = false,

  profile = 1,
  
  antialiasing = true
}

-- Kolejnosc musi sie zgadzac z lista opcji w interface.otui.
-- Nazwa kursora w data/cursors/cursors.otml to <styl>_<rozmiar>.
local cursorStyles = {'system', 'white', 'steel', 'steel_orb', 'steel_ring', 'steel_ruby',
                      'parchment', 'parchment_orb', 'parchment_ring', 'parchment_ruby', 'crimson',
                      'gold', 'gold_ruby', 'obsidian', 'obsidian_pearl', 'emerald', 'emerald_orb',
                      'sapphire', 'sapphire_orb', 'amethyst', 'bone', 'copper',
                      'steel_emerald', 'steel_sapphire', 'steel_amber'}
local cursorSizes = {'small', 'normal', 'medium', 'large'}
-- natywny rozmiar pliku, uzywany przez miniaturke podgladu
local cursorSizePx = {small = 24, normal = 32, medium = 48, large = 64}

local optionsWindow
local optionsButton
local optionsTabBar
local options = {}
local extraOptions = {}
local generalPanel
local interfacePanel
local cursorPanel
local fontsPanel
local consolePanel
local graphicsPanel
local audioPanel
local customPanel
local extrasPanel
local audioButton

-- kursor okna i kursor spod przyciskow ida za wyborem gracza
local function applyMouseCursor()
  -- exe sprzed wsparcia dla wlasnych kursorow nie ma tych funkcji - wtedy
  -- zostawiamy strzalke systemowa i wyszarzamy obie listy
  local supported = g_mouse.setDefaultCursor ~= nil and g_mouse.setCursorAlias ~= nil
  local style = cursorStyles[options['mouseCursor']]
  local size = cursorSizes[options['mouseCursorSize']] or 'normal'
  local custom = supported and style ~= nil and style ~= 'system'

  if cursorPanel then
    local styleCombo = cursorPanel:recursiveGetChildById('mouseCursor')
    local styleLabel = cursorPanel:recursiveGetChildById('mouseCursorLabel')
    local sizeCombo = cursorPanel:recursiveGetChildById('mouseCursorSize')
    local sizeLabel = cursorPanel:recursiveGetChildById('mouseCursorSizeLabel')
    if styleCombo then styleCombo:setEnabled(supported) end
    if styleLabel then styleLabel:setEnabled(supported) end
    if sizeCombo then sizeCombo:setEnabled(custom) end
    if sizeLabel then sizeLabel:setEnabled(custom) end

    local preview = cursorPanel:recursiveGetChildById('mouseCursorPreview')
    if preview then
      if custom then
        local px = cursorSizePx[size] or 32
        preview:setImageSource('/data/cursors/pointer_' .. style .. '_' .. size .. '.png')
        preview:setWidth(px)
        preview:setHeight(px)
      end
      preview:setVisible(custom)
    end
  end

  if not supported then
    return
  end

  if not custom then
    g_mouse.resetDefaultCursor()
    g_mouse.setCursorAlias('pointer', 'pointer_stock')
    return
  end

  local name = style .. '_' .. size
  g_mouse.setDefaultCursor(name)
  g_mouse.setCursorAlias('pointer', name)
end

function init()
  for k,v in pairs(defaultOptions) do
    g_settings.setDefault(k, v)
    options[k] = v
  end
  for _, v in ipairs(g_extras.getAll()) do
	  extraOptions[v] = g_extras.get(v)
    g_settings.setDefault("extras_" .. v, extraOptions[v])
  end

  optionsWindow = g_ui.displayUI('options')
  optionsWindow:hide()

  optionsTabBar = optionsWindow:getChildById('optionsTabBar')
  optionsTabBar:setContentWidget(optionsWindow:getChildById('optionsTabContent'))

  g_keyboard.bindKeyDown('Ctrl+Shift+F', function() toggleOption('fullscreen') end)
  g_keyboard.bindKeyDown('Ctrl+N', toggleDisplays)

  generalPanel = g_ui.loadUI('game')
  optionsTabBar:addTab(tr('Game'), generalPanel, '/images/optionstab/game')
  
  interfacePanel = g_ui.loadUI('interface')
  optionsTabBar:addTab(tr('Interface'), interfacePanel, '/images/optionstab/game')  

  consolePanel = g_ui.loadUI('console')
  optionsTabBar:addTab(tr('Console'), consolePanel, '/images/optionstab/console')

  graphicsPanel = g_ui.loadUI('graphics')
  optionsTabBar:addTab(tr('Graphics'), graphicsPanel, '/images/optionstab/graphics')

  audioPanel = g_ui.loadUI('audio')
  optionsTabBar:addTab(tr('Audio'), audioPanel, '/images/optionstab/audio')


  extrasPanel = g_ui.createWidget('OptionPanel')
  for _, v in ipairs(g_extras.getAll()) do
    local extrasButton = g_ui.createWidget('OptionCheckBox')
    extrasButton:setId(v)
    extrasButton:setText(g_extras.getDescription(v))
    extrasPanel:addChild(extrasButton)
  end
  if not g_game.getFeature(GameNoDebug) and not g_app.isMobile() then
    optionsTabBar:addTab(tr('Extras'), extrasPanel, '/images/optionstab/extras')
  end

  customPanel = g_ui.loadUI('custom')
  optionsTabBar:addTab(tr('Custom'), customPanel, '/images/optionstab/features')

  cursorPanel = g_ui.loadUI('cursor')
  optionsTabBar:addTab(tr('Cursor'), cursorPanel, '/images/optionstab/cursor')

  fontsPanel = g_ui.loadUI('fonts')
  optionsTabBar:addTab(tr('Fonts'), fontsPanel, '/images/optionstab/fonts')

  optionsButton = modules.client_topmenu.addLeftButton('optionsButton', tr('Options'), '/images/topbuttons/options', toggle)
  audioButton = modules.client_topmenu.addLeftButton('audioButton', tr('Audio'), '/images/topbuttons/audio', function() toggleOption('enableAudio') end)
  if g_app.isMobile() then
    audioButton:hide()
  end
  
  addEvent(function() setup() end)
  
  connect(g_game, { onGameStart = online,
                     onGameEnd = offline })                    
end

function terminate()
  disconnect(g_game, { onGameStart = online,
                     onGameEnd = offline })  

  g_keyboard.unbindKeyDown('Ctrl+Shift+F')
  g_keyboard.unbindKeyDown('Ctrl+N')
  optionsWindow:destroy()
  optionsButton:destroy()
  audioButton:destroy()
end

function setup()
  -- Fonts are imported before options setup. Populate silently so opening the
  -- selector never overwrites the saved choice with its first entry.
  local fontCombo = fontsPanel:getChildById('uiFont')
  fontCombo.onOptionChange = nil
  fontCombo:clearOptions()
  for _, family in ipairs(modules.client_styles.getFontFamilies()) do
    fontCombo:addOption(family.name, family.id)
  end
  fontCombo.onOptionChange = function(widget)
    local selected = widget:getCurrentOption()
    if selected then setOption('uiFont', selected.data) end
  end

  local sizeCombo = fontsPanel:getChildById('uiFontSize')
  sizeCombo.onOptionChange = nil
  sizeCombo:clearOptions()
  for _, size in ipairs(modules.client_styles.getFontSizes()) do
    sizeCombo:addOption(tr(size.name), size.id)
  end
  sizeCombo.onOptionChange = function(widget)
    local selected = widget:getCurrentOption()
    if selected then setOption('uiFontSize', selected.data) end
  end

  -- load options
  for k,v in pairs(defaultOptions) do
    if type(v) == 'boolean' then
      setOption(k, g_settings.getBoolean(k), true)
    elseif type(v) == 'number' then
      setOption(k, g_settings.getNumber(k), true)
    elseif type(v) == 'string' then
      setOption(k, g_settings.getString(k), true)
    end
  end
  
  for _, v in ipairs(g_extras.getAll()) do
    g_extras.set(v, g_settings.getBoolean("extras_" .. v))
    local widget = extrasPanel:recursiveGetChildById(v)
    if widget then
      widget:setChecked(g_extras.get(v))
    end
  end  
  
  if g_game.isOnline() then
    online()
  end  
end

function toggle()
  if optionsWindow:isVisible() then
    hide()
  else
    show()
  end
end

function show()
  optionsWindow:show()
  optionsWindow:raise()
  optionsWindow:focus()
end

function hide()
  optionsWindow:hide()
end

function toggleDisplays()
  if options['displayNames'] and options['displayHealth'] and options['displayMana'] then
    setOption('displayNames', false)
  elseif options['displayHealth'] then
    setOption('displayHealth', false)
    setOption('displayMana', false)
  else
    if not options['displayNames'] and not options['displayHealth'] then
      setOption('displayNames', true)
    else
      setOption('displayHealth', true)
      setOption('displayMana', true)
    end
  end
end

function toggleOption(key) 
  setOption(key, not getOption(key))
end

function setOption(key, value, force)
  if key == 'layout' then
    value = value:lower()
    if value == 'default' then
      value = DEFAULT_LAYOUT
    end
  elseif key == 'rightPanels' then
    value = math.max(1, math.min(3, tonumber(value) or 1))
  elseif key == 'leftPanels' then
    -- This option stores the combobox index: 1 means no left panel.
    value = math.max(1, math.min(4, tonumber(value) or 1))
  end

  if extraOptions[key] ~= nil then
    g_extras.set(key, value)
    g_settings.set("extras_" .. key, value)
    if key == "debugProxy" and modules.game_proxy then
      if value then
        modules.game_proxy.show()
      else
        modules.game_proxy.hide()      
      end
    end
    return
  end
  
  if modules.game_interface == nil then
    return
  end
   
  if not force and options[key] == value then return end
  local gameMapPanel = modules.game_interface.getMapPanel()

  if key == 'uiFont' then
    value = modules.client_styles.setFontFamily(value)
  elseif key == 'uiFontSize' then
    value = modules.client_styles.setFontSize(value)
  elseif key == 'vsync' then
    g_window.setVerticalSync(value)
  elseif key == 'showFps' then
    modules.client_topmenu.setFpsVisible(value)
    if modules.game_stats and modules.game_stats.ui.fps then
      modules.game_stats.ui.fps:setVisible(value)
    end
  elseif key == 'showPing' then
    modules.client_topmenu.setPingVisible(value)
    if modules.game_stats and modules.game_stats.ui.ping then
      modules.game_stats.ui.ping:setVisible(value)
    end
  elseif key == 'fullscreen' then
    g_window.setFullscreen(value)
  elseif key == 'enableAudio' then
    if g_sounds ~= nil then
      g_sounds.setAudioEnabled(value)
    end
    if value then
      audioButton:setIcon('/images/topbuttons/audio')
    else
      audioButton:setIcon('/images/topbuttons/audio_mute')
    end
  elseif key == 'enableMusicSound' then
    if g_sounds ~= nil then
      g_sounds.getChannel(SoundChannels.Music):setEnabled(value)
    end
  elseif key == 'musicSoundVolume' then
    if g_sounds ~= nil then
      g_sounds.getChannel(SoundChannels.Music):setGain(value/100)
    end
    audioPanel:getChildById('musicSoundVolumeLabel'):setText(tr('Music volume: %d', value))
  elseif key == 'botSoundVolume' then
    if g_sounds ~= nil then
      g_sounds.getChannel(SoundChannels.Bot):setGain(value/100)
    end
    audioPanel:getChildById('botSoundVolumeLabel'):setText(tr('Bot sound volume: %d', value))    
  elseif key == 'showHealthManaCircle' then
    modules.game_healthinfo.healthCircle:setVisible(value)
    modules.game_healthinfo.healthCircleFront:setVisible(value)
    modules.game_healthinfo.manaCircle:setVisible(value)
    modules.game_healthinfo.manaCircleFront:setVisible(value)
  elseif key == 'showHealthManaOrbs' then
    if modules.game_healthinfo and modules.game_healthinfo.setOrbsVisible then
      modules.game_healthinfo.setOrbsVisible(value)
    end
  elseif key == 'backgroundFrameRate' then
    local text, v = value, value
    if value <= 0 or value >= 201 then text = 'max' v = 0 end
    graphicsPanel:getChildById('backgroundFrameRateLabel'):setText(tr('Game framerate limit: %s', text))
    g_app.setMaxFps(v)
  elseif key == 'enableLights' then
    gameMapPanel:setDrawLights(value and options['ambientLight'] < 100)
    graphicsPanel:getChildById('ambientLight'):setEnabled(value)
    graphicsPanel:getChildById('ambientLightLabel'):setEnabled(value)
  elseif key == 'floorFading' then
    gameMapPanel:setFloorFading(value)
    interfacePanel:getChildById('floorFadingLabel'):setText(tr('Floor fading: %s ms', value))
  elseif key == 'sidePanelExtraWidth' then
    interfacePanel:getChildById('sidePanelExtraWidthLabel'):setText(tr('Extra side panel width: %s px', value))
  elseif key == 'ambientLight' then
    graphicsPanel:getChildById('ambientLightLabel'):setText(tr('Ambient light: %s%%', value))
    gameMapPanel:setMinimumAmbientLight(value/100)
    gameMapPanel:setDrawLights(options['enableLights'] and value < 100)
  elseif key == 'optimizationLevel' then
    g_adaptiveRenderer.setLevel(value - 2)
  elseif key == 'displayNames' then
    gameMapPanel:setDrawNames(value)
  elseif key == 'displayHealth' then
    gameMapPanel:setDrawHealthBars(value)
  elseif key == 'displayMana' then
    gameMapPanel:setDrawManaBar(value)
  elseif key == 'displayHealthOnTop' then
    gameMapPanel:setDrawHealthBarsOnTop(value)
  elseif key == 'hidePlayerBars' then
    gameMapPanel:setDrawPlayerBars(value)
  elseif key == 'topHealtManaBar' then
    modules.game_healthinfo.topHealthBar:setVisible(value)
    modules.game_healthinfo.topManaBar:setVisible(value)
  elseif key == 'displayText' then
    gameMapPanel:setDrawTexts(value)
  elseif key == 'dontStretchShrink' then
    addEvent(function()
      modules.game_interface.updateStretchShrink()
    end)
  elseif key == 'dash' then
    if value then
      g_game.setMaxPreWalkingSteps(2)
    else 
      g_game.setMaxPreWalkingSteps(1)    
    end
  elseif key == 'wsadWalking' then
    if modules.game_console and modules.game_console.consoleToggleChat:isChecked() ~= value then
      modules.game_console.consoleToggleChat:setChecked(value)
    end
  elseif key == 'transparentChat' then
    -- force = wczytanie zapisanych ustawien, nie klikniecie gracza
    if modules.game_console and modules.game_console.onTransparentChatOption then
      modules.game_console.onTransparentChatOption(value, not force)
    end
  elseif key == 'hotkeyDelay' then
    generalPanel:getChildById('hotkeyDelayLabel'):setText(tr('Hotkey delay: %s ms', value))  
  elseif key == 'walkFirstStepDelay' then
    generalPanel:getChildById('walkFirstStepDelayLabel'):setText(tr('Walk delay after first step: %s ms', value))  
  elseif key == 'walkTurnDelay' then
    generalPanel:getChildById('walkTurnDelayLabel'):setText(tr('Walk delay after turn: %s ms', value))  
  elseif key == 'walkStairsDelay' then
    generalPanel:getChildById('walkStairsDelayLabel'):setText(tr('Walk delay after floor change: %s ms', value))  
  elseif key == 'walkTeleportDelay' then
    generalPanel:getChildById('walkTeleportDelayLabel'):setText(tr('Walk delay after teleport: %s ms', value))  
  elseif key == 'walkCtrlTurnDelay' then
    generalPanel:getChildById('walkCtrlTurnDelayLabel'):setText(tr('Walk delay after ctrl turn: %s ms', value))  
  elseif key == 'lootLabels' or key == 'lootLabelsHold' or key == 'lootLabelsScrap' then
    if modules.game_lootlabels then
      modules.game_lootlabels.setOption(key, value)
    end
  elseif key == "antialiasing" then
    g_app.setSmooth(value)
  end

  -- change value for keybind updates
  for _,panel in pairs(optionsTabBar:getTabsPanel()) do
    local widget = panel:recursiveGetChildById(key)
    if widget then
      if widget:getStyle().__class == 'UICheckBox' then
        widget:setChecked(value)
      elseif widget:getStyle().__class == 'UIScrollBar' then
        widget:setValue(value)
      elseif widget:getStyle().__class == 'UIComboBox' then
        if key == 'layout' or key == 'uiFont' or key == 'uiFontSize' then
          widget:setCurrentOptionByData(value, true)
          break
        end
        if type(value) == "string" then
          widget:setCurrentOption(value, true)
          break
        end
        if value == nil or value < 1 then 
          value = 1
        end
        if widget.currentIndex ~= value then
          widget:setCurrentIndex(value, true)
        end
      end      
      break
    end
  end
  
  g_settings.set(key, value)
  options[key] = value

  if key == 'uiFont' or key == 'uiFontSize' then
    g_settings.save()
  end

  if key == "profile" then
    modules.client_profiles.onProfileChange()
  end
  
  if key == 'classicView' or key == 'rightPanels' or key == 'leftPanels' or key == 'cacheMap' then
    modules.game_interface.refreshViewMode()    
  elseif key == 'sidePanelExtraWidth' then
    modules.game_interface.updateSidePanelsWidth()
  elseif key:find("actionbar") then
    modules.game_actionbar.show()
  end

  if key == 'topBar' then
    modules.game_topbar.show()
  end

  if key == 'mouseCursor' or key == 'mouseCursorSize' then
    applyMouseCursor()
  end
end

function getOption(key)
  return options[key]
end

function addTab(name, panel, icon)
  optionsTabBar:addTab(name, panel, icon)
end

function addButton(name, func, icon)
  optionsTabBar:addButton(name, func, icon)
end

-- hide/show

function online()
  setLightOptionsVisibility(not g_game.getFeature(GameForceLight))
  g_app.setSmooth(g_settings.getBoolean("antialiasing"))
end

function offline()
  setLightOptionsVisibility(true)
end

-- classic view

-- graphics
function setLightOptionsVisibility(value)
  graphicsPanel:getChildById('enableLights'):setEnabled(value)
  graphicsPanel:getChildById('ambientLightLabel'):setEnabled(value)
  graphicsPanel:getChildById('ambientLight'):setEnabled(value)  
  interfacePanel:getChildById('floorFading'):setEnabled(value)
  interfacePanel:getChildById('floorFadingLabel'):setEnabled(value)
  interfacePanel:getChildById('floorFadingLabel2'):setEnabled(value)  
end
