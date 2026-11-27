-- Remap UI fonts through the existing native onFontChange signal. Keeping the
-- source font on each widget preserves its size/weight and makes Default exact.
local defaultFont = 'verdana-11px-antialised'
local sourceFonts = {
  'verdana-9px', 'verdana-9px-bold', 'verdana-9px-italic',
  'verdana-11px-antialised', 'verdana-11px-monochrome', 'verdana-11px-rounded',
  'small-9px', 'terminus-10px', 'terminus-14px-bold', 'sans-bold-16px', 'cipsoftFont'
}
local fontFamilies = {
  {id = 'fontin-smallcaps', name = 'Fontin Small Caps'},
  {id = 'default', name = 'Default (Verdana)'},
  {id = 'fontin', name = 'Fontin'},
  {id = 'fontin-sans', name = 'Fontin Sans'},
  {id = 'avqest', name = 'AvQest'},
  {id = 'blade2', name = 'Blade 2'},
  {id = 'bildad', name = 'Bildad'}
}
local familiesById = {}
local originalNames = {}
local fontMaps = {}
local activeFamily = 'fontin-smallcaps'
local activeSize = 'large'
local fontSizes = {
  {id = 'small', name = 'Small'},
  {id = 'normal', name = 'Normal'},
  {id = 'large', name = 'Large'}
}
local largeFonts = {
  default = 'ui-large-verdana', fontin = 'ui-large-fontin',
  ['fontin-smallcaps'] = 'ui-large-fontin-smallcaps',
  ['fontin-sans'] = 'ui-large-fontin-sans',
  avqest = 'avqest-terminus-14px-bold', blade2 = 'blade2-terminus-14px-bold',
  bildad = 'bildad-terminus-14px-bold'
}
local bodyFonts = {
  ['verdana-11px-antialised'] = true,
  ['verdana-11px-monochrome'] = true,
  ['verdana-11px-rounded'] = true
}
local fontSelectionStarted = false
-- The widget's native Lua fields own its state until internalDestroy releases
-- them. Weak keys retain detached tab panels, but cannot retain destroyed UI.
-- Use the stable state table, not userdata: the engine can return new wrappers.
local widgetStates = setmetatable({}, {__mode = 'k'})

for _, source in ipairs(sourceFonts) do originalNames[source] = source end

-- The native font atlas is 2048 x 2048. Reuse the same face for equivalent
-- UI roles, and keep tiny counters / the monospace developer console intact.
local mappedSources = {
  ['verdana-9px'] = 'verdana-9px',
  ['verdana-9px-bold'] = 'verdana-9px-bold',
  ['verdana-9px-italic'] = 'verdana-9px-italic',
  ['verdana-11px-antialised'] = 'verdana-11px-antialised',
  ['verdana-11px-monochrome'] = 'verdana-11px-antialised',
  ['verdana-11px-rounded'] = 'verdana-11px-antialised',
  ['terminus-14px-bold'] = 'terminus-14px-bold',
  ['sans-bold-16px'] = 'sans-bold-16px'
}
for _, family in ipairs(fontFamilies) do
  familiesById[family.id] = family
  local mapping = {}
  fontMaps[family.id] = mapping
  for _, source in ipairs(sourceFonts) do
    local suffix = mappedSources[source]
    if family.id ~= 'default' and suffix then
      local prefix = family.id
      local singleFace = prefix == 'avqest' or prefix == 'blade2' or prefix == 'bildad'
      if singleFace and (source == 'verdana-9px-bold' or source == 'verdana-9px-italic') then
        suffix = 'verdana-9px'
      elseif prefix == 'fontin-smallcaps' and (source:find('bold') or source:find('italic')) then
        prefix = 'fontin'
      end
      local target = prefix .. '-' .. suffix
      mapping[source] = target
      originalNames[target] = originalNames[target] or source
    end
  end
end

for _, name in pairs(largeFonts) do
  -- Only new, dedicated body sizes have an unambiguous reverse mapping.
  if name:sub(1, 9) == 'ui-large-' then originalNames[name] = defaultFont end
end

