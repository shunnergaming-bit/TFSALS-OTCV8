-- Etykiety lootu na ziemi (styl Path of Exile) + rozwalanie przedmiotow na zlom.
--
-- Nad kazda kratka z przedmiotami do podniesienia wisi slupek etykiet ("3x Gold Coin"),
-- kolor wedlug rzadkosci z serwera, opcjonalnie wartosc w zlomie. Rysuje je silnik:
-- tile:setWidget() podpina widget do kratki, a MapView::drawTileWidget kladzie go na
-- ekranie tam, gdzie kratka. Slupki, ktore by na siebie zachodzily, rozsuwamy w bok
-- i w gore (arrangeStacks) - marginesy widgetu sa w pikselach ekranu, wiec liczymy je sami.
--
-- Etykiety dostaja zdarzenia myszy jak kazdy widget: slupek jest dzieckiem panelu mapy
-- (hover, klikniecia), a auto-draw: false w stylu sprawia, ze rysuje go tylko kratka.
-- Lewy klik podnosi przedmiot do plecaka, prawy otwiera zwykle menu przedmiotu,
-- a najechanie pokazuje dymek przedmiotu (game_itemtooltip).
--
-- Nazwy przedmiotow: Tibia.dat 10.98 ich nie ma, wiec przy starcie gry wczytujemy
-- items.otb + items.xml serwera z data/things/<wersja>/ (g_things.loadOtb/loadXml).
--
-- Serwer (data/lib/core/scrap.lua) przysyla opcode 63: {balance, bank, tiers, values,
-- defaultValue, pickupTime}. My wysylamy {action = "state"} oraz {action = "destroy",
-- x, y, z, stack} - ten sam adres przedmiotu, ktorego uzywa tooltip i natywne "look".

local OPCODE = 63
-- Rzadkosc lezacych przedmiotow: pytamy o kratki, dla ktorych jej nie znamy.
-- Serwer: data/creaturescripts/scripts/extended_opcode.lua (handleLootRarity)
local OPCODE_RARITY = 65
-- ile kratek miesci sie w jednym pytaniu (odpowiedz musi zmiescic sie w limicie wiadomosci)
local RARITY_BATCH = 24
local RARITY_REQUEST_INTERVAL_MS = 1000
local nextRarityRequestAt = 0
-- Po tylu ms bez odpowiedzi pytamy o kratke jeszcze raz. Serwer pomija kratki, ktore nie
-- zmiescily sie w wiadomosci, wiec bez tego zostalyby bez koloru do konca sesji.
local RARITY_RETRY_MS = 3000
local REFRESH_MS = 150

