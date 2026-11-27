-- Stylizowane podpowiedzi o przedmiotach: ziemia, plecak i ekwipunek.
--
-- Dane przychodza z serwera **na zadanie**, wlasnym extended opcode. Wczesniejsza proba
-- doklejania opisu do kazdego przedmiotu w strumieniu mapy przepelnila bufor wiadomosci
-- (24590 B) i urywala opis mapy - przy widoku 32x22 to ponad 700 kratek w jednym
-- pakiecie. Tutaj pytamy o jeden przedmiot naraz i cache'ujemy odpowiedz.
--
-- Serwerowi podajemy pozycje, id i stackpos - to samo, czym posluguje sie natywne
-- "look", wiec przedmioty w kontenerach i slotach (pseudo-pozycje z x = 0xFFFF)
-- obsluguje ten sam kod.

local OPCODE = 61
-- Moving loot labels can repeatedly enter/leave the cursor in a single frame.
-- Keep only the latest hovered item and send at most two requests per second.
local REQUEST_INTERVAL_MS = 500
local nextRequestAt = 0
local requestEvent = nil

-- Ikonki bierzemy z zasobow, ktore klient juz ma - arkusze 20x40 tniemy do gornej
-- polowy (stan wylaczony, jasna wersja).
local ICON_ATTACK = {source = '/images/game/combatmodes/fightoffensive', clip = '0 0 20 20'}
local ICON_DEFENSE = {source = '/images/game/combatmodes/fightdefensive', clip = '0 0 20 20'}
local ICON_ARMOR = {source = '/images/game/prey/prey_defense'}
local ICON_SKILL = {source = '/images/topbuttons/skills'}
local ICON_WEIGHT = {source = '/images/game/slots/back'}
local ICON_POTION = {source = '/images/game/slots/potion-left'}

-- Kolor linii afiksu (jak ItemTooltipAffix w .otui) i korupcji (CORRUPTION.color na serwerze).
local AFFIX_COLOR = '#8ab4ff'
local CORRUPTION_COLOR = '#e0404a'

local tooltip = nil
local mapPanel = nil
local cache = {}
local cacheKeys, nextCacheSlot = {}, 1
local MAX_CACHED_TOOLTIPS = 256
local itemIds = setmetatable({}, {__mode = 'k'})
local nextItemId = 0
local shownKey = nil
-- przedmiot, ktory jest teraz zlozony w oknie podpowiedzi (moze byc schowane)
local builtKey = nil
local builtInfo = nil
local statRows, affixRows, socketRows = {}, {}, {}
local statRowCount = 0
local marketPending, marketQueue = {}, {}
local marketInFlight, marketPriority = 0, nil
local MARKET_PREFETCH_LIMIT = 32
local MARKET_PREFETCH_CONCURRENCY = 3 -- leave one request available for the hovered offer
local MARKET_REQUEST_TIMEOUT = 5000
local hoveredKey = nil
-- Czy biezace najechanie pochodzi z mapy. Mapa dostaje onMouseMove takze wtedy, gdy kursor
-- stoi na panelu lezacym na niej (ekwipunek, plecak); wolno jej wtedy chowac tylko
-- podpowiedz, ktora sama otworzyla - inaczej kasowala klucz przedmiotu z ekwipunku,
-- zanim przyszla odpowiedz serwera, i podpowiedz w ogole sie nie pokazywala.
local hoverFromMap = false
-- widget spoza mapy (etykieta lootu), ktory wskazal przedmiot - patrz showForWidget
local externalWidget = nil
local hoveredChatLabel = nil
local textMeasure = nil
local pendingShare = nil
local shareSerial = 0
local nextShareAt = 0
local itemPreviewSerial = 0
local itemPreviewPending = {}
-- Rejestr trzyma widgety **mocno**, i to jest tu istotne. Przy tabeli slabej (__mode='k')
-- przejscie po niej potrafi wydac userdata, ktorego __gc juz sie wykonal: shared_ptr
-- w srodku jest wtedy pusty, a __index tego silnika siega po pole obiektu zanim
-- sprawdzi cokolwiek - czyli kazde dotkniecie takiego wpisu to wyjatek z C++.
-- Pcall go nie ukryje: LuaInterface loguje go, zanim odda blad do Lua.
-- Mocna referencja nie pozwala wpisowi zostac zebranym, dopoki jest w rejestrze;
-- usuwa go onDestroy widgetu, a przy wylogowaniu i wyladowaniu modulu czyscimy cala tabele.
local itemPreviewWidgets = {}
local onItemPreviewHover

-- Phantom is not inherited by children in OTClient. Every tooltip label must
-- ignore hit testing, including when the tooltip flips at a window edge.
local function ignoreMouse(widget)
  widget:setPhantom(true)
  for _, child in ipairs(widget:getChildren()) do ignoreMouse(child) end
end

local function hide()
  if tooltip then
    tooltip:hide()
  end
  shownKey = nil
end