local function resolveFont(source)
  if bodyFonts[source] then
    if activeSize == 'large' and g_fonts.fontExists(largeFonts[activeFamily]) then
      return largeFonts[activeFamily]
    elseif activeSize == 'small' then
      return fontMaps[activeFamily]['verdana-9px'] or 'verdana-9px'
    end
  end
  return fontMaps[activeFamily][source] or source
end

local function rememberWidget(widget)
  local state = widget._clientFontState
  if not state then
    local font = widget:getFont()
    -- A new unstyled widget uses the current default, which can be a size
    -- alias also used by captions/headings. Its logical role is still body.
    local source = font == resolveFont(defaultFont) and defaultFont or (originalNames[font] or font)
    state = {widget = widget, source = source}
    widget._clientFontState = state
  end
  widgetStates[state] = true
  return state
end

-- Liczbe sztuk na stosie rysuje UIItem::drawSelf czcionka widgetu, stalym jasnoszarym
-- kolorem i bez cienia. Czytelna jest tylko obrysowana verdana-11px-rounded ze stylu Item;
-- rodziny z wyboru gracza (Fontin itd.) nie maja obrysu i cyfry zlewaja sie z jasnymi
-- monetami. Dlatego przedmioty zawsze zachowuja czcionke ze swojego stylu.
local function keepsStyleFont(widget)
  return widget:getClassName() == 'UIItem'
end

local function applyWidgetFont(widget, state)
  local target = keepsStyleFont(widget) and state.source or resolveFont(state.source)
  state.applying = true
  if widget:getFont() ~= target then
    widget:setFont(target)
  end
  if widget.setPlaceholderFont then
    widget:setPlaceholderFont(target)
  end
  state.applying = false
end

local function onWidgetFontChange(widget, font)
  if widget:isDestroyed() then return end
  local state = rememberWidget(widget)
  if state.applying then return end
  state.source = originalNames[font] or font
  applyWidgetFont(widget, state)
end

local function onWidgetCreate(widget)
  if widget:isDestroyed() then return end
  applyWidgetFont(widget, rememberWidget(widget))
end

local function rememberTree(widget)
  if not widget or widget:isDestroyed() then return end
  rememberWidget(widget)
  for _, child in ipairs(widget:getChildren()) do
    rememberTree(child)
  end
end

function isFontFamilyAvailable(id)
  if not familiesById[id] then return false end
  if id == 'default' then return true end
  for _, target in pairs(fontMaps[id]) do
    if not g_fonts.fontExists(target) then return false end
  end
  return true
end

function getFontFamilies()
  local available = {}
  for _, family in ipairs(fontFamilies) do
    if isFontFamilyAvailable(family.id) then
      table.insert(available, {id = family.id, name = family.name})
    end
  end
  return available
end

function getFontFamily()
  return activeFamily
end

local function refreshFonts()
  g_fonts.setDefaultFont(resolveFont(defaultFont))
  rememberTree(g_ui.getRootWidget())
  for state in pairs(widgetStates) do
    if state.widget:isDestroyed() then
      widgetStates[state] = nil
    else
      applyWidgetFont(state.widget, state)
    end
  end
end

function getFontSizes()
  return fontSizes
end

function getFontSize()
  return activeSize
end

function setFontSize(id)
  if id ~= 'small' and id ~= 'large' then id = 'normal' end
  activeSize = id
  refreshFonts()
  return activeSize
end

function setFontFamily(id)
  if not isFontFamilyAvailable(id) then id = 'default' end
  activeFamily = id
  refreshFonts()
  return activeFamily
end

function initFontSelection()
  connect(UIWidget, {onCreate = onWidgetCreate, onFontChange = onWidgetFontChange})
  fontSelectionStarted = true
  -- Wlacz domyslna rodzine/rozmiar od razu; client_options i tak nadpisze to
  -- zapisanym wyborem gracza, ale do tego czasu stan modulu zgadza sie z silnikiem.
  refreshFonts()
end

function terminateFontSelection()
  if not fontSelectionStarted then return end
  activeSize = 'normal'
  setFontFamily('default')
  disconnect(UIWidget, {onCreate = onWidgetCreate, onFontChange = onWidgetFontChange})
  for state in pairs(widgetStates) do
    if not state.widget:isDestroyed() then state.widget._clientFontState = nil end
  end
  widgetStates = setmetatable({}, {__mode = 'k'})
  fontSelectionStarted = false
end