-- Paleta etykiet. Stopnie sa te same, co po stronie serwera (data/lib/core/rarity.lua):
-- rzadkosc jest wlasnoscia pojedynczej sztuki, nie typu przedmiotu. "currency" zostaje
-- jako osobny kolor dla monet - to nie stopien rzadkosci, tylko wyroznienie waluty.
-- hover = tlo etykiety pod kursorem.
-- scale = wielkosc ramki etykiety wzgledem zwyklej (brak = 1). Prosba usera 21.11.2026:
-- od najslabszej rzadkosci do najlepszej ramka coraz wieksza, do 1,8x przy mythic - rowny
-- krok 0,16 na stopien. Rosnie sama ramka z tlem, napis zostaje tej samej wielkosci
-- (silnik nie skaluje tekstu, a atlas fontow nie pomiesci wiekszych krojow).
-- currency i gem to nie rzadkosc, wiec zostaja przy zwyklej wielkosci.
local TIERS = {
  common    = {rank = 0, color = '#c8c8c8', background = '#000000c8', hover = '#404040e6'},
  currency  = {rank = 1, color = '#aa9e82', background = '#000000c8', hover = '#404040e6'},
  -- gemy i narzedzia socketow: kolor kamienia przychodzi z serwera (SOCKETS.colorOf),
  -- granatowe tlo odroznia je od przedmiotow z rzadkoscia o podobnym kolorze
  gem       = {rank = 1.5, color = '#ffffff', background = '#0c1830d8', hover = '#24406ae6'},
  magic     = {rank = 2, color = '#6a9bff', background = '#000000c8', hover = '#404040e6', scale = 1.16},
  rare      = {rank = 3, color = '#b45ef7', background = '#000000c8', hover = '#404040e6', scale = 1.32},
  legendary = {rank = 4, color = '#ffd24a', background = '#000000c8', hover = '#404040e6', scale = 1.48},
  -- unique: miedziany napis i ramka na ciemnym tle, jak pozostale stopnie (decyzja usera
  -- 21.11.2026; wczesniej bialy napis na brazowym tle #7a4512e6). Kolor jest ten sam, co
  -- w palecie serwera (RARITY, #d08a3c), wiec sztuka z kolorem z opcode 65 wyglada tak samo.
  unique    = {rank = 5, color = '#d08a3c', background = '#000000c8', hover = '#404040e6', scale = 1.64},
  mythic    = {rank = 6, color = '#3fdc84', background = '#dcdcdcdc', hover = '#ffffffee', scale = 1.8}
}

-- 14 px na tekst + po 1 px ramki z gory i z dolu / z lewej i z prawej (styl LootLabel).
-- To wymiary zwyklej etykiety (scale 1); wyzsze stopnie sa wieksze - labelHeightFor.
local LABEL_HEIGHT = 16
local LABEL_PADDING = 10

-- Wysokosc etykiety dla stopnia z TIERS: 16, 19, 21, 24, 26, 29 px (common .. mythic).
local function labelHeightFor(tier)
  return math.floor(LABEL_HEIGHT * (tier.scale or 1) + 0.5)
end
local LABEL_SPACING = 1
-- odstep miedzy slupkami po rozsunieciu
local LABEL_GAP = 2
-- Silnik centruje widget w punkcie "kratka + rozmiar sprite'a" (32 px); margines prawy
-- sprowadza slupek na srodek kratki, dolny unosi go nad przedmiot. Dol slupka wypada
-- na wysokosci (gora kratki + SPRITE_SIZE - OFFSET_BOTTOM), czyli przy 6 px tuz ponizej
-- polowy kratki - etykieta lezy na przedmiocie, a nie wisi nad kratka.
local SPRITE_SIZE = 32
local OFFSET_RIGHT = 16
local OFFSET_BOTTOM = 6

-- Rozsuwanie slupkow w bok: zakres i krok szukania (piksele ekranu), oraz cena
-- pikselu wypchniecia w gore. PUSH_WEIGHT > 1 sprawia, ze male nachodzenie zalatwia
-- skok w gore, ale zamiast rosnacej wiezy slupki zaczynaja isc na boki.
local MAX_SHIFT = 128
local SHIFT_STEP = 8
local PUSH_WEIGHT = 2
-- kandydaci na przesuniecie: 0, +8, -8, +16, -16, ... (rosnaco co do wartosci bezwzglednej)
local SHIFTS = {0}
for shift = SHIFT_STEP, MAX_SHIFT, SHIFT_STEP do
  SHIFTS[#SHIFTS + 1] = shift
  SHIFTS[#SHIFTS + 1] = -shift
end

-- Rzadkosc lezacych przedmiotow. Klient nie widzi atrybutow przedmiotu - kazda sztuka
-- tego samego typu wyglada dla niego tak samo - wiec pytamy o nia serwer. Pytanie idzie
-- raz na uklad kratki (signature), a nie co odswiezenie.
--   rarityByTile[key]  = {signature = <uklad kratki>, items = {{id, tier, name}, ...}}
--   rarityAsked[key]   = signature, o ktory juz poszlo pytanie
--   rarityPending[key] = {pos, signature} - do wyslania na koncu odswiezenia
local rarityByTile = {}
local rarityAsked = {}
local rarityPending = {}
local nextRarityRequestId = 0

local config = {tiers = {}, values = {}, defaultValue = 1, pickupTime = nil, pickupRange = 4}
local balance = 0
local balanceKnown = false   -- pierwszy stan po zalogowaniu nie jest "przyrostem"
local bank = 0
local bankKnown = false      -- jw. dla salda banku (zloto z lootu)
-- 'x,y,z' -> {signature, width, height, push, panel}; push = o ile slupek jest wypchniety w gore
local labels = {}
local lastLayoutSignature = nil
local refreshEvent = nil
local pendingRefreshEvent = nil
local tileCallbacksWereEnabled = nil
local options = {show = true, hold = false, scrap = true}

local function send(request)
  local protocol = g_game.getProtocolGame()
  if protocol then
    protocol:sendExtendedJSONOpcode(OPCODE, request)
  end
end

local function posKey(pos)
  return pos.x .. ',' .. pos.y .. ',' .. pos.z
end

local function keyToPos(key)
  local x, y, z = key:match('^(%-?%d+),(%-?%d+),(%-?%d+)$')
  return {x = tonumber(x), y = tonumber(y), z = tonumber(z)}
end

local function loadThings()
  if g_things.isOtbLoaded() then
    return true
  end
  local dir = '/things/' .. g_game.getClientVersion() .. '/'
  g_things.loadOtb(dir .. 'items.otb')
  if not g_things.isOtbLoaded() then
    g_logger.warning('[lootlabels] brak ' .. dir .. 'items.otb - etykiety pokaza tylko numery przedmiotow')
    return false
  end
  g_things.loadXml(dir .. 'items.xml')
  return true
end

local function capitalize(name)
  return (name:gsub("(%a)([%w']*)", function(first, rest) return first:upper() .. rest end))
end

-- Opis jednego przedmiotu: tekst etykiety, tier, wartosc w zlomie.
-- ItemType ma w Lua tylko getServerId/getClientId, wiec nazwe bierzemy z Item:getName()
-- (silnik i tak siega po nia do tego samego ItemType).
local function itemInfo(item, instance)
  local clientId = item:getId()
  local serverId = item:getServerId()
  if not serverId or serverId == 0 then
    -- przedmiot powstal zanim wczytalismy items.otb - dociagamy id z mapy typow
    local itemType = g_things.findItemTypeByClientId(clientId)
    serverId = itemType and itemType:getServerId() or 0
  end
  -- serverId 0 = przedmiot spoza items.otb; jego "nazwa" to smieci z pustego typu
  local name = serverId ~= 0 and item:getName() or nil
  if not name or name == '' then
    name = 'item ' .. clientId
  else
    name = capitalize(name)
  end

  local key = tostring(serverId)
  -- Kolejnosc: rzadkosc tej sztuki (z serwera), potem wpis dla typu przedmiotu
  -- (SCRAP.tiers - monety), na koncu common.
  local tier = nil
  if instance then
    if instance.tier and instance.tier ~= 'common' then tier = instance.tier end
    -- Map types share sprites; their actual name comes from the server, even without rarity.
    if instance.name and instance.name ~= '' then name = capitalize(instance.name) end
  end
  if config.tiers[key] == 'unique' or config.tiers[key] == 'mythic' then
    tier = config.tiers[key]
  end
  tier = tier or config.tiers[key] or 'common'
  local count = item:getCount()
  if not count or count < 1 then count = 1 end
  -- Dopisek z wartoscia tylko dla przedmiotow z wlasnym wpisem w SCRAP.values na serwerze.
  -- Zwykle rzeczy licza sie po defaultValue, ale "[1]" przy kazdej z nich to tylko szum.
  local explicit = tonumber(config.values[key])
  local value = (explicit or tonumber(config.defaultValue) or 0) * count

  local text = count > 1 and (count .. 'x ' .. name) or name
  local label = text
  if options.scrap and explicit and value > 0 then
    label = text .. ' [' .. value .. ']'
  end

  return {
    clientId = clientId,
    count = count,
    text = text,
    label = label,
    tier = tier,
    color = instance and instance.color or nil,
    rank = (TIERS[tier] or TIERS.common).rank,
    value = value
  }
end

-- Uklad kratki bez rzadkosci - po nim poznajemy, ze zawartosc sie zmienila i trzeba
-- zapytac serwer od nowa.
local function contentSignature(items)
  local parts = {}
  for i, item in ipairs(items) do
    parts[i] = item:getId() .. 'x' .. (item:getCount() or 1)
  end
  return table.concat(parts, ',')
end

local function sameItems(left, right)
  if not left or not right or #left ~= #right then return false end
  for index, item in ipairs(left) do
    if item ~= right[index] then return false end
  end
  return true
end

local function lootItems(tile)
  local items = {}
  for _, item in ipairs(tile:getItems()) do
    if item:isPickupable() and not item:isGround() then
      items[#items + 1] = item
    end
  end
  return items
end

-- [klucz kratki] = kiedy pierwszy raz zobaczylismy na niej rzecz o dwuznacznej grafice
local ambiguousSince = {}
local AMBIGUOUS_WAIT_MS = 3000

local function collectLoot(tile, key, pos)
  local items = lootItems(tile)

  if #items == 0 then
    rarityPending[key] = nil
    ambiguousSince[key] = nil
    return {}
  end

  -- Rzadkosc znamy tylko dla ukladu kratki, o ktory pytalismy. Po zmianie zawartosci
  -- (podniesienie, nowy drop) pytamy jeszcze raz.
  local signature = contentSignature(items)
  local known = rarityByTile[key]
  if known and (known.signature ~= signature or not sameItems(known.objects, items)) then
    known = nil
  end
  if not known then
    local asked = rarityAsked[key]
    if not asked or asked.signature ~= signature or not sameItems(asked.objects, items)
      or (g_clock.millis() - asked.at) > RARITY_RETRY_MS then
      rarityPending[key] = {pos = pos, signature = signature, objects = items}
    end
  end

  if known then
    ambiguousSince[key] = nil -- serwer odpowiedzial dla tego ukladu kratki: nastepna zmiana czeka od nowa
  end

  local entries = {}
  for index, item in ipairs(items) do
    local instance = known and known.items[index] or nil
    -- serwer dosyla clientId, wiec widac, czy wpis opisuje te sama sztuke
    if instance and instance.id ~= item:getId() then
      instance = nil
    end
    -- Grafika wspolna dla kilku przedmiotow o roznych nazwach (ambiguous_sprites.lua, np. "some
    -- leaves" i "some special leaves"): nazwa bez odpowiedzi serwera to zgadywanie, wiec etykieta
    -- czeka na odpowiedz. Gdy serwer milczy dluzej niz AMBIGUOUS_WAIT_MS, pokazujemy zgadnieta.
    local waiting = false
    if not instance and LootAmbiguousSprites and LootAmbiguousSprites[item:getId()] then
      ambiguousSince[key] = ambiguousSince[key] or g_clock.millis()
      waiting = (g_clock.millis() - ambiguousSince[key]) < AMBIGUOUS_WAIT_MS
    end
    if not waiting then
      local entry = itemInfo(item, instance)
      -- miejsce w liscie przedmiotow kratki; etykiety sortujemy nizej wg rzadkosci,
      -- wiec bez tego nie dalo by sie potem wrocic do wlasciwej sztuki (findItem)
      entry.index = index
      entries[#entries + 1] = entry
    end
  end

  table.sort(entries, function(a, b)
    if a.rank ~= b.rank then return a.rank > b.rank end
    return a.label < b.label
  end)
  return entries
end

-- Wysyla pytanie o rzadkosc dla kratek zebranych w tym odswiezeniu. Reszta poczeka do
-- nastepnego - odpowiedz musi zmiescic sie w limicie wiadomosci.
local function flushRarityRequests()
  if g_clock.millis() < nextRarityRequestAt then
    return
  end
  if not next(rarityPending) then
    return
  end

  local protocol = g_game.getProtocolGame()
  if not protocol then
    rarityPending = {}
    return
  end

  local tiles = {}
  for key, entry in pairs(rarityPending) do
    nextRarityRequestId = nextRarityRequestId % 2147483647 + 1
    tiles[#tiles + 1] = {x = entry.pos.x, y = entry.pos.y, z = entry.pos.z,
      requestId = nextRarityRequestId}
    rarityAsked[key] = {signature = entry.signature, objects = entry.objects,
      requestId = nextRarityRequestId, at = g_clock.millis()}
    rarityPending[key] = nil
    if #tiles >= RARITY_BATCH then
      break
    end
  end

  nextRarityRequestAt = g_clock.millis() + RARITY_REQUEST_INTERVAL_MS
  protocol:sendExtendedJSONOpcode(OPCODE_RARITY, {tiles = tiles})
end

local function signatureOf(entries)
  local parts = {}
  for i, entry in ipairs(entries) do
    parts[i] = entry.clientId .. ':' .. entry.index .. ':' .. entry.tier .. ':'
      .. entry.label .. ':' .. (entry.color or '')
  end
  return table.concat(parts, '|')
end

local function marginBottomFor(height, push)
  return OFFSET_BOTTOM + math.floor(height / 2) + (push or 0)
end

-- margines prawy zmniejsza x, wiec przesuniecie w prawo to odjecie od OFFSET_RIGHT
local function marginRightFor(shift)
  return OFFSET_RIGHT - (shift or 0)
end

-- Przedmiot z kratki, ktory kryje sie pod etykieta (szukany na swiezo - kratka mogla
-- sie zmienic od zbudowania slupka).
--
-- Sam clientId nie wystarcza: na jednej kratce moga lezec dwie sztuki tego samego typu
-- o roznej rzadkosci, a wtedy pierwsza z brzegu to nie ta, ktorej nazwe czyta gracz.
-- Dlatego etykieta pamieta swoje miejsce w liscie przedmiotow kratki (tej samej, ktora
-- sklada collectLoot) i najpierw probujemy trafic w nie. Typ nadal sprawdzamy - gdy
-- kratka sie zmienila, indeks moze juz wskazywac co innego.
local function findItem(pos, clientId, index)
  local tile = g_map.getTile(pos)
  if not tile then
    return nil
  end

  local items = {}
  for _, item in ipairs(tile:getItems()) do
    if item:isPickupable() and not item:isGround() then
      items[#items + 1] = item
    end
  end

  local exact = index and items[index]
  if exact and exact:getId() == clientId then
    return exact
  end

  for _, item in ipairs(items) do
    if item:getId() == clientId then
      return item
    end
  end
  return nil
end

-- Dymek przedmiotu spod etykiety ------------------------------------------------
-- Etykieta lezy na kratce i zabiera jej kursor, wiec game_itemtooltip sam z siebie
-- pokazalby dymek przedmiotu, ktory akurat jest pod tym pikselem - a to zwykle nie ten,
-- ktorego nazwe czyta gracz (slupki bywaja rozsuniete nad sasiednie kratki). Dlatego to
-- my podajemy tamtemu modulowi przedmiot. Adresuje go tak samo jak przy najezdzaniu
-- na mape (pozycja + stackpos + id), wiec jesli dymek wisi juz nad tym samym przedmiotem,
-- nie buduje sie drugi raz - tylko idzie za kursorem.

local hoveredLabel = nil

local function tooltipModule()
  local mod = modules.game_itemtooltip
  if mod and mod.showForWidget then
    return mod
  end
  return nil
end

local function hideTooltip()
  hoveredLabel = nil
  local mod = tooltipModule()
  if mod then
    mod.hideForWidget()
  end
end

local function showTooltip(label)
  local mod = tooltipModule()
  if not mod then
    return
  end
  local item = findItem(label.lootPos, label.lootItemId, label.lootIndex)
  if item then
    mod.showForWidget(label, item)
  else
    mod.hideForWidget(label)
  end
end

-- Slupek znika (przedmiot podniesiony, mapa przewinieta, wylaczone etykiety) - dymek
-- musi zejsc razem z nim, bo nikt inny nie zauwazy, ze etykieta spod kursora przepadla.
local function destroyPanel(panel, tile)
  if not panel then
    return
  end
  if hoveredLabel and (hoveredLabel:isDestroyed() or hoveredLabel:getParent() == panel) then
    hideTooltip()
  end
  if panel:isDestroyed() then
    return
  end

  -- Tile::removeWidget() juz wywoluje destroy() na przypietym widzecie. Nie wolno
  -- przed nim niszczyc panelu recznie, bo UIWidget wypisze warning o drugim destroy.
  -- Gdy kratka nalezy juz do innego modulu (np. cast bara), panel lootu nie jest do
  -- niej przypiety i wtedy sprzatamy go bezposrednio.
  if tile and tile:getWidget() == panel then
    tile:removeWidget()
  else
    panel:destroy()
  end
end

local function onLabelHover(label, hovered)
  local tier = TIERS[label.lootTier] or TIERS.common
  label:setBackgroundColor(hovered and tier.hover or tier.background)
  if hovered then
    hoveredLabel = label
    showTooltip(label)
  elseif hoveredLabel == label then
    hideTooltip()
  end
end

-- Etykieta nie ma dzieci, a UIWidget::propagateOnMouseMove wklada do listy odbiorcow
-- tylko widgety z dziecmi - ruch myszy po etykiecie dostaje wiec dopiero slupek.
-- Przesuwamy tu dymek za kursorem; zdarzenia nie zatrzymujemy (zwracamy false), bo
-- mapa pilnuje na nim wlasnego stanu, a game_itemtooltip i tak wie, ze podpowiedz
-- nalezy teraz do etykiety.
local function onPanelMouseMove(panel, mousePos, mouseMoved)
  if hoveredLabel and not hoveredLabel:isDestroyed() and hoveredLabel:isHovered() then
    showTooltip(hoveredLabel)
  end
  return false
end

-- Podejscie po przedmiot ---------------------------------------------------------
-- Klikniecie etykiety przedmiotu, ktorego nie da sie jeszcze podniesc (za daleko albo za
-- przeszkoda): postac nie biegnie na jego kratke, tylko na PIERWSZA kratke sciezki,
-- z ktorej serwer juz na to pozwoli - i tam podnosi sama (prosba usera 21.11.2026;
-- wczesniej bieg konczyl sie na przedmiocie i trzeba bylo kliknac drugi raz).
--
-- Warunki sa lustrem Player.pickupLoot (server/data/lib/core/scrap.lua): ten sam poziom,
-- odleglosc <= pickupRange, czysta linia wzroku, krotka sciezka pieszo do przedmiotu.
-- Zmiana tamtych regul wymaga zmiany tutaj - inaczej postac stanie tam, skad serwer odmowi.
--
-- pendingPickup = {pos, clientId, index, stop, expiresAt}
--   stop = kratka, na ktora idziemy; nil, gdy klient nie umial policzyc sciezki - idziemy
--          wtedy po staremu na kratke przedmiotu i podnosimy, gdy tylko sie da.
-- Celowo bez g_game.stop() i bez sledzenia, czy gracz zmienil zdanie: marsz konczy sie sam
-- na kratce stop, a jesli gracz pojdzie gdzie indziej, zamiar po prostu wygasa po czasie.
local PICKUP_WALK_TIMEOUT_MS = 15000
-- Otc::PathFindIgnoreCreatures (gamelib/const.lua nie ma tej flagi w PathFindFlags):
-- potwor stojacy na przedmiocie albo po drodze nie moze uniewaznic planu, bo i tak
-- zatrzymujemy sie wczesniej, a prawdziwa trase wyznacza potem player:autoWalk
local PATH_IGNORE_CREATURES = 16
-- Otc::Direction -> przesuniecie; sciezka z g_map.findPath to lista kierunkow
local DIRECTION_OFFSET = {
  [0] = {0, -1}, [1] = {1, 0}, [2] = {0, 1}, [3] = {-1, 0},
  [4] = {1, -1}, [5] = {1, 1}, [6] = {-1, 1}, [7] = {-1, -1}
}
local pendingPickup = nil

-- Czy z kratki `from` serwer pozwoli podniesc przedmiot lezacy na `pos` (bez warunku sciezki).
local function canPickupFrom(from, pos)
  if from.z ~= pos.z then
    return false
  end
  local distance = math.max(math.abs(pos.x - from.x), math.abs(pos.y - from.y))
  return distance <= (config.pickupRange or 4) and g_map.isSightClear(from, pos)
end

-- Pierwsza kratka sciezki z `from` do przedmiotu, z ktorej da sie go podniesc.
-- nil = klient nie zna drogi (wolajacy idzie wtedy po staremu na kratke przedmiotu).
local function pickupStopTile(from, pos)
  if from.z ~= pos.z then
    return nil
  end
  local dirs, status = g_map.findPath(from, pos, 50000, PATH_IGNORE_CREATURES)
  if type(dirs) ~= 'table' or status ~= PathFindResults.Ok or #dirs == 0 then
    return nil
  end
  -- Serwer szuka drogi do przedmiotu w promieniu pickupRange + 2 kratek i odrzuca dluzsza
  -- niz 2 * pickupRange. Reszta naszej sciezki nie dluzsza niz pickupRange + 2 krokow
  -- miesci sie w obu limitach (plot miedzy graczem a przedmiotem: widac, ale trzeba obejsc).
  local maxStepsLeft = (config.pickupRange or 4) + 2
  local x, y = from.x, from.y
  for i, dir in ipairs(dirs) do
    local offset = DIRECTION_OFFSET[dir]
    if not offset then
      return nil
    end
    x, y = x + offset[1], y + offset[2]
    local step = {x = x, y = y, z = from.z}
    if #dirs - i <= maxStepsLeft and canPickupFrom(step, pos) then
      return step
    end
  end
  return nil
end

-- Po kazdej zmianie pozycji gracza (LocalPlayer.onPositionChange - pozycja potwierdzona
-- przez serwer, nie prewalk): jesli doszlismy tam, skad da sie podniesc, podnosimy.
local function checkPendingPickup()
  local pending = pendingPickup
  if not pending then
    return
  end
  local player = g_game.getLocalPlayer()
  local myPos = player and player:getPosition()
  if not myPos or g_clock.millis() > pending.expiresAt then
    pendingPickup = nil
    return
  end

  local arrived
  if pending.stop then
    arrived = myPos.x == pending.stop.x and myPos.y == pending.stop.y and myPos.z == pending.stop.z
  else
    arrived = canPickupFrom(myPos, pending.pos)
  end
  if not arrived then
    return
  end

  pendingPickup = nil
  -- przedmiotu szukamy na swiezo: przez czas marszu ktos mogl go zabrac albo loot wygasl
  local item = findItem(pending.pos, pending.clientId, pending.index)
  if item then
    send(describeItemRequest('pickup', item, pending.pos))
  end
end

-- Lewy klik: do plecaka. Nie uzywamy natywnego ruchu przedmiotu - serwer bierze w nim
-- zawsze wierzchni przedmiot kratki ("Sorry, not possible" dla spodnich). Zamiast tego
-- prosimy serwer opcode'em (dziala do pickupRange kratek), a z daleka podchodzimy tylko
-- na zasieg i podnosimy po dojsciu (blok "Podejscie po przedmiot" wyzej).
local function onLabelClick(label)
  local item = findItem(label.lootPos, label.lootItemId, label.lootIndex)
  if item and g_keyboard.getModifiers() == KeyboardShiftModifier and modules.game_itemtooltip then
    return modules.game_itemtooltip.shareItem(item)
  end
  local player = g_game.getLocalPlayer()
  if not item or not player then
    return true
  end
  local pos = item:getPosition()
  local myPos = player:getPosition()
  if not pos or not myPos then
    return true
  end
  -- kazde klikniecie zastepuje poprzedni zamiar podniesienia
  pendingPickup = nil
  if canPickupFrom(myPos, pos) then
    send(describeItemRequest('pickup', item, pos))
  else
    local stop = pickupStopTile(myPos, pos)
    pendingPickup = {
      pos = {x = pos.x, y = pos.y, z = pos.z},
      clientId = label.lootItemId,
      index = label.lootIndex,
      stop = stop,
      expiresAt = g_clock.millis() + PICKUP_WALK_TIMEOUT_MS
    }
    player:autoWalk(stop or pos)
  end
  return true
end

-- Prawy klik: zwykle menu przedmiotu (Look, Use, Rozwal na zlom...). Zwracamy true
-- takze dla lewego, zeby mapa nie potraktowala klikniecia jako marszu.
local function onLabelMouseRelease(label, mousePos, mouseButton)
  if mouseButton == MouseRightButton then
    local item = findItem(label.lootPos, label.lootItemId, label.lootIndex)
    if item then
      modules.game_interface.createThingMenu(mousePos, item, item, nil)
    end
  end
  return true
end

-- Aktualizuje etykiety bez odpinania panelu od kratki. Transformacja (Torch ->
-- Lit Torch) i odpowiedz serwera nie powinny resetowac pozycji ani stanu hover.
local function updateWidget(panel, entries, pos)
  local children = panel:getChildren()
  for i = #children, #entries + 1, -1 do
    if hoveredLabel == children[i] then hideTooltip() end
    children[i]:destroy()
  end
  local width, height = 0, 0
  for i, entry in ipairs(entries) do
    local label = children[i] or g_ui.createWidget('LootLabel', panel)
    local tier = TIERS[entry.tier] or TIERS.common
    -- ramka etykiety ma zawsze ten sam kolor, co napis (kolor sztuki z serwera, np. kamienia
    -- przy gemach, a bez niego kolor stopnia) - tlo zmienia sie pod kursorem, ramka nie
    local textColor = entry.color or tier.color
    label:setColor(textColor)
    label:setBorderColor(textColor)
    label:setBackgroundColor(label:isHovered() and tier.hover or tier.background)
    label:setText(entry.label)
    label.lootPos = {x = pos.x, y = pos.y, z = pos.z}
    label.lootItemId = entry.clientId
    label.lootIndex = entry.index
    label.lootTier = entry.tier
    label.onHoverChange = onLabelHover
    label.onClick = onLabelClick
    label.onMouseRelease = onLabelMouseRelease
    -- wyzsza rzadkosc = wieksza ramka: odsuwa sie od napisu o tyle samo pikseli z kazdej
    -- strony, wiec szerokosc rosnie o te sama liczbe pikseli, co wysokosc
    local labelHeight = labelHeightFor(tier)
    local labelWidth = label:getTextSize().width + LABEL_PADDING + (labelHeight - LABEL_HEIGHT)
    label:setWidth(labelWidth)
    label:setHeight(labelHeight)
    width = math.max(width, labelWidth)
    height = height + labelHeight
  end
  height = height + (#entries - 1) * LABEL_SPACING
  panel:setWidth(width)
  panel:setHeight(height)
  if hoveredLabel and hoveredLabel:getParent() == panel then
    showTooltip(hoveredLabel)
  end
  return width, height
end

-- Buduje slupek tylko dla nowej kratki; pozniej zachowujemy ten sam widget.
local function buildWidget(entries, pos, mapPanel)
  local panel = g_ui.createWidget('LootLabelPanel', mapPanel)
  local width, height = updateWidget(panel, entries, pos)
  panel:setMarginRight(marginRightFor(0))
  panel:setMarginBottom(marginBottomFor(height, 0))
  panel.onMouseMove = onPanelMouseMove
  return panel, width, height
end

-- Kratka przyjmuje tylko jeden widget (tile:setWidget), a pasek ladowania czaru
-- (game_castbar) tez z niego korzysta. Gdy ktos castuje stojac na przedmiotach,
-- etykiety ustepuja mu na te pare sekund - inaczej oba moduly co klatke kasowalyby
-- sobie nawzajem widget.
local function castBusy(pos)
  local mod = modules.game_castbar
  return mod ~= nil and mod.isTileBusy ~= nil and mod.isTileBusy(pos)
end

-- Kratka moze juz nie istniec (mapa przewinieta, teleport), a slupek dalej wisi
-- w drzewie UI i lapalby klikniecia - dlatego niszczymy go tez przez wlasna referencje.
local function removeLabel(key)
	lastLayoutSignature = nil
  local info = labels[key]
  labels[key] = nil
  -- kratka pusta: rzadkosc jej zawartosci przestaje byc do czegokolwiek potrzebna
  rarityByTile[key] = nil
  rarityAsked[key] = nil
  rarityPending[key] = nil
  local pos = keyToPos(key)
  local tile = g_map.getTile(pos)
  if info then
    -- destroyPanel odpina tylko ten konkretny panel. Jesli na kratce jest juz cast
    -- bar, zostawia go w spokoju i niszczy jedynie stara referencje lootu.
    destroyPanel(info.panel, tile)
  end
end

local function clearLabels()
  for key in pairs(labels) do
    removeLabel(key)
  end
  labels = {}
end

-- Ile pikseli ekranu ma jedna kratka. UIMap wpasowuje mape w swoj prostokat (bez 1 px
-- ramki) i przy keepAspectRatio skaluje jednakowo w obu osiach - liczymy tak samo.
local function tileScreenSize(mapPanel, dimension)
  local rect = mapPanel:getPaddingRect()
  local tsX = (rect.width - 2) / math.max(1, dimension.width)
  local tsY = (rect.height - 2) / math.max(1, dimension.height)
  if mapPanel:isKeepAspectRatioEnabled() then
    local ts = math.min(tsX, tsY)
    tsX, tsY = ts, ts
  end
  return tsX, tsY
end

-- Rozsuwa slupki, zeby zaden nie zachodzil na inny: idziemy od najnizszego na ekranie
-- i kazdemu kolejnemu szukamy wolnego miejsca - w bok (na przemian w prawo i w lewo,
-- od najmniejszych skokow) albo w gore nad przeszkode. Wygrywa wariant o najmniejszym
-- koszcie (piksele w bok + PUSH_WEIGHT * piksele w gore), wiec przy jednym nachodzeniu
-- slupek podskakuje i zostaje nad swoja kratka, a gesty loot rozlewa sie na boki
-- zamiast rosnac w wieze (jak w PoE). Pozycje liczymy w pikselach ekranu wzgledem
-- kratki gracza, dokladnie tak, jak Tile::drawWidget: srodek = kratka + SPRITE_SIZE
-- - marginesy.

-- O ile pikseli w gore trzeba wypchnac slupek o danej szerokosci, zeby byl wolny.
local function pushFor(x1, x2, bottom, height, placed)
  local push = 0
  local guard = 0
  local moved = true
  while moved and guard < 40 do
    moved = false
    guard = guard + 1
    local y2 = bottom - push
    local y1 = y2 - height
    for _, other in ipairs(placed) do
      if x1 < other.x2 + LABEL_GAP and x2 > other.x1 - LABEL_GAP
        and y1 < other.y2 + LABEL_GAP and y2 > other.y1 - LABEL_GAP then
        push = push + (y2 - (other.y1 - LABEL_GAP))
        moved = true
        break
      end
    end
  end
  return push
end

local function arrangeStacks(stacks, tsX, tsY)
  for _, stack in ipairs(stacks) do
    stack.centerX = stack.dx * tsX + SPRITE_SIZE - OFFSET_RIGHT
    stack.ay = stack.dy * tsY
    stack.bottom = stack.ay + SPRITE_SIZE - OFFSET_BOTTOM
  end
  table.sort(stacks, function(a, b)
    if a.ay ~= b.ay then return a.ay > b.ay end
    return a.centerX < b.centerX
  end)

  local placed = {}
  for _, stack in ipairs(stacks) do
    local half = stack.width / 2
    local bestShift, bestPush, bestCost = 0, 0, nil
    for _, shift in ipairs(SHIFTS) do
      -- kandydaci ida rosnaco co do |shift|, a koszt nigdy nie jest od niego mniejszy
      if bestCost and math.abs(shift) >= bestCost then break end
      local x1 = stack.centerX + shift - half
      local push = pushFor(x1, x1 + stack.width, stack.bottom, stack.height, placed)
      local cost = math.abs(shift) + PUSH_WEIGHT * push
      if not bestCost or cost < bestCost then
        bestShift, bestPush, bestCost = shift, push, cost
        if cost == 0 then break end
      end
    end
    local x1 = stack.centerX + bestShift - half
    local y2 = stack.bottom - bestPush
    placed[#placed + 1] = {x1 = x1, x2 = x1 + stack.width, y1 = y2 - stack.height, y2 = y2}
    stack.push = math.floor(bestPush + 0.5)
    stack.shift = bestShift
  end
end

local function labelsVisible()
  return options.show and (not options.hold or g_keyboard.isAltPressed())
end

-- Okresowy przeglad zostaje dla zmian widoku, Alt i widgetow innych modulow.
-- Zmiany przedmiotow odswiezamy dodatkowo przez zdarzenia Tile (ponizej).
local reportedErrors = {}

local function refreshUnsafe()
  if not g_game.isOnline() then
    return
  end

  if not labelsVisible() then
    if next(labels) then
      clearLabels()
    end
    return
  end

  local player = g_game.getLocalPlayer()
  local mapPanel = modules.game_interface.getMapPanel()
  if not player or not mapPanel then
    return
  end
  local center = player:getPosition()
  if not center then
    return
  end

  local dimension = mapPanel:getVisibleDimension()
  local rangeX = math.ceil(dimension.width / 2)
  local rangeY = math.ceil(dimension.height / 2)
  local seen = {}
  local stacks = {}

  for dy = -rangeY, rangeY do
    for dx = -rangeX, rangeX do
      local pos = {x = center.x + dx, y = center.y + dy, z = center.z}
      local tile = g_map.getTile(pos)
      if tile then
        local key = posKey(pos)
        local entries = collectLoot(tile, key, pos)
        if #entries > 0 and not castBusy(pos) then
          seen[key] = true
          local signature = signatureOf(entries)
          local info = labels[key]
          -- brak widgetu mimo wpisu = silnik wyczyscil kratke (np. po teleporcie)
          if not info or info.panel:isDestroyed() or tile:getWidget() ~= info.panel then
            if info then
              destroyPanel(info.panel, tile)
            elseif tile:getWidget() then
              -- Nie mamy referencji do zastanego widgetu, ale kratka nie jest zajeta
              -- przez cast bar (warunek wyzej). Usuwamy go jedna, natywna sciezka.
              tile:removeWidget()
            end
            local panel, width, height = buildWidget(entries, pos, mapPanel)
            lastLayoutSignature = nil
            tile:setWidget(panel)
            info = {signature = signature, width = width, height = height, push = 0,
              shift = 0, panel = panel}
            labels[key] = info
          elseif info.signature ~= signature then
            info.width, info.height = updateWidget(info.panel, entries, pos)
            info.signature = signature
            info.panel:setMarginBottom(marginBottomFor(info.height, info.push))
            lastLayoutSignature = nil
          end
          stacks[#stacks + 1] = {key = key, tile = tile, info = info,
            dx = dx, dy = dy, width = info.width, height = info.height}
        elseif labels[key] then
          removeLabel(key)
        end
      end
    end
  end

  for key in pairs(labels) do
    if not seen[key] then
      removeLabel(key)
    end
  end

  local tsX, tsY = tileScreenSize(mapPanel, dimension)
  local geometry = {tostring(tsX), tostring(tsY)}
  for _, stack in ipairs(stacks) do
    -- Ruch gracza przesuwa wszystkie kratki jednakowo. Pozycje swiata i rozmiary
    -- wystarczaja do wykrycia zmiany kolizji; sam ruch kamery nie zmienia ukladu.
    geometry[#geometry + 1] = table.concat({stack.key, stack.width, stack.height}, ':')
  end
  local layoutSignature = table.concat(geometry, '|')
  if layoutSignature ~= lastLayoutSignature then
    if #stacks > 1 then arrangeStacks(stacks, tsX, tsY) end
    lastLayoutSignature = layoutSignature
  else
    -- Pozycje wzgledem siebie nie zmienily sie: nie licz ponownie kolizji
    -- wszystkich etykiet co 150 ms.
    for _, stack in ipairs(stacks) do
      stack.push, stack.shift = stack.info.push, stack.info.shift
    end
  end
  for _, stack in ipairs(stacks) do
    local push = stack.push or 0
    local shift = stack.shift or 0
    if stack.info.push ~= push or stack.info.shift ~= shift then
      local panel = stack.tile:getWidget()
      if panel then
        panel:setMarginBottom(marginBottomFor(stack.height, push))
        panel:setMarginRight(marginRightFor(shift))
      end
      stack.info.push = push
      stack.info.shift = shift
    end
  end

  flushRarityRequests()
end

local function refresh()
  local ok, err = pcall(refreshUnsafe)
  if not ok and not reportedErrors[tostring(err)] then
    reportedErrors[tostring(err)] = true
    g_logger.error('[lootlabels] ' .. tostring(err))
  end
end

-- Jedno odswiezenie po obsludze pakietu, bez czekania na cykl 150 ms.
-- Transformacja usuwa stary przedmiot i dodaje nowy; Tile::clean dodatkowo
-- niszczy widget. Odczytujemy dopiero koncowy stan, laczac cala serie zdarzen.
local function queueRefresh()
  if pendingRefreshEvent or not g_game.isOnline() then return end
  pendingRefreshEvent = addEvent(function()
    pendingRefreshEvent = nil
    refresh()
  end)
end

local function onTileThingChange(tile, thing)
  if not thing or not thing:isItem() or not thing:isPickupable() or thing:isGround()
      or not g_game.isOnline() or not labelsVisible() then return end
  local player = g_game.getLocalPlayer()
  local mapPanel = modules.game_interface.getMapPanel()
  if not player or not mapPanel then return end
  local center, pos = player:getPosition(), tile:getPosition()
  if not center or not pos or pos.z ~= center.z then return end
  local dimension = mapPanel:getVisibleDimension()
  if math.abs(pos.x - center.x) <= math.ceil(dimension.width / 2)
      and math.abs(pos.y - center.y) <= math.ceil(dimension.height / 2) then
    queueRefresh()
  end
end

-- "+N gold" / "+N scrap" nad postacia --------------------------------------------
-- Tekst przypiety do stworzenia (Creature:setText) rysuje sie pod paskiem zdrowia.
-- Przyrosty z krotkiego okna sumujemy w jeden napis, bo loot z jednego potwora
-- wygasa w tej samej sekundzie. Zloto z lootu nie lezy na ziemi - idzie prosto do
-- banku (SCRAP.dropItems na serwerze), wiec to jedyne miejsce, gdzie gracz je widzi.

local GOLD_GAIN_COLOR = '#ffd24a'
local SCRAP_GAIN_COLOR = '#b3b3b3'
local GAIN_MS = 1500
local GAIN_LABEL_PADDING = 6
local GAIN_LABEL_HEIGHT = 14   -- musi sie zgadzac z wysokoscia w stylu GainLabel
local GAIN_LABEL_SPACING = 2   -- ... a to ze spacing w GainPanel
local goldGainTotal = 0
local scrapGainTotal = 0
local gainEvent = nil
local gainPanel = nil
local goldGainLabel = nil
local scrapGainLabel = nil

local function hideGains()
  gainEvent = nil
  goldGainTotal = 0
  scrapGainTotal = 0
  if gainPanel then
    gainPanel:setVisible(false)
  end
end

-- Slupek budujemy raz, przy pierwszym przyroscie - panel mapy istnieje dopiero,
-- gdy modul gry jest wczytany.
local function ensureGainPanel()
  if gainPanel and not gainPanel:isDestroyed() then
    return true
  end
  local mapPanel = modules.game_interface and modules.game_interface.getMapPanel()
  if not mapPanel then
    return false
  end
  gainPanel = g_ui.createWidget('GainPanel', mapPanel)
  goldGainLabel = g_ui.createWidget('GainLabel', gainPanel)
  goldGainLabel:setColor(GOLD_GAIN_COLOR)
  scrapGainLabel = g_ui.createWidget('GainLabel', gainPanel)
  scrapGainLabel:setColor(SCRAP_GAIN_COLOR)
  return true
end

-- Zwraca szerokosc etykiety (0, gdy ukryta) - potrzebna do wymiarow slupka.
local function setGainLabel(label, text)
  if not text then
    label:setVisible(false)
    return 0
  end
  label:setText(text)
  local width = label:getTextSize().width + GAIN_LABEL_PADDING
  label:setWidth(width)
  label:setVisible(true)
  return width
end

-- Zloto i zlom maja osobne etykiety, bo kazda ma swoj kolor. Ta sama chwila moze
-- przyniesc oba naraz - wtedy stoja jedna nad druga.
local function showGains()
  if not ensureGainPanel() then
    return
  end

  local goldWidth = setGainLabel(goldGainLabel,
    goldGainTotal > 0 and ('+' .. comma_value(goldGainTotal) .. ' gold') or nil)
  local scrapWidth = setGainLabel(scrapGainLabel,
    scrapGainTotal > 0 and ('+' .. scrapGainTotal .. ' scrap') or nil)

  local count = (goldWidth > 0 and 1 or 0) + (scrapWidth > 0 and 1 or 0)
  if count == 0 then
    gainPanel:setVisible(false)
    return
  end

  -- Slupek musi dostac wymiary jawnie: etykiety sa fixed-size, wiec uklad ich nie
  -- rozciaga, a przy zerowej szerokosci panelu lezalyby poza jego prostokatem -
  -- UIWidget::drawChildren wycina wtedy dzieci i nie widac nic.
  gainPanel:setWidth(math.max(goldWidth, scrapWidth))
  gainPanel:setHeight(count * GAIN_LABEL_HEIGHT + (count - 1) * GAIN_LABEL_SPACING)
  gainPanel:setVisible(true)

  if gainEvent then
    removeEvent(gainEvent)
  end
  gainEvent = scheduleEvent(hideGains, GAIN_MS)
end

local function showGoldGain(gain)
  goldGainTotal = goldGainTotal + gain
  showGains()
end

local function showScrapGain(gain)
  scrapGainTotal = scrapGainTotal + gain
  showGains()
end

-- Komunikacja z serwerem -------------------------------------------------------

local function onOpcode(protocol, opcode, buffer)
  local ok, data = pcall(json.decode, buffer)
  if not ok or type(data) ~= 'table' then
    return
  end

  if data.balance ~= nil then
    local newBalance = tonumber(data.balance) or balance
    if balanceKnown and newBalance > balance then
      showScrapGain(newBalance - balance)
    end
    balance = newBalance
    balanceKnown = true
    if modules.game_skillpoints and modules.game_skillpoints.setScrap then
      modules.game_skillpoints.setScrap(balance)
    end
  end

  if data.bank ~= nil then
    local newBank = tonumber(data.bank) or bank
    if bankKnown and newBank > bank then
      showGoldGain(newBank - bank)
    end
    bank = newBank
    bankKnown = true
    if modules.game_skillpoints and modules.game_skillpoints.setBank then
      modules.game_skillpoints.setBank(bank)
    end
  end

  if data.tiers ~= nil then
    config.tiers = type(data.tiers) == 'table' and data.tiers or {}
    config.values = type(data.values) == 'table' and data.values or {}
    config.defaultValue = tonumber(data.defaultValue) or 1
    config.pickupTime = tonumber(data.pickupTime)
    config.pickupRange = tonumber(data.pickupRange) or 4
    -- nowe kolory/wartosci: slupki zbuduja sie od nowa przy najblizszym odswiezeniu
    clearLabels()
  end
end

-- Zadanie dotyczace konkretnej sztuki. Serwer adresuje ja pozycja i stackpos, ale
-- miedzy pokazaniem pytania a potwierdzeniem w tym miejscu moze juz lezec cos innego.
-- Dosylamy wiec to, co gracz widzial: typ, liczbe (tylko gdy klient ja zna) i ramke
-- rzadkosci (tylko plecak/ekwipunek - przedmioty na ziemi przychodza bez ramki).
-- Serwer porownuje to z aktualna sztuka i odmawia przy roznicy.
function describeItemRequest(action, thing, pos)
  local request = {action = action, x = pos.x, y = pos.y, z = pos.z,
    stack = thing:getStackPos(), id = thing:getId()}
  if thing:isStackable() then
    request.count = thing:getCount()
  end
  if pos.x == 65535 and thing.getCustomAttribute then
    request.frame = thing:getCustomAttribute(1) or 0
  end
  return request
end

-- Menu kontekstowe (game_interface.createThingMenu) -> pytanie -> serwer rozwala.
function destroyItem(thing)
  if not thing or not thing:isItem() then
    return
  end
  local pos = thing:getPosition()
  if not pos then
    return
  end

  local info = itemInfo(thing)
  local question = 'Scrap ' .. info.text .. '?'
  if info.value > 0 then
    question = question .. '\nYou will get ' .. info.value .. ' scrap.'
  end

  local box
  local function close()
    if box then
      box:destroy()
      box = nil
    end
  end
  local function confirm()
    send(describeItemRequest('destroy', thing, pos))
    close()
  end
  -- Enter NIE potwierdza: czwarty argument displayGeneralBox to callback od Entera,
  -- a to okno niszczy przedmiot bezpowrotnie. Odruchowe siegniecie po Enter (czat!)
  -- kasowalo rzecz spod kursora. Enter i Escape robia to samo - zamykaja.
  box = displayGeneralBox('Scrap', question, {
    {text = 'Yes', callback = confirm},
    {text = 'No', callback = close}
  }, close, close)
end

function getBalance()
  return balance
end

function getBank()
  return bank
end

function getPickupTime()
  return config.pickupTime
end

-- client_options (zakladka Custom) wola to przy kazdej zmianie.
function setOption(key, value)
  if key == 'lootLabels' then
    options.show = value and true or false
  elseif key == 'lootLabelsHold' then
    options.hold = value and true or false
  elseif key == 'lootLabelsScrap' then
    options.scrap = value and true or false
    clearLabels()
  end
  queueRefresh()
end

-- Serwer wysyla te migawke po natywnych pakietach udanego przeniesienia.
-- Wiazemy ja z obiektami, ktore SA TERAZ na kratce, zanim wykona sie queueRefresh.
-- Nie przenosimy danych po samym clientId: dwie tarcze moga miec rozne afiksy.
local function acceptRarityUpdate(key, pos, instances)
  if type(instances) ~= 'table' then return end
  local tile = g_map.getTile(pos)
  if not tile then return end
  local objects = lootItems(tile)
  if #objects ~= #instances then return end
  for index, item in ipairs(objects) do
    local instance = instances[index]
    if type(instance) ~= 'table' or instance.id ~= item:getId()
        or instance.count ~= item:getCount() then return end
  end
  rarityByTile[key] = {signature = contentSignature(objects), objects = objects, items = instances}
  -- Starsza odpowiedz na zapytanie nie moze nadpisac nowszej migawki ruchu.
  rarityAsked[key] = nil
  rarityPending[key] = nil
  queueRefresh()
end

-- Odpowiedz na pytanie o rzadkosc: dla kazdej kratki lista sztuk w tej samej kolejnosci,
-- w ktorej widzi je klient. Zapamietujemy ja pod ukladem, o ktory pytalismy - jesli
-- zawartosc zmienila sie w miedzyczasie, nastepne odswiezenie zapyta jeszcze raz.
local function onRarityOpcode(protocol, opcode, buffer)
  local ok, data = pcall(json.decode, buffer)
  if not ok or type(data) ~= 'table' or type(data.tiles) ~= 'table' then
    return
  end

  for _, entry in ipairs(data.tiles) do
    -- klucz skladamy z calkowitych wspolrzednych, zeby pasowal do tego z pytania
    -- niezaleznie od tego, jak json odda liczby
    local pos = {
      x = math.floor(tonumber(entry.x) or 0),
      y = math.floor(tonumber(entry.y) or 0),
      z = math.floor(tonumber(entry.z) or 0)
    }
    local key = posKey(pos)
    local asked = rarityAsked[key]
    if data.action == 'update' then
      acceptRarityUpdate(key, pos, entry.items)
    elseif asked and entry.requestId == asked.requestId and type(entry.items) == 'table' then
      rarityByTile[key] = {signature = asked.signature, objects = asked.objects, items = entry.items}
      rarityAsked[key] = nil
      queueRefresh()
    end
  end
end

function onGameStart()
  nextRarityRequestAt = 0
  loadThings()
  rarityByTile = {}
  rarityAsked = {}
  rarityPending = {}
  clearLabels()
  balanceKnown = false
  bankKnown = false
  if refreshEvent then
    removeEvent(refreshEvent)
  end
  refreshEvent = cycleEvent(refresh, REFRESH_MS)
  queueRefresh()
  send({action = 'state'})
end

function onGameEnd()
  pendingPickup = nil
  if pendingRefreshEvent then
    removeEvent(pendingRefreshEvent)
    pendingRefreshEvent = nil
  end
  if refreshEvent then
    removeEvent(refreshEvent)
    refreshEvent = nil
  end
  if gainEvent then
    removeEvent(gainEvent)
    gainEvent = nil
  end
  goldGainTotal = 0
  scrapGainTotal = 0
  if gainPanel and not gainPanel:isDestroyed() then
    gainPanel:destroy()
  end
  gainPanel = nil
  balanceKnown = false
  bankKnown = false
  rarityByTile = {}
  rarityAsked = {}
  rarityPending = {}
  clearLabels()
end

function init()
  g_ui.importStyle('lootlabels')
  tileCallbacksWereEnabled = g_game.isTileThingLuaCallbackEnabled()
  g_game.enableTileThingLuaCallback(true)
  connect(Tile, {onAddThing = onTileThingChange, onRemoveThing = onTileThingChange})
  connect(LocalPlayer, {onPositionChange = queueRefresh})
  connect(LocalPlayer, {onPositionChange = checkPendingPickup})
  connect(g_game, {
    onGameStart = onGameStart,
    onGameEnd = onGameEnd
  })
  ProtocolGame.registerExtendedOpcode(OPCODE, onOpcode)
  ProtocolGame.registerExtendedOpcode(OPCODE_RARITY, onRarityOpcode)

  if modules.client_options then
    for _, key in ipairs({'lootLabels', 'lootLabelsHold', 'lootLabelsScrap'}) do
      local value = modules.client_options.getOption(key)
      if value ~= nil then
        setOption(key, value)
      end
    end
  end

  if g_game.isOnline() then
    onGameStart()
  end
end

function terminate()
  disconnect(Tile, {onAddThing = onTileThingChange, onRemoveThing = onTileThingChange})
  disconnect(LocalPlayer, {onPositionChange = queueRefresh})
  disconnect(LocalPlayer, {onPositionChange = checkPendingPickup})
  g_game.enableTileThingLuaCallback(tileCallbacksWereEnabled)
  disconnect(g_game, {
    onGameStart = onGameStart,
    onGameEnd = onGameEnd
  })
  ProtocolGame.unregisterExtendedOpcode(OPCODE)
  ProtocolGame.unregisterExtendedOpcode(OPCODE_RARITY)
  onGameEnd()
end