-- Czy podpowiedz nalezy teraz do widgetu spoza mapy. Etykiety lootu leza na kratkach,
-- wiec pod kursorem jest wtedy zwykle inny przedmiot niz ten, ktorego nazwe czyta gracz -
-- dopoki kursor siedzi na etykiecie, mapa nie rusza podpowiedzi. Widget moze zniknac
-- razem ze slupkiem etykiet, wiec za kazdym razem sprawdzamy, czy jeszcze zyje.
-- Zniszczony widget traci tabele pol (UIWidget::internalDestroy zwalnia ja tuz po
-- onDestroy), wiec odczyt widget.cokolwiek rzuca wyjatkiem z C++ - ale metody klasy
-- dzialaja dalej, dopoki obiekt zyje. Stad ta kolejnosc: najpierw isDestroyed,
-- potem dopiero pola. Za to, zeby obiekt zyl, odpowiadaja mocne referencje
-- (patrz itemPreviewWidgets) - na userdata po __gc nie pomoze nawet pcall.
local function alive(widget)
  return widget ~= nil and not widget:isDestroyed()
end

local function externalActive()
  if not alive(externalWidget) then
    externalWidget = nil
    return false
  end
  if externalWidget:isHovered() then
    return true
  end
  externalWidget = nil
  return false
end

-- Trzyma podpowiedz przy kursorze i nie pozwala jej wyjsc poza okno.
local function moveToMouse()
  local pos = g_window.getMousePosition()
  local windowSize = g_window.getSize()
  local size = tooltip:getSize()

  pos.x = pos.x + 12
  pos.y = pos.y + 12

  if pos.x + size.width > windowSize.width - 5 then
    pos.x = pos.x - size.width - 20
  end
  if pos.y + size.height > windowSize.height - 5 then
    pos.y = pos.y - size.height - 20
  end

  tooltip:setPosition({x = math.max(0, pos.x), y = math.max(0, pos.y)})
end

local function addRow(icon, text, value)
  statRowCount = statRowCount + 1
  local row = statRows[statRowCount]
  if not row then
    row = g_ui.createWidget('ItemTooltipRow', tooltip:getChildById('stats'))
    ignoreMouse(row)
    statRows[statRowCount] = row
  end
  local iconWidget = row:getChildById('icon')
  iconWidget:setImageSource(icon.source)
  iconWidget:setImageClip(icon.clip or {x=0, y=0, width=0, height=0})
  row:getChildById('text'):setText(text)
  row:getChildById('value'):setText(value)
  row:show()
end

