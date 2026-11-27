-- Kreator postaci, otwierany z listy postaci.
--
-- Dane (wokacje, miasta, dozwolone outfity) przychodza z api/client.php, wiec
-- klient nie powiela konfiguracji serwera - dodanie wokacji nie wymaga zmian tutaj.

CreateCharacter = {}

local COLOR_BUTTONS = {
  {id = 'colorHead', part = 'head'},
  {id = 'colorBody', part = 'body'},
  {id = 'colorLegs', part = 'legs'},
  {id = 'colorFeet', part = 'feet'}
}
local PALETTE_COLUMNS = 19
local PALETTE_ROWS = 7

local window
local creature
local colorPanel
local vocationPanel
local townSelector
local nameEdit
local statusLabel
local createButton
local classNameLabel
local classDescriptionLabel
local summarySex
local summaryTown
local outfitLabel

local sexGroup
local vocationGroup
local colorGroup
local paletteGroup

local gameData = nil
local outfitList = {}
local outfitIndex = 1
local outfit = {type = 0, head = 0, body = 0, legs = 0, feet = 0, addons = 0, mount = 0}
local selectedVocation = nil
local selectedSex = 1
local selectedPart = 'head'
local busy = false
local loading = false

-- private functions

local function setStatus(text, color)
  statusLabel:setText(text or '')
  statusLabel:setColor(color or '#e05a4f')
end

local function setBusy(value)
  busy = value
  createButton:setEnabled(not value)
end

local function updateSummary()
  summarySex:setText(tr('Sex') .. ': ' .. (selectedSex == 1 and tr('Male') or tr('Female')))
  summaryTown:setText(tr('Hometown') .. ': ' .. (townSelector:getText() or ''))

  if selectedVocation then
    classNameLabel:setText(selectedVocation.name)
    classDescriptionLabel:setText(selectedVocation.description or '')
  else
    classNameLabel:setText(tr('No class selected'))
    classDescriptionLabel:setText('')
  end
end

