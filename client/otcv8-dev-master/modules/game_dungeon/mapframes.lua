-- Kolor należy do konkretnego przedmiotu i przychodzi w jego pakiecie.
-- Ramka jest obrazem slotu; nie tworzymy nakładek ani zapytań do serwera.
local FRAME_ATTRIBUTE = 1
local frameImages = {
 [1]='rarity_frames/magic', [2]='rarity_frames/rare',
 [3]='rarity_frames/legendary', [4]='rarity_frames/unique', [5]='rarity_frames/mythic',
 [101]='map_frames/aquatic', [102]='map_frames/infernal', [103]='map_frames/frozen',
 [104]='map_frames/toxic', [105]='map_frames/necrotic', [106]='map_frames/storm',
 [107]='map_frames/ancient', [108]='map_frames/abyssal',
 -- 201: corrupted flame (clientframe w items.xml), kolor korupcji
 [201]='rarity_frames/corrupted'
}
-- pushObject tworzy różne userdata tego samego UIItem. Nie używamy ich jako
-- kluczy stanu: pola widgetu są wspólne dla wszystkich jego referencji Lua.
-- Rejestr state -> widget służy wyłącznie do sprzątania przy wylogowaniu.
local framed = {}
local active = false
local originalSetItem
local wrappedSetItem

local function originalSource(widget)
 if widget.itemFrameBaseSource ~= nil then return widget.itemFrameBaseSource end
 local style = widget:getStyle() or {}
 local source = style['image-source'] or ''
 -- Przy przeładowaniu modułu styl błogosławieństwa może już być aktywny.
 if widget:isOn() and style['$on'] and style['$on']['image-source'] then
  source = style['$on']['image-source']
 end
 return source
end

local function snapshot(widget)
 return {
  source=originalSource(widget), clip=widget:getImageClip(), rect=widget:getImageRect(),
  smooth=widget:isImageSmooth(), top=widget:getImageBorderTop(),
  right=widget:getImageBorderRight(), bottom=widget:getImageBorderBottom(),
  left=widget:getImageBorderLeft(),
  padding={top=widget:getPaddingTop(), right=widget:getPaddingRight(),
           bottom=widget:getPaddingBottom(), left=widget:getPaddingLeft()}
 }
end

local function restore(widget, state)
 widget:setImageSource(state.source)
 widget:setImageClip(state.clip)
 widget:setImageRect(state.rect)
 widget:setImageSmooth(state.smooth)
 widget:setImageBorderTop(state.top)
 widget:setImageBorderRight(state.right)
 widget:setImageBorderBottom(state.bottom)
 widget:setImageBorderLeft(state.left)
 widget:setPaddingTop(state.padding.top)
 widget:setPaddingRight(state.padding.right)
 widget:setPaddingBottom(state.padding.bottom)
 widget:setPaddingLeft(state.padding.left)
 widget.itemFrameState = nil
 framed[state] = nil
end

function refreshItemFrame(widget)
 if not active or widget:isDestroyed() then return end
 local item = widget:getItem()
 local code = item and item:getCustomAttribute(FRAME_ATTRIBUTE) or 0
 local imageName = frameImages[code]
 local state = widget.itemFrameState
 if not imageName then
  if state then restore(widget, state) end
  return
 end
 if not state then
  state = snapshot(widget)
  widget.itemFrameState = state
  framed[state] = widget
 end
 if state.imageName == imageName then return end
 widget:setImageSource('/images/ui/' .. imageName)
 widget:setImageClip({x=0, y=0, width=34, height=34})
 widget:setImageRect({x=0, y=0, width=0, height=0})
 -- Ramki Flasha (rzadkości i motywy map) mieszczą zaokrąglony róg w czteropikselowym
 -- narożniku nine-slice; przy dwóch pikselach kafelkowany pasek krawędzi powtórzyłby
 -- łuk w połowie boku. Widoczny brzeg nadal zajmuje dwa piksele, jak w innych skinach.
 local flash = g_resources.getLayout() == 'mobile'
 widget:setImageBorder(flash and 4 or 2)
 widget:setImageSmooth(false)
 -- Sprite jest rysowany po tle slotu. Odsuwamy go za kolorowy piksel,
 -- aby pełny, nieprzezroczysty obraz przedmiotu nie zasłonił ramki.
 widget:setPaddingTop(math.max(2, state.padding.top))
 widget:setPaddingRight(math.max(2, state.padding.right))
 widget:setPaddingBottom(math.max(2, state.padding.bottom))
 widget:setPaddingLeft(math.max(2, state.padding.left))
 state.imageName = imageName
end

local function styleApplied(widget, styleName, style)
 if style['image-source'] ~= nil then widget.itemFrameBaseSource = style['image-source'] end
 local state = widget.itemFrameState
 if not state then return end
 local changed = false
 if style['image-source'] ~= nil then state.source=style['image-source']; changed=true end
 if style['image-clip'] ~= nil then state.clip=widget:getImageClip(); changed=true end
 if style['image-smooth'] ~= nil then state.smooth=widget:isImageSmooth(); changed=true end
 for _,side in ipairs({'top', 'right', 'bottom', 'left'}) do
  local suffix = side:sub(1,1):upper() .. side:sub(2)
  if style['image-border'] ~= nil or style['image-border-' .. side] ~= nil then
   local getter = 'getImageBorder' .. suffix
   state[side] = widget[getter](widget)
   changed = true
  end
  if style.padding ~= nil or style['padding-' .. side] ~= nil then
   state.padding[side] = widget['getPadding' .. suffix](widget)
   changed = true
  end
 end
 for _,key in ipairs({'image-rect', 'image-offset', 'image-offset-x', 'image-offset-y',
                      'image-size', 'image-width', 'image-height'}) do
  if style[key] ~= nil then state.rect=widget:getImageRect(); changed=true end
 end
 if changed then
  state.imageName = nil
  refreshItemFrame(widget)
 end
end

local function destroyed(widget)
 local state = widget.itemFrameState
 if state then framed[state] = nil end
 widget.itemFrameState = nil
end

local function reset()
 for state,widget in pairs(framed) do
  if not widget:isDestroyed() then restore(widget, state) end
 end
 framed = {}
end

function initMapFrames()
 if active then return end
 active = true
 originalSetItem = UIItem.setItem
 local nativeSetItem = originalSetItem
 wrappedSetItem = function(widget, item)
  local result = nativeSetItem(widget, item)
  -- Obecny plik exe nie emituje onItemChange dla setItem(nil).
  -- Obsługujemy również opróżnienie slotu, bez zmiany pliku wykonywalnego.
  refreshItemFrame(widget)
  return result
 end
 UIItem.setItem = wrappedSetItem
 connect(UIItem, {onItemChange=refreshItemFrame, onStyleApply=styleApplied, onDestroy=destroyed})
 connect(g_game, {onGameEnd=reset})
 -- Jednorazowo obejmujemy sloty istniejące przed załadowaniem modułu.
 local root = modules.game_interface.getRootPanel()
 if root then
  for _,widget in ipairs(root:recursiveGetChildren()) do
   if widget:getClassName() == 'UIItem' then refreshItemFrame(widget) end
  end
 end
end

function terminateMapFrames()
 if not active then return end
 active = false
 disconnect(UIItem, {onItemChange=refreshItemFrame, onStyleApply=styleApplied, onDestroy=destroyed})
 disconnect(g_game, {onGameEnd=reset})
 if UIItem.setItem == wrappedSetItem then UIItem.setItem = originalSetItem end
 reset()
end