local function build(info)
  local stats = tooltip:getChildById('stats')
  local affixes = tooltip:getChildById('affixes')
  local sockets = tooltip:getChildById('sockets')
  -- Reuse rows and defer layout until the complete snapshot is applied.
  local layouts = {tooltip:getLayout(), stats:getLayout(), affixes:getLayout(), sockets:getLayout()}
  for _, layout in ipairs(layouts) do layout:disableUpdates() end
  statRowCount = 0

  local header = tooltip:getChildById('header')

  -- Nazwa w kolorze rzadkosci, pod nia podpis "<stopien> <typ> - Level <ilvl>".
  -- Kolory ustala serwer (data/lib/core/rarity.lua), zeby paleta byla jedna dla
  -- podpowiedzi i dla etykiet lootu.
  local rarityColor = info.rarityColor or '#ffffff'
  local nameLabel = header:getChildById('name')
  nameLabel:setText(info.name or '')
  nameLabel:setColor(rarityColor)

  local subtitle = info.category
  if info.rarityName and info.rarity and info.rarity ~= 'common' then
    subtitle = subtitle and (info.rarityName .. ' ' .. subtitle) or info.rarityName
  end

  local categoryLabel = header:getChildById('category')
  categoryLabel:setText(subtitle or '')
  categoryLabel:setColor(info.rarity and info.rarity ~= 'common' and rarityColor or '#808080')

  -- Naglowek trzyma dzieci na kotwicach, wiec sam nie urosnie pod dluzsza nazwe.
  -- Obie etykiety maja text-vertical-auto-resize, czyli po setText znaja juz swoja
  -- wysokosc - zostaje je zsumowac (2 px to margines podpisu). Dol ogranicza ikona: 34 px.
  header:setHeight(math.max(34, nameLabel:getHeight() + 2 + categoryLabel:getHeight()))

  local sprite = header:getChildById('sprite')
  if info.clientId then
    sprite:setItemId(info.clientId)
    sprite:setItemCount(info.count or 1)
    sprite:getItem():setCustomAttribute(1, info.frameCode or 0)
    if modules.game_dungeon then modules.game_dungeon.refreshItemFrame(sprite) end
    sprite:show()
  else
    sprite:hide()
  end

  -- Bron zadaje obrazenia z przedzialu, nie jedna liczba. Rowne konce (bron bez
  -- wlasnych widelek w items.xml) pokazujemy jako pojedyncza wartosc, zeby nie
  -- straszyc "12 - 12".
  local damageMin = info.attackMin or 0
  local damageMax = info.attackMax or damageMin
  if damageMax > 0 then
    local value = damageMin == damageMax and tostring(damageMax)
      or (damageMin .. ' - ' .. damageMax)
    local damageLabel = (info.category == 'Wand' or info.category == 'Rod')
      and tr('Magic Damage') or tr('Physical Damage')
    addRow(ICON_ATTACK, damageLabel, value)
  end

  if (info.defense or 0) ~= 0 or (info.extraDefense or 0) ~= 0 then
    local value = tostring(info.defense or 0)
    local extra = info.extraDefense or 0
    if extra ~= 0 then
      value = value .. (extra > 0 and ' +' or ' ') .. extra
    end
    addRow(ICON_DEFENSE, tr('Defense'), value)
  end

  if (info.armor or 0) ~= 0 then
    addRow(ICON_ARMOR, tr('Armor'), tostring(info.armor))
  end

  for _, skill in ipairs(info.skills or {}) do
    addRow(ICON_SKILL, skill.name, (skill.value > 0 and '+' or '') .. skill.value)
  end

  -- Mikstura (serwer: data/lib/core/potions.lua): odnowienie, czas dzialania i cooldown
  -- pola. Wartosci przychodza gotowe, juz z afiksami tej sztuki.
  local potion = type(info.potion) == 'table' and info.potion or nil
  for _, row in ipairs(potion and type(potion.rows) == 'table' and potion.rows or {}) do
    if type(row) == 'table' then
      addRow(ICON_POTION, tostring(row.label or ''), tostring(row.value or ''))
    end
  end

  if info.weight then
    addRow(ICON_WEIGHT, tr('Weight'), info.weight)
  end

  for i = statRowCount + 1, #statRows do statRows[i]:hide() end
  local hasStats = statRowCount > 0
  stats:setVisible(hasStats)
  tooltip:getChildById('statsSeparator'):setVisible(hasStats)

  -- Afiksy: jedna linia na afiks, gotowy tekst przychodzi z serwera. Korupcja
  -- (serwer: data/lib/core/corruption.lua) dokleja czerwony implicit nad afiksami
  -- i czerwone "Corrupted" pod nimi - jak w PoE. Wiersze sa wspolne, wiec kolor
  -- ustawiamy za kazdym razem.
  local lines = {}
  for _, line in ipairs(type(info.corruption) == 'table' and info.corruption or {}) do
    lines[#lines + 1] = {text = line, color = CORRUPTION_COLOR}
  end
  for _, line in ipairs(info.affixes or {}) do
    lines[#lines + 1] = {text = line, color = AFFIX_COLOR}
  end
  if info.corrupted then
    lines[#lines + 1] = {text = tr('Corrupted'), color = CORRUPTION_COLOR}
  end
  for i, line in ipairs(lines) do
    local row = affixRows[i]
    if not row then
      row = g_ui.createWidget('ItemTooltipAffix', affixes)
      ignoreMouse(row)
      affixRows[i] = row
    end
    row:setText(line.text)
    row:setColor(line.color)
    row:show()
  end
  for i = #lines + 1, #affixRows do affixRows[i]:hide() end
  local hasAffixes = #lines > 0
  affixes:setVisible(hasAffixes)
  tooltip:getChildById('affixesSeparator'):setVisible(hasAffixes and hasStats)

  -- Sockety: wiersz na socket. Ikona gema to zwykly przedmiot po id klienta, wiec
  -- rysuje sie z tej samej grafiki co w plecaku (Tibia.otml); pusty socket ma wlasna.
  local socketList = type(info.sockets) == 'table' and info.sockets or {}
  for i, entry in ipairs(socketList) do
    local row = socketRows[i]
    if not row then
      row = g_ui.createWidget('ItemTooltipSocket', sockets)
      ignoreMouse(row)
      socketRows[i] = row
    end
    local gem, empty, text = row:getChildById('gem'), row:getChildById('empty'), row:getChildById('text')
    if entry.empty or not entry.clientId then
      gem:hide()
      empty:show()
      text:setText(entry.empty and tr('Empty Socket') or (entry.text or ''))
      text:setColor(entry.empty and '#808080' or (entry.color or '#808080'))
    else
      gem:setItemId(entry.clientId)
      gem:show()
      empty:hide()
      text:setText(entry.text or entry.name or '')
      text:setColor(entry.color or '#ffffff')
    end
    row:show()
  end
  for i = #socketList + 1, #socketRows do socketRows[i]:hide() end
  local hasSockets = #socketList > 0
  sockets:setVisible(hasSockets)
  tooltip:getChildById('socketsSeparator'):setVisible(hasSockets and (hasStats or hasAffixes))

  local description = tooltip:getChildById('description')
  local descriptionText = info.description or ''
  if potion and type(potion.note) == 'string' and #potion.note > 0 then
    descriptionText = descriptionText .. (#descriptionText > 0 and '\n' or '') .. potion.note
  end
  if info.instanceId and #info.instanceId > 0 then
    descriptionText = descriptionText .. (#descriptionText > 0 and '\n' or '') .. 'Item ID: ' .. info.instanceId
  end
  local hasDescription = #descriptionText > 0
  if hasDescription then
    description:setText(descriptionText)
  end
  description:setVisible(hasDescription)
  tooltip:getChildById('descriptionSeparator'):setVisible(hasDescription and (hasStats or hasAffixes or hasSockets))
  for i = #layouts, 1, -1 do
    layouts[i]:enableUpdates()
    layouts[i]:update()
  end
end

local function show(key, info)
  if key ~= hoveredKey or not info then
    return
  end

  -- Ten sam przedmiot ogladany raz z mapy, raz z etykiety lootu - okno jest juz
  -- zlozone, wystarczy je pokazac. Bez tego kazde przejscie kursora miedzy etykieta
  -- a kratka budowaloby te sama tresc od nowa.
  if builtKey ~= key or builtInfo ~= info then
    build(info)
    builtKey, builtInfo = key, info
  end
  moveToMouse()
  if shownKey ~= key then
    tooltip:show()
    tooltip:raise()
  end
  shownKey = key
end

-- Silnik nadaje pozycje tylko przedmiotom na mapie i w kontenerach
-- (Container::updateItemsPositions). Przedmiot w slocie ekwipunku zadnej nie dostaje -
-- pamieta te sprzed zalozenia, czyli kratke w plecaku, w ktorej lezy juz co innego.
-- Dlatego zalozony przedmiot rozpoznajemy po tozsamosci: przechodzimy sloty gracza
-- i szukamy tego samego obiektu.
local function inventorySlotOf(thing)
  local player = g_game.getLocalPlayer()
  if not player then
    return nil
  end
  for slot = InventorySlotFirst, InventorySlotLast do
    if player:getInventoryItem(slot) == thing then
      return slot
    end
  end
  return nil
end

-- Adres przedmiotu dla serwera - to samo, czym posluguje sie natywne "look".
-- Sloty i kontenery maja pseudo-pozycje z x = 0xFFFF (slot: y = numer slotu, z = 0).
local function locate(thing)
  local slot = inventorySlotOf(thing)
  if slot then
    return {x = 0xFFFF, y = slot, z = 0, stack = 0}
  end

  local pos = thing:getPosition()
  if not pos then
    return nil
  end
  return {x = pos.x, y = pos.y, z = pos.z, stack = thing:getStackPos()}
end

-- Wysylka korzysta ze zwyklego czatu: kanal, prywatne rozmowy i wyciszenia
-- nadal obsluguje standardowa sciezka wiadomosci.
function shareItem(thing)
  local protocol = g_game.getProtocolGame()
  local tab = modules.game_console.getCurrentTab()
  if not protocol or not tab then return false end
  if g_clock.millis() < nextShareAt then return true end
  local at = locate(thing)
  if not at then return false end
  shareSerial = shareSerial + 1
  nextShareAt = g_clock.millis() + 1100
  pendingShare = {key = 'share:' .. shareSerial, tab = tab, time = g_clock.millis()}
  at.key = pendingShare.key
  at.action = 'share'
  at.clientId = thing:getId()
  protocol:sendExtendedJSONOpcode(OPCODE, at)
  return true
end

-- Znacznik podrozuje w zwyklej wiadomosci, opis pobieramy po identyfikatorze
-- serwera. Nie odtwarzamy statystyk na podstawie tekstu przeslanego przez gracza.
function formatChatLink(text)
  local first, last, token, name = text:find('%[item:(%d+%-%d+):([^%]]+)%]')
  if not first then return text end
  local prefix, suffix = text:sub(1, first - 1), text:sub(last + 1)
  return prefix .. name .. suffix, token, prefix, name, suffix
end

-- Zawijanie czatu moze zamienic spacje na newline albo dodac "-\n" wewnatrz
-- dlugiego slowa. Mapujemy litery wyswietlane na oryginalny zakres nazwy.
local function chatLinkCharacters(source, displayed, first, last)
  local linked, failed = {}, {}
  local function match(i, j)
    if i > #displayed then return j > #source end
    local key = i .. ':' .. j
    if failed[key] then return false end
    local char, original = displayed:sub(i, i), source:sub(j, j)
    if char == original and match(i + 1, j + 1) then
      linked[i] = j >= first and j <= last
      return true
    end
    if char == '\n' then
      if original == ' ' and match(i + 1, j + 1) then return true end
      if match(i + 1, j) then return true end
    elseif char == '-' and displayed:sub(i + 1, i + 1) == '\n' and match(i + 1, j) then
      linked[i] = j > first and j <= last
      return true
    end
    failed[key] = true
    return false
  end
  if not match(1, 1) then return {} end
  return linked
end

local function chatLinkRects(label, prefix, name)
  local displayed, font = label:getDrawText(), label:getFont()
  if not textMeasure then textMeasure = g_ui.createWidget('UIWidget') end
  textMeasure:setFont(font)
  local function measure(text)
    textMeasure:setText(text)
    return textMeasure:getTextSize()
  end
  local height = measure('X').height
  local lineStep = measure('X\nX').height - height
  local linked = chatLinkCharacters(label:getText(), displayed, #prefix + 1, #prefix + #name)
  local rects, lineStart, row = {}, 1, 0
  while lineStart <= #displayed do
    local lineEnd = (displayed:find('\n', lineStart, true) or (#displayed + 1)) - 1
    local first, last
    for i = lineStart, lineEnd do
      if linked[i] then first, last = first or i, i end
    end
    if first then
      local firstChar = displayed:sub(first, first)
      local left = measure(displayed:sub(lineStart, first)).width - measure(firstChar).width
      local right = measure(displayed:sub(lineStart, last)).width
      rects[#rects + 1] = {left = left, right = right, top = row * lineStep,
        bottom = row * lineStep + height}
    end
    row, lineStart = row + 1, lineEnd + 2
  end
  return rects
end

-- Leaf widgets nie dostaja onMouseMove w tym silniku. Root dostaje ruch rowniez
-- przy przejsciu z nazwy na pusta czesc TEJ SAMEJ linii (bez zmiany hover).
local function onChatMouseMove(_, mousePos)
  -- A drop can finish while the pointer is already over its panel. Mouse
  -- release does not produce a new hover event, so activate the ready draft
  -- on the first movement after releasing the dragged item.
  -- Checking here must not clear externalWidget: the chat handler below still
  -- needs its owner to hide a label which stopped being hovered.
  local hasActiveOwner = alive(externalWidget) and externalWidget:isHovered()
  if not hasActiveOwner and not g_mouse.isPressed() then
    for widget in pairs(itemPreviewWidgets) do
      -- Martwy wpis znika z rejestru: inaczej kazdy ruch myszy probowalby go czytac.
      if not alive(widget) then
        itemPreviewWidgets[widget] = nil
      elseif widget.itemPreviewState and widget:isHovered() then
        onItemPreviewHover(widget, true)
        break
      end
    end
  end
  -- Leaf widgets do not receive mouse movement in this client. Follow the
  -- pointer here; otherwise it eventually moves into the old tooltip bounds.
  if alive(externalWidget) and (externalWidget.marketTooltipOffer or externalWidget.itemPreviewState)
      and externalActive() then
    if shownKey == hoveredKey then moveToMouse() end
    return false
  end
  local label = hoveredChatLabel
  if not label then return false end
  if not alive(label) or not label:isHovered() then
    hoveredChatLabel = nil
    if externalWidget == label then hideForWidget(label) end
  elseif label.onMouseMove then
    label.onMouseMove(label, mousePos)
  end
  return false
end

function bindChatLink(label, token, prefix, name)
  if hoveredChatLabel == label then hoveredChatLabel = nil end
  if externalWidget == label then hideForWidget(label) end
  label.onHoverChange = nil
  label.onMouseMove = nil
  label.onGeometryChange = nil
  if not token or not prefix or not name then return end
  local key = 'link:' .. token
  local rects, lastDisplayed, lastFont
  local function update(widget, mousePos)
    local displayed, font = widget:getDrawText(), widget:getFont()
    if not rects or displayed ~= lastDisplayed or font ~= lastFont then
      rects = chatLinkRects(widget, prefix, name)
      lastDisplayed, lastFont = displayed, font
    end
    local padding, offset = widget:getPaddingRect(), widget:getTextVirtualOffset()
    local x, y = mousePos.x - padding.x + offset.x, mousePos.y - padding.y + offset.y
    local inside = false
    if widget:isHovered() and not g_mouse.isPressed() then
      for _, rect in ipairs(rects) do
        if x >= rect.left and x < rect.right and y >= rect.top and y < rect.bottom then
          inside = true
          break
        end
      end
    end
    if not inside then
      if externalWidget == widget then hideForWidget(widget) end
      return false
    end
    if externalWidget == widget and hoveredKey == key then
      if shownKey == key then moveToMouse() end
      return false
    end
    externalWidget = widget
    hoveredKey = key
    hide()
    if cache[key] then
      show(key, cache[key])
    else
      local protocol = g_game.getProtocolGame()
      if protocol then
        protocol:sendExtendedJSONOpcode(OPCODE, {action = 'link', key = key, token = token})
      end
    end
    return false
  end
  label.onHoverChange = function(widget, hovered)
    if hovered then
      hoveredChatLabel = widget
      update(widget, g_window.getMousePosition())
    else
      if hoveredChatLabel == widget then hoveredChatLabel = nil end
      if externalWidget == widget then hideForWidget(widget) end
    end
  end
  label.onMouseMove = update
  label.onGeometryChange = function(widget)
    if hoveredChatLabel == widget then update(widget, g_window.getMousePosition()) end
  end
end

local function thingKey(thing, at)
  if not at then
    return nil
  end
  -- Different instances can occupy the same slot with the same item type.
  local id = itemIds[thing]
  if not id then
    nextItemId = nextItemId + 1
    id = nextItemId
    itemIds[thing] = id
  end
  return string.format('%d:%d:%d:%d:%d:%d:%d', at.x, at.y, at.z, at.stack,
    thing:getId(), thing:getCount(), id)
end

local function sendRequest(key, at)
  local protocol = g_game.getProtocolGame()
  if not protocol then
    return
  end

  protocol:sendExtendedJSONOpcode(OPCODE, {
    key = key,
    x = at.x,
    y = at.y,
    z = at.z,
    stack = at.stack
  })
end

local function clearItemPreview(widget)
  if not alive(widget) then
    if widget then itemPreviewWidgets[widget] = nil end
    if externalWidget == widget then hideForWidget(widget) end
    return
  end
  local preview = widget.itemPreviewState
  if preview then itemPreviewPending[preview.key] = nil end
  widget.itemPreviewState = nil
  if externalWidget == widget then hideForWidget(widget) end
end

local function requestItemPreview(widget, preview)
  if preview.info or not g_game.getProtocolGame() then return end
  local now = g_clock.millis()
  if preview.requestedAt and now - preview.requestedAt < MARKET_REQUEST_TIMEOUT then return end
  local at = locate(preview.item)
  if thingKey(preview.item, at) ~= preview.itemKey then return end
  preview.requestedAt = now
  itemPreviewPending[preview.key] = {widget = widget, preview = preview}
  -- A deliberate drop has one immediate request, independent of map hover
  -- throttling and the queue used to prefetch listed market offers.
  sendRequest(preview.key, at)
end

onItemPreviewHover = function(widget, hovered)
  if not hovered then
    if externalWidget == widget then hideForWidget(widget) end
    return
  end
  local preview = widget.itemPreviewState
  if not preview or g_mouse.isPressed() then return end
  if not preview.snapshot and thingKey(preview.item, locate(preview.item)) ~= preview.itemKey then
    clearItemPreview(widget)
    return
  end
  externalWidget = widget
  if hoveredKey ~= preview.key then
    hoveredKey = preview.key
    if not preview.info then hide() end
  end
  if preview.info then show(preview.key, preview.info) else requestItemPreview(widget, preview) end
end

-- The draft is a real inventory item, not an escrow offer. Each drop starts a
-- fresh snapshot; hovering its panel reuses it without waiting or rebuilding.
--
-- lazy = true: nie pytaj serwera od razu, tylko przy pierwszym najechaniu myszka.
-- Okno Info ustawia tak ikony ekwipunku - przy logowaniu serwer wysyla caly ekwipunek
-- naraz i prosba na kazdy przedmiot (razem z odswiezeniem statystyk) przekraczala
-- maxPacketsPerSecond: serwer rozlaczal postac zaraz po zalogowaniu (22.11.2026, notes/10).
function setItemPreview(widget, item, snapshot, lazy)
  if not alive(widget) then return end
  if not widget.itemPreviewHandlers then
    widget.itemPreviewHandlers = {
      onHoverChange = onItemPreviewHover,
      onDestroy = function(w)
        clearItemPreview(w)
        itemPreviewWidgets[w] = nil
      end
    }
    connect(widget, widget.itemPreviewHandlers)
    itemPreviewWidgets[widget] = widget.itemPreviewHandlers
  end
  widget:removeTooltip()
  widget:setPhantom(false)
  for _, child in ipairs(widget:getChildren()) do ignoreMouse(child) end
  clearItemPreview(widget)
  if not item or not item:isItem() then return end
  -- Inspect icons are virtual copies: only the server's snapshot identifies
  -- their stats. Never resolve their position against the viewer's inventory.
  if snapshot and (type(snapshot) ~= 'table' or snapshot.clientId ~= item:getId()) then return end
  local itemKey = not snapshot and thingKey(item, locate(item)) or nil
  if not snapshot and not itemKey then return end
  itemPreviewSerial = itemPreviewSerial + 1
  local preview = {key = 'preview:' .. itemPreviewSerial, item = item, itemKey = itemKey,
    info = snapshot, snapshot = snapshot ~= nil}
  widget.itemPreviewState = preview
  if not lazy then requestItemPreview(widget, preview) end
  if widget:isHovered() then onItemPreviewHover(widget, true) end
end

local function request(key, thing)
  if requestEvent then
    removeEvent(requestEvent)
    requestEvent = nil
  end

  local function dispatch()
    requestEvent = nil
    if hoveredKey ~= key then return end
    -- Recheck the address: the item may have moved while waiting.
    local at = locate(thing)
    if thingKey(thing, at) ~= key then return end
    if not g_game.getProtocolGame() then return end
    nextRequestAt = g_clock.millis() + REQUEST_INTERVAL_MS
    sendRequest(key, at)
  end

  local delay = nextRequestAt - g_clock.millis()
  if delay > 0 then
    requestEvent = scheduleEvent(dispatch, delay)
  else
    dispatch()
  end
end

-- Podloga, sciany i wszystko, czego nie da sie podniesc, nie dostaje podpowiedzi.
-- Klient wie to z Tibia.dat, wiec odsiewamy je tutaj i nie zawracamy glowy serwerowi.
local function hoverThing(thing)
  if not thing or not thing:isItem() or not thing:isPickupable() then
    hoveredKey = nil
    hide()
    return
  end

  local at = locate(thing)
  local key = thingKey(thing, at)
  if not key then
    hoveredKey = nil
    hide()
    return
  end

  if key == hoveredKey then
    if shownKey == key then
      moveToMouse()
    end
    return
  end

  hoveredKey = key
  hide()

  -- Cache tylko po to, zeby okno pokazalo sie od razu, bez mrugniecia. Pod tym samym
  -- kluczem (slot, kratka w plecaku, kratka na ziemi) potrafi z czasem lezec zupelnie
  -- inny przedmiot, a afiksy da sie zmienic na tej samej sztuce - wiec zawsze pytamy
  -- serwer od nowa i podmieniamy tresc, gdy przyjdzie odpowiedz.
  local cached = cache[key]
  if cached then
    show(key, cached)
  end
  request(key, thing)
end

-- Podpowiedz o przedmiocie wskazanym przez inny modul (etykiety lootu w game_lootlabels).
-- Przedmiot rozpoznajemy tak samo jak przy najezdzaniu na mapie - po pozycji, stackpos
-- i id - wiec podpowiedz otwarta juz nad tym samym przedmiotem nie buduje sie od nowa,
-- tylko idzie za kursorem.
function showForWidget(widget, thing)
  if not widget or not thing then
    return
  end
  externalWidget = widget
  hoverFromMap = false
  hoverThing(thing)
end

local function marketKey(offer)
  return offer.tooltipKey or ('market:' .. offer:getTimeStamp() .. ':' .. offer:getCounter())
end

local pumpMarketRequests
local function finishMarketRequest(key)
  local pending = marketPending[key]
  if not pending then return false end
  removeEvent(pending.timeout)
  marketPending[key] = nil
  marketInFlight = marketInFlight - 1
  return true
end

local function sendMarketRequest(offer)
  local key = marketKey(offer)
  if offer.tooltipInfo or cache[key] or marketPending[key] then return end
  local protocol = g_game.getProtocolGame()
  if not protocol then return end
  local pending = {}
  marketPending[key] = pending
  marketInFlight = marketInFlight + 1
  pending.timeout = scheduleEvent(function()
    if marketPending[key] ~= pending then return end
    marketPending[key] = nil
    marketInFlight = marketInFlight - 1
    pumpMarketRequests()
  end, MARKET_REQUEST_TIMEOUT)
  protocol:sendExtendedJSONOpcode(OPCODE, {action='market', key=key,
    timestamp=offer:getTimeStamp(), counter=offer:getCounter()})
end

pumpMarketRequests = function()
  if marketPriority and marketInFlight < MARKET_PREFETCH_CONCURRENCY + 1 then
    local offer = marketPriority
    marketPriority = nil
    sendMarketRequest(offer)
  end
  while marketInFlight < MARKET_PREFETCH_CONCURRENCY and #marketQueue > 0 do
    sendMarketRequest(table.remove(marketQueue, 1))
  end
end

-- Escrow attributes are immutable for an offer. Fetch a small window ahead of
-- the pointer, once per catalogue refresh, with bounded concurrency and memory.
function prefetchMarket(offers)
  marketQueue = {}
  for i = 1, math.min(#offers, MARKET_PREFETCH_LIMIT) do
    local offer = offers[i]
    local key = marketKey(offer)
    if not offer.tooltipInfo and not cache[key] and not marketPending[key] then
      marketQueue[#marketQueue + 1] = offer
    end
  end
  pumpMarketRequests()
end

function clearMarket()
  for _, pending in pairs(marketPending) do removeEvent(pending.timeout) end
  marketPending, marketQueue = {}, {}
  marketInFlight, marketPriority = 0, nil
  if alive(externalWidget) and externalWidget.marketTooltipOffer then hideForWidget(externalWidget) end
end

-- One hover target per row, with a single immutable snapshot shared by the grid
-- and table. Moving across its cells does not hide, rebuild or request anything.
function bindMarket(widget, offer)
  widget:removeTooltip()
  widget.marketTooltipOffer = offer
  for _, child in ipairs(widget:getChildren()) do ignoreMouse(child) end
  local key = marketKey(offer)
  connect(widget, {onHoverChange = function(w, hovered)
    if not hovered then hideForWidget(w); return end
    if g_mouse.isPressed() then return end
    externalWidget = w
    if hoveredKey ~= key then
      hoveredKey = key
      if not offer.tooltipInfo and not cache[key] then hide() end
    end
    local info = offer.tooltipInfo or cache[key]
    if info then
      show(key, info)
    else
      marketPriority = offer
      pumpMarketRequests()
    end
  end, onDestroy = function(w) hideForWidget(w) end})
end

-- Zdejmuje podpowiedz ustawiona przez showForWidget. Bez argumentu - kazda, z argumentem -
-- tylko wtedy, gdy nalezy do tego widgetu.
function hideForWidget(widget)
  if widget and externalWidget and widget ~= externalWidget then
    return
  end
  externalWidget = nil
  hoveredKey = nil
  marketPriority = nil
  hide()
end

local function onMapMouseMove(widget, mousePos, mouseMoved)
  -- kursor na etykiecie lootu - to ona mowi, o czym jest podpowiedz
  if externalActive() then
    return
  end

  -- Silnik rozsyla onMouseMove po calym drzewie widgetow (UIWidget::propagateOnMouseMove),
  -- wiec mapa dostaje je takze wtedy, gdy kursor stoi na oknie lezacym na niej - np. Creed.
  -- Stan hover ma tylko widget na wierzchu, i to on rozstrzyga. Bez tego podpowiedz
  -- wyskakiwala dla przedmiotu schowanego pod otwartym oknem.
  if not widget:isHovered() then
    if hoverFromMap then
      hoveredKey = nil
      hide()
    end
    return
  end

  if g_mouse.isPressed() then
    hoveredKey = nil
    hide()
    return
  end

  local tile = widget:getTile(mousePos)
  hoverFromMap = true
  hoverThing(tile and tile:getTopLookThing() or nil)
end

local function onMapHoverChange(widget, hovered)
  if not hovered and not externalActive() and hoverFromMap then
    hoveredKey = nil
    hide()
  end
end

-- Podpiete do klasy UIItem, wiec obejmuje ekwipunek, kontenery i kazde inne okno
-- korzystajace z tego widgetu - bez ruszania tamtych modulow.
local function onItemWidgetHover(widget, hovered)
  -- Virtual icons are owned by their market row; they have no world address.
  if widget.marketTooltipOffer or widget.itemPreviewHandlers or externalActive() then return end
  if not hovered then
    hoveredKey = nil
    hide()
    return
  end

  if g_mouse.isPressed() or widget == tooltip:getChildById('header'):getChildById('sprite') then
    return
  end

  hoverFromMap = false
  hoverThing(widget:getItem())
end

local function onTooltipReceived(protocol, opcode, data)
  -- Serwer zmienil atrybuty przedmiotow gracza (gem w sockecie, dluto, remover). Taki
  -- zapis nie wysyla pakietu przedmiotu, wiec klucz w cache zostaje ten sam - czyscimy
  -- cache i zamykamy podpowiedz; nastepny ruch kursora zapyta serwer od nowa.
  if type(data) == 'table' and data.action == 'invalidate' then
    cache, cacheKeys, nextCacheSlot = {}, {}, 1
    builtKey, builtInfo = nil, nil
    hoveredKey = nil
    hide()
    return
  end
  if type(data) ~= 'table' or not data.key then
    return
  end

  if type(data.key) == 'string' and data.key:sub(1, 8) == 'preview:' then
    local pending = itemPreviewPending[data.key]
    if not pending then return end
    itemPreviewPending[data.key] = nil
    local widget, preview = pending.widget, pending.preview
    if not alive(widget) or widget.itemPreviewState ~= preview then return end
    if thingKey(preview.item, locate(preview.item)) ~= preview.itemKey
        or data.clientId ~= preview.item:getId() then return end
    preview.info = data
    -- Prefetch must not replace a tooltip owned by another hovered widget.
    if widget:isHovered() and not g_mouse.isPressed()
        and (not externalWidget or externalWidget == widget) then
      onItemPreviewHover(widget, true)
    end
    return
  end

  if data.action == 'marketList' then
    if modules.game_market and modules.game_market.Market then modules.game_market.Market.onSnapshotList(data) end
    return
  end
  if data.action == 'share' then
    local pending = pendingShare
    if not pending or pending.key ~= data.key then return end
    pendingShare = nil
    if g_clock.millis() - pending.time > 5000 or not alive(pending.tab) then return end
    if type(data.token) ~= 'string' or not data.token:match('^%d+%-%d+$')
        or type(data.name) ~= 'string' then return end
    modules.game_console.sendMessage('[item:' .. data.token .. ':' .. data.name .. ']', pending.tab)
    return
  end
  if data.action == 'link' or data.action == 'market' then
    if type(data.info) ~= 'table' then return end
    if data.action == 'market' and not finishMarketRequest(data.key) then return end
    data.info.key = data.key
    data = data.info
  end

  if not cache[data.key] then
    local oldKey = cacheKeys[nextCacheSlot]
    if oldKey then cache[oldKey] = nil end
    cacheKeys[nextCacheSlot] = data.key
    nextCacheSlot = nextCacheSlot % MAX_CACHED_TOOLTIPS + 1
  end
  cache[data.key] = data
  -- swiezy opis tego samego przedmiotu: okno trzeba zlozyc jeszcze raz
  if builtKey == data.key then
    builtKey = nil
  end
  show(data.key, data)
  pumpMarketRequests()
end

function init()
  g_ui.importStyle('itemtooltip')

  tooltip = g_ui.createWidget('ItemTooltip', rootWidget)
  ignoreMouse(tooltip)
  tooltip:hide()

  ProtocolGame.registerExtendedJSONOpcode(OPCODE, onTooltipReceived)

  mapPanel = modules.game_interface.getMapPanel()
  if mapPanel then
    connect(mapPanel, {
      onMouseMove = onMapMouseMove,
      onHoverChange = onMapHoverChange
    })
  end

  connect(UIItem, {onHoverChange = onItemWidgetHover})
  connect(rootWidget, {onMouseMove = onChatMouseMove})
  connect(g_game, {onGameEnd = onGameEnd})
end

function onGameEnd()
  clearMarket()
  -- Wylogowanie konczy kazdy szkic. Rejestr zostaje z wpisami, bo ich widgety zyja
  -- dalej (nalezą do innych modulow) - znikna przez swoj onDestroy albo przy terminate.
  for widget in pairs(itemPreviewWidgets) do clearItemPreview(widget) end
  itemPreviewPending = {}
  pendingShare = nil
  nextShareAt = 0
  if requestEvent then
    removeEvent(requestEvent)
    requestEvent = nil
  end
  nextRequestAt = 0
  -- Opisy zaleza od konkretnej instancji przedmiotu, wiec nie przenosimy ich
  -- miedzy sesjami.
  cache = {}
  cacheKeys, nextCacheSlot = {}, 1
  itemIds = setmetatable({}, {__mode = 'k'})
  builtKey = nil
  builtInfo = nil
  hoveredKey = nil
  externalWidget = nil
  hoveredChatLabel = nil
  hide()
end

function terminate()
  onGameEnd()
  ProtocolGame.unregisterExtendedJSONOpcode(OPCODE)

  if mapPanel then
    disconnect(mapPanel, {
      onMouseMove = onMapMouseMove,
      onHoverChange = onMapHoverChange
    })
    mapPanel = nil
  end

  disconnect(UIItem, {onHoverChange = onItemWidgetHover})
  disconnect(rootWidget, {onMouseMove = onChatMouseMove})
  disconnect(g_game, {onGameEnd = onGameEnd})

  for widget, handlers in pairs(itemPreviewWidgets) do
    if alive(widget) then
      disconnect(widget, handlers)
      widget.itemPreviewHandlers = nil
    end
  end
  itemPreviewWidgets = {}

  if tooltip then
    tooltip:destroy()
    tooltip = nil
  end
  statRows, affixRows, socketRows = {}, {}, {}
  if textMeasure then
    textMeasure:destroy()
    textMeasure = nil
  end
end