local function updatePreview()
  creature:setOutfit(outfit)
  if #outfitList > 1 then
    outfitLabel:setText(tr('Look %s of %s', outfitIndex, #outfitList))
  else
    outfitLabel:setText('')
  end
end

-- Zaznacza w palecie kolor aktualnie edytowanej czesci outfitu.
local function syncPalette()
  local index = outfit[selectedPart] or 0
  local box = colorPanel:getChildById('color' .. index)
  if box then
    paletteGroup:selectWidget(box, true)
  else
    paletteGroup:clearSelected()
  end
end

local function buildPalette()
  colorPanel:destroyChildren()
  if paletteGroup then
    paletteGroup:destroy()
  end
  paletteGroup = UIRadioGroup.create()

  for row = 0, PALETTE_ROWS - 1 do
    for column = 0, PALETTE_COLUMNS - 1 do
      local index = row * PALETTE_COLUMNS + column
      local box = g_ui.createWidget('CreatorColorBox', colorPanel)
      box:setId('color' .. index)
      box:setImageColor(getOutfitColor(index))
      box.colorIndex = index
      paletteGroup:addWidget(box)
    end
  end

  paletteGroup.onSelectionChange = function(group, selected)
    if not selected then return end
    outfit[selectedPart] = selected.colorIndex
    updatePreview()
  end
end

local function applyOutfitList()
  if not gameData then return end

  local outfits = gameData.outfits or {}
  outfitList = (selectedSex == 1) and (outfits.male or {}) or (outfits.female or {})
  if #outfitList == 0 then
    outfitList = {selectedSex == 1 and 128 or 136}
  end

  if outfitIndex > #outfitList then
    outfitIndex = 1
  end
  outfit.type = outfitList[outfitIndex]
  updatePreview()
end

local function buildVocations()
  vocationPanel:destroyChildren()
  if vocationGroup then
    vocationGroup:destroy()
  end
  vocationGroup = UIRadioGroup.create()

  local vocations = gameData and gameData.vocations or {}
  -- Panel bywa jeszcze nierozlozony (okno startuje ukryte), wiec pilnujemy szerokosci.
  local width = vocationPanel:getWidth()
  if width <= 0 then
    width = 154
  end

  for _, vocation in ipairs(vocations) do
    local box = g_ui.createWidget('CreatorBox', vocationPanel)
    box:setText(vocation.name)
    box:setWidth(width)
    box.vocation = vocation
    vocationGroup:addWidget(box)
  end

  if #vocations > 0 then
    vocationPanel:setHeight(#vocations * 20 + (#vocations - 1) * 2)
  end

  vocationGroup.onSelectionChange = function(group, selected)
    selectedVocation = selected and selected.vocation or nil
    updateSummary()
  end

  local first = vocationPanel:getChildByIndex(1)
  if first then
    vocationGroup:selectWidget(first)
  end
end

local function buildTowns()
  townSelector:clearOptions()
  local towns = gameData and gameData.towns or {}
  for _, town in ipairs(towns) do
    townSelector:addOption(town.name, town.id)
  end
  if #towns > 0 then
    townSelector:setCurrentIndex(1)
  end
  updateSummary()
end

local function onGameData(result, err)
  loading = false

  if err then
    setStatus(err)
    return
  end

  gameData = result
  buildVocations()
  buildTowns()
  applyOutfitList()
  syncPalette()
  setStatus('')
end

local function loadGameData()
  if gameData or loading then return end
  loading = true
  setStatus(tr('Loading character options...'), '#e7c766')
  AccountService.request('game_data', {}, onGameData)
end

local function onCreateResult(result, err)
  setBusy(false)

  if err then
    return setStatus(err)
  end

  local name = result.name or nameEdit:getText()
  window:hide()

  local infoBox = displayInfoBox(tr('Create Character'), tr('%s is ready to play.', name))
  infoBox.onOk = function()
    -- W grze nie wracamy do logowania - nowa postac czeka na liscie po wylogowaniu.
    if g_game.isOnline() then
      return
    end

    -- Lista postaci przychodzi z serwera logowania, wiec po prostu logujemy sie
    -- ponownie - nowa postac pojawi sie na swiezej liscie.
    if EnterGame and G.account and G.account:len() > 0 then
      EnterGame.doLogin(G.account, G.password, G.authenticatorToken)
    elseif CharacterList then
      CharacterList.show()
    end
  end
end

-- public functions

function CreateCharacter.init()
  if USE_NEW_ENERGAME then return end

  window = g_ui.displayUI('createcharacter')
  window:hide()

  creature = window.lookColumn.previewPanel.creature
  colorPanel = window.lookColumn.colorPanel
  vocationPanel = window.classColumn.vocationPanel
  townSelector = window.classColumn.townSelector
  nameEdit = window.summaryColumn.nameEdit
  classNameLabel = window.summaryColumn.classNameLabel
  classDescriptionLabel = window.summaryColumn.classDescriptionLabel
  summarySex = window.summaryColumn.summarySex
  summaryTown = window.summaryColumn.summaryTown
  outfitLabel = window.lookColumn.previewPanel.outfitLabel
  statusLabel = window:getChildById('statusLabel')
  createButton = window:getChildById('createButton')

  creature:setAutoRotating(true)
  creature:setAnimate(true)

  sexGroup = UIRadioGroup.create()
  sexGroup:addWidget(window.classColumn.maleButton)
  sexGroup:addWidget(window.classColumn.femaleButton)
  sexGroup.onSelectionChange = function(group, selected)
    if not selected then return end
    selectedSex = (selected:getId() == 'maleButton') and 1 or 0
    applyOutfitList()
    updateSummary()
  end

  colorGroup = UIRadioGroup.create()
  for _, entry in ipairs(COLOR_BUTTONS) do
    local button = window.lookColumn[entry.id]
    button.colorPart = entry.part
    colorGroup:addWidget(button)
  end
  colorGroup.onSelectionChange = function(group, selected)
    if not selected then return end
    selectedPart = selected.colorPart
    syncPalette()
  end

  townSelector.onOptionChange = function()
    updateSummary()
  end

  buildPalette()
end

function CreateCharacter.terminate()
  if paletteGroup then
    paletteGroup:destroy()
    paletteGroup = nil
  end
  if vocationGroup then
    vocationGroup:destroy()
    vocationGroup = nil
  end
  if colorGroup then
    colorGroup:destroy()
    colorGroup = nil
  end
  if sexGroup then
    sexGroup:destroy()
    sexGroup = nil
  end
  if window then
    window:destroy()
    window = nil
  end
  CreateCharacter = nil
end

function CreateCharacter.show()
  if not window then return end
  if not AccountService.isAvailable() then
    return displayErrorBox(tr('Create Character'), tr('This client has no account service configured.'))
  end
  if not G.account or G.account:len() == 0 then
    return displayErrorBox(tr('Create Character'), tr('Log in first to create a character.'))
  end

  nameEdit:clearText()
  setBusy(false)
  setStatus('')

  -- Outfit rysuje sie tylko z zaladowanymi Tibia.dat/.spr - po zalogowaniu na
  -- liste postaci zawsze sa, ale wolimy zapisac to jawnie niz zgadywac.
  local thingsLoaded = modules.game_things and modules.game_things.isLoaded()
  window.lookColumn.previewPanel:setVisible(thingsLoaded)

  selectedSex = 1
  sexGroup:selectWidget(window.classColumn.maleButton, true)
  window.classColumn.maleButton:setChecked(true)
  window.classColumn.femaleButton:setChecked(false)

  selectedPart = 'head'
  colorGroup:selectWidget(window.lookColumn.colorHead, true)
  window.lookColumn.colorHead:setChecked(true)

  outfit = {type = 0, head = 0, body = 0, legs = 0, feet = 0, addons = 0, mount = 0}
  outfitIndex = 1

  if gameData then
    applyOutfitList()
    syncPalette()
  else
    loadGameData()
  end

  if CharacterList and CharacterList.isVisible() then
    CharacterList.hide()
  end

  window:show()
  window:raise()
  window:focus()
  -- focus() siega tylko jeden poziom w gore, wiec kolumne i pole ustawiamy osobno.
  window.summaryColumn:focus()
  nameEdit:focus()
end

function CreateCharacter.hide()
  if not window then return end
  window:hide()
  if g_game.isOnline() then return end

  -- Wracamy tam, skad przyszlismy: na liste postaci, a gdy jej nie ma (np. konto
  -- bez zadnej postaci zamknelo okno logowania) - do okna logowania.
  if CharacterList then
    CharacterList.show()
  end
  if EnterGame and (not CharacterList or not CharacterList.isVisible()) then
    EnterGame.show()
  end
end

function CreateCharacter.isVisible()
  return window ~= nil and window:isVisible()
end

function CreateCharacter.changeOutfit(direction)
  if #outfitList == 0 then return end

  outfitIndex = outfitIndex + direction
  if outfitIndex < 1 then
    outfitIndex = #outfitList
  elseif outfitIndex > #outfitList then
    outfitIndex = 1
  end

  outfit.type = outfitList[outfitIndex]
  updatePreview()
end

function CreateCharacter.submit()
  if not window or busy then return end

  local name = nameEdit:getText():trim()
  if name:len() == 0 then
    return setStatus(tr('You need to enter a character name.'))
  end
  if not selectedVocation then
    return setStatus(tr('Please choose a class.'))
  end

  local town = townSelector:getCurrentOption()
  if not town or not town.data then
    return setStatus(tr('Please choose a hometown.'))
  end

  setBusy(true)
  setStatus(tr('Creating character...'), '#e7c766')

  AccountService.request('create_character', {
    account = G.account,
    password = G.password,
    name = name,
    vocation = selectedVocation.id,
    town = town.data,
    sex = selectedSex,
    outfit = {
      type = outfit.type,
      head = outfit.head,
      body = outfit.body,
      legs = outfit.legs,
      feet = outfit.feet
    }
  }, onCreateResult)
end
