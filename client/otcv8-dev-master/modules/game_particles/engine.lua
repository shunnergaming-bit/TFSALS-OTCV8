--- Silnik czastek - symulacja i rysowanie.
---
--- OTCv8 nie ma wlasnego systemu czastek (wyciety z otclienta), wiec caly silnik
--- siedzi tu, w Lua. Jedna czastka = jeden widget z teksturami z
--- data/images/game/particles. Widgety chodza z puli (pool), wiec w trakcie
--- efektu nie tworzymy ani nie niszczymy zadnego.
---
--- Czastka NIE rusza sie prostokatem widgetu. UIWidget::setRect przy kazdej
--- zmianie dokłada zdarzenie do kolejki klienta (geometria + layout rodzica, a
--- na dodatek onGeometryChange rodzica wciaga dzieci z powrotem do srodka przez
--- bindRectToParent). Przy stu czastkach 60 razy na sekunde kolejka przestawala
--- sie oprozniac i klient krzyczal "the event list is not getting empty".
--- Dlatego kazdy widget czastki ma prostokat rowny CALEJ warstwie i ustawiony
--- raz, a czastke przesuwa i skaluje setImageRect - to tylko przeliczenie
--- wspolrzednych obrazka, bez zdarzen i bez layoutu.
---
--- Konsekwencja: setRotation odpada (obracalby wokol srodka warstwy). Obrot
--- bierzemy z gotowych klatek - <tekstura>_spin.png ma 24 obroty, wybiera je
--- setImageClip.
---
--- Wspolrzedne. Czastki liczymy w "pikselach mapy" (1 kratka = 32 px, tak jak
--- sprite) wzgledem kotwicy efektu. Dopiero przy rysowaniu przeliczamy je na
--- piksele ekranu - dzieki temu efekt wyglada tak samo przy kazdym zoomie.
---
--- Przeliczenie kratka -> ekran. UIMap nie oddaje tego wprost, ale oddaje ruch
--- odwrotny: getPosition(punkt) mowi, na ktorej kratce lezy punkt ekranu, a
--- getPositionOffset(punkt) - ile pikseli od jej lewego gornego rogu. Pytamy
--- wiec o srodek mapy raz na klatke i z odpowiedzi skladamy pozycje rogu tej
--- kratki na ekranie. To jedyny sposob, ktory sam z siebie uwzglednia
--- przesuniecie kamery przy chodzeniu (MapView::calcFramebufferSource dolicza
--- walkOffset sledzonego stwora) - liczone recznie rozjezdzalo sie o pol kratki.

ParticleEngine = {}

-- rozmiar sprite'a w silniku; przy tej wersji Tibii zawsze 32
local SPRITE_SIZE = 32
-- co ile ms liczymy klatke symulacji (~60 fps)
local UPDATE_MS = 16
-- dluzsza przerwa (okno w tle, zadyszka) nie ma przyspieszac symulacji
local MAX_DELTA = 0.1
-- sufit na wszystkie efekty razem; powyzej nowe czastki po prostu nie powstaja
local MAX_PARTICLES = 1200
-- po tylu sekundach bez widoku konczymy efekt (zapomniane petle)
local HIDDEN_TIMEOUT = 60
-- ile krokow ma gradient koloru (setImageColor wolamy tylko przy zmianie kroku)
local COLOR_STEPS = 16

local TEXTURE_DIR = '/images/game/particles/'

-- Tekstury z arkuszem obrotow (client/make-particles.py). Kolo, poswiata i dym
-- sa okragle - obrot nic by w nich nie zmienil, wiec arkusza nie maja.
local SPIN_SHEETS = {
  star = true, shard = true, snow = true, spark = true,
  square = true, flame = true, bubble = true
}
local SPIN_FRAMES = 24
local SPIN_COLS = 6
local FRAME_SIZE = 64

-- Tekstury-animacje: arkusz klatek pokazywanych po kolei przez zycie czastki (pierwsza przy
-- narodzinach, ostatnia tuz przed koncem). frames - liczba klatek, cols - kolumny siatki,
-- cell - bok komorki w px. tornado_grow: client/make-tornado-sheet.py (efekt 969 od tylu).
local ANIM_SHEETS = {
  tornado_grow = {frames = 14, cols = 7, cell = 160},
}

-- kierunki chodzenia -> wektor w kratkach (Otc::Direction)
local DIR_VECTOR = {
  [0] = { 0, -1}, -- North
  [1] = { 1,  0}, -- East
  [2] = { 0,  1}, -- South
  [3] = {-1,  0}, -- West
  [4] = { 1, -1}, -- NorthEast
  [5] = { 1,  1}, -- SouthEast
  [6] = {-1,  1}, -- SouthWest
  [7] = {-1, -1}, -- NorthWest
}

-- Kroki na ukos trwaja trzy razy dluzej od prostych (Creature::getStepDuration),
-- ale rysowanie przesuwa postac w tempie zwyklego kroku.
local DIAGONAL_DIR = {[4] = true, [5] = true, [6] = true, [7] = true}
local DIAGONAL_FACTOR = 3

local layer = nil
local pool, poolSize = {}, 0
local instances = {}
local nextInstanceId = 1
local aliveParticles = 0
local updateEvent = nil
local lastUpdate = 0

-- przeliczenie mapy, odswiezane raz na klatke
local transform = {
  valid = false, tsX = 32, tsY = 32, scale = 1,
  originX = 0, originY = 0, tileX = 0, tileY = 0, tileZ = 0,
  left = 0, top = 0, right = 0, bottom = 0,
  -- prostokat warstwy: obrazki czastek liczymy wzgledem jego lewego gornego rogu
  layerX = 0, layerY = 0, layerW = 0, layerH = 0, layerStamp = 0
}

-- jeden wspolny prostokat do setRect - nie zasmiecamy GC tabelami co klatke
local scratchRect = {x = 0, y = 0, width = 0, height = 0}
local scratchClip = {x = 0, y = 0, width = 0, height = 0}
local scratchPoint = {x = 0, y = 0}

local function clamp(value, min, max)
  if value < min then return min end
  if value > max then return max end
  return value
end

local function between(min, max)
  if max <= min then return min end
  return min + math.random() * (max - min)
end

--- '#rrggbb' -> 3 skladowe 0..255
local function parseColor(text)
  if type(text) ~= 'string' then return 255, 255, 255 end
  local hex = text:gsub('#', '')
  if #hex < 6 then return 255, 255, 255 end
  return tonumber(hex:sub(1, 2), 16) or 255,
         tonumber(hex:sub(3, 4), 16) or 255,
         tonumber(hex:sub(5, 6), 16) or 255
end

local function colorString(r, g, b)
  return string.format('#%02x%02x%02x', clamp(math.floor(r), 0, 255),
                       clamp(math.floor(g), 0, 255), clamp(math.floor(b), 0, 255))
end

-- ------------------------------------------------------------------
-- definicje efektow
-- ------------------------------------------------------------------

-- Wartosci domyslne emitera. Definicja efektu podaje tylko to, co zmienia,
-- reszte dokladamy tutaj - dzieki temu recznie pisany efekt ma trzy linijki.
local EMITTER_DEFAULTS = {
  name = 'emitter',
  enabled = true,
  texture = 'dot',
  follow = true,          -- czastki ida za kotwica (odznaczone: zostaja tam, gdzie powstaly)
  delay = 0,              -- ms do pierwszej czastki
  duration = 600,         -- ms emisji, 0 = bez konca (do stop())
  rate = 60,              -- czastek na sekunde
  burst = 0,              -- ile czastek wyrzucic na starcie
  maxAlive = 120,         -- sufit na ten emiter
  lifeMin = 500,          -- ms zycia czastki
  lifeMax = 900,
  -- miejsce narodzin (px wzgledem srodka kratki kotwicy, y ujemny = do gory)
  offsetX = 0,
  offsetY = -16,
  shape = 'point',        -- point | circle | square | line
  areaW = 32,
  areaH = 32,
  edgeOnly = false,       -- tylko krawedz ksztaltu
  -- ruch
  directionMode = 'fixed', -- fixed | outward | inward
  direction = 0,          -- stopnie, 0 = polnoc, rosnie zgodnie z ruchem wskazowek
  spread = 360,           -- rozrzut kierunku w stopniach
  speedMin = 20,
  speedMax = 50,
  accelX = 0,
  accelY = 0,
  gravity = 0,            -- px/s2, dodatnia ciagnie w dol
  drag = 0,               -- opor, 1/s
  -- wyglad
  sizeMin = 8,
  sizeMax = 14,
  sizeEnd = 1,            -- mnoznik rozmiaru na koniec zycia
  color = '#ffffff',
  colorEnd = '',          -- pusty = bez gradientu
  opacity = 1,
  fadeIn = 0.1,           -- ulamek zycia
  fadeOut = 0.35,
  angleMin = 0,           -- obrot startowy w stopniach
  angleMax = 0,
  spinMin = 0,            -- obrot w stopniach na sekunde
  spinMax = 0,
  smooth = true,
}

ParticleEngine.EMITTER_DEFAULTS = EMITTER_DEFAULTS

--- Pelna sciezka tekstury. W definicji wystarczy 'spark', ale wlasny plik
--- (np. '/images/game/castbar/cast_ring') tez przejdzie.
function ParticleEngine.texturePath(texture)
  if not texture or texture == '' then return TEXTURE_DIR .. 'dot' end
  if texture:sub(1, 1) == '/' then return texture end
  return TEXTURE_DIR .. texture
end

--- Uzupelnia emiter o wartosci domyslne i przelicza to, co da sie policzyc raz
--- (sciezka tekstury, gradient koloru). Wolane przy kazdym uruchomieniu efektu,
--- wiec edytor moze grzebac w definicji w trakcie grania.
local function compileEmitter(source)
  local em = {}
  for key, value in pairs(EMITTER_DEFAULTS) do
    local given = source[key]
    if given == nil then
      em[key] = value
    else
      em[key] = given
    end
  end

  -- Obrot rysujemy klatkami z arkusza. Emiter, ktory nie krec i nie ustawia kata
  -- startowego, zostaje przy zwyklej teksturze.
  em.spins = (em.angleMin ~= 0 or em.angleMax ~= 0 or em.spinMin ~= 0 or em.spinMax ~= 0)
  if em.spins and SPIN_SHEETS[em.texture] then
    em.texturePath = ParticleEngine.texturePath(em.texture .. '_spin')
    em.spinFrames = SPIN_FRAMES
  else
    em.texturePath = ParticleEngine.texturePath(em.texture)
    em.spinFrames = nil
  end
  em.animSheet = ANIM_SHEETS[em.texture]
  if em.animSheet then
    em.texturePath = ParticleEngine.texturePath(em.texture)
    em.spinFrames = nil
  end
  em.lifeMin = math.max(16, em.lifeMin)
  em.lifeMax = math.max(em.lifeMin, em.lifeMax)
  em.sizeMax = math.max(em.sizeMin, em.sizeMax)
  em.speedMax = math.max(em.speedMin, em.speedMax)

  -- gradient koloru: tablica gotowych napisow, zeby nie skladac ich co klatke
  local r1, g1, b1 = parseColor(em.color)
  em.colorStart = colorString(r1, g1, b1)
  if em.colorEnd and em.colorEnd ~= '' and em.colorEnd ~= em.color then
    local r2, g2, b2 = parseColor(em.colorEnd)
    em.gradient = {}
    for step = 0, COLOR_STEPS do
      local t = step / COLOR_STEPS
      em.gradient[step] = colorString(r1 + (r2 - r1) * t, g1 + (g2 - g1) * t, b1 + (b2 - b1) * t)
    end
  else
    em.gradient = nil
  end
  return em
end

--- Definicja efektu -> postac gotowa do symulacji.
function ParticleEngine.compile(def)
  local compiled = {
    name = def.name or 'effect',
    loop = def.loop or false,
    -- Co ile ms zaczyna sie nowy przebieg petli. 0 = dopiero wtedy, gdy zgasnie
    -- ostatnia czastka poprzedniego przebiegu - dzieki temu petla z krotkiego
    -- wybuchu jest rowna, zamiast nakladac na siebie fale w losowych fazach.
    interval = def.interval or 0,
    emitters = {}
  }
  for _, source in ipairs(def.emitters or {}) do
    if source.enabled ~= false then
      table.insert(compiled.emitters, compileEmitter(source))
    end
  end
  return compiled
end

-- ------------------------------------------------------------------
-- pula widgetow
-- ------------------------------------------------------------------

local function acquireWidget()
  if poolSize > 0 then
    local widget = pool[poolSize]
    pool[poolSize] = nil
    poolSize = poolSize - 1
    if widget and not widget:isDestroyed() then
      return widget
    end
  end
  if not layer or layer:isDestroyed() then return nil end
  return g_ui.createWidget('Particle', layer)
end

--- Widget "znika" przez opacity 0, a nie setVisible: setVisible rusza layout
--- rodzica (updateParentLayout) i znow dokłada zdarzenia do kolejki. Rodzic i tak
--- pomija dzieci ponizej progu przezroczystosci (UIWidget::drawChildren).
local function releaseWidget(widget)
  if not widget or widget:isDestroyed() then return end
  if widget.particleAlpha ~= 0 then
    widget:setOpacity(0)
    widget.particleAlpha = 0
  end
  poolSize = poolSize + 1
  pool[poolSize] = widget
end

--- Prostokat widgetu ustawiamy raz - jest rowny calej warstwie, a czastke
--- przesuwa setImageRect. Zmienia sie tylko przy zmianie rozmiaru okna.
local function ensureWidgetRect(widget)
  if widget.particleStamp == transform.layerStamp then return end
  scratchRect.x, scratchRect.y = transform.layerX, transform.layerY
  scratchRect.width, scratchRect.height = transform.layerW, transform.layerH
  widget:setRect(scratchRect)
  widget.particleStamp = transform.layerStamp
end

-- ------------------------------------------------------------------
-- przeliczenie kratka -> ekran
-- ------------------------------------------------------------------

--- Ile pikseli ekranu ma jedna kratka. Liczone tak samo jak w game_lootlabels
--- i game_castbar: UIMap wpasowuje mape w swoj prostokat bez 1 px ramki.
local function tileScreenSize(mapPanel)
  local dimension = mapPanel:getVisibleDimension()
  local rect = mapPanel:getPaddingRect()
  local tsX = (rect.width - 2) / math.max(1, dimension.width)
  local tsY = (rect.height - 2) / math.max(1, dimension.height)
  if mapPanel:isKeepAspectRatioEnabled() then
    local ts = math.min(tsX, tsY)
    tsX, tsY = ts, ts
  end
  return tsX, tsY, rect
end

local function refreshTransform()
  transform.valid = false
  if not modules.game_interface then return false end
  local mapPanel = modules.game_interface.getMapPanel()
  if not mapPanel or mapPanel:isDestroyed() then return false end

  local tsX, tsY, rect = tileScreenSize(mapPanel)
  if tsX < 1 or tsY < 1 then return false end

  -- Pytamy o srodek mapy: getPosition daje kratke pod tym punktem, a
  -- getPositionOffset - ile pikseli bufora od jej lewego gornego rogu.
  scratchPoint.x = math.floor(rect.x + rect.width / 2)
  scratchPoint.y = math.floor(rect.y + rect.height / 2)
  local pos = mapPanel:getPosition(scratchPoint)
  if not pos or not pos.x or pos.x >= 65535 then return false end
  local offset = mapPanel:getPositionOffset(scratchPoint)
  if not offset then return false end

  transform.tsX, transform.tsY = tsX, tsY
  transform.scale = tsX / SPRITE_SIZE
  transform.originX = scratchPoint.x - offset.x * tsX / SPRITE_SIZE
  transform.originY = scratchPoint.y - offset.y * tsY / SPRITE_SIZE
  transform.tileX, transform.tileY, transform.tileZ = pos.x, pos.y, pos.z
  -- Kratka (ulamkowa) lezaca dokladnie pod srodkiem panelu mapy. Tam i tylko tam
  -- rysowany jest stwor, za ktorym chodzi kamera - patrz resolveAnchor.
  transform.fracX = offset.x / SPRITE_SIZE
  transform.fracY = offset.y / SPRITE_SIZE
  local followed = mapPanel:getFollowingCreature()
  transform.followedId = followed and followed:getId() or nil
  transform.left, transform.top = rect.x, rect.y
  transform.right, transform.bottom = rect.x + rect.width, rect.y + rect.height

  -- Prostokat warstwy. Zmienia sie tylko przy zmianie rozmiaru okna; wtedy
  -- podbijamy stempel i widgety przestawia ensureWidgetRect.
  local layerRect = layer:getRect()
  if layerRect.x ~= transform.layerX or layerRect.y ~= transform.layerY
     or layerRect.width ~= transform.layerW or layerRect.height ~= transform.layerH then
    transform.layerX, transform.layerY = layerRect.x, layerRect.y
    transform.layerW, transform.layerH = layerRect.width, layerRect.height
    transform.layerStamp = transform.layerStamp + 1
  end

  transform.valid = true
  return true
end

--- Kratka (ulamkowa) -> piksel ekranu. wx = tileX to lewa krawedz kratki,
--- wiec srodek kratki to wx + 0.5.
local function worldToScreen(wx, wy)
  return transform.originX + (wx - transform.tileX) * transform.tsX,
         transform.originY + (wy - transform.tileY) * transform.tsY
end

--- Czy to ten stwor, za ktorym chodzi kamera (u nas: lokalny gracz).
local function isFollowed(creature)
  if not transform.followedId or not creature.getId then return false end
  return creature:getId() == transform.followedId
end

--- Czy to lokalny gracz w trakcie prewalkingu. Tylko LocalPlayer ma ten stan;
--- pytamy o niego przez g_game, zeby nie zgadywac, jaka klase niesie userdata.
local function isPrewalking(creature)
  if not creature.isLocalPlayer or not creature:isLocalPlayer() then return false end
  local player = g_game and g_game.getLocalPlayer and g_game.getLocalPlayer()
  return player ~= nil and player:isPreWalking()
end

--- Gdzie w kratkach klient rysuje stwora: wx, wy (kratki ulamkowe, srodek kratki) i pietro.
--- nil, gdy stwora juz nie ma albo jest na innym pietrze niz kamera.
local function creatureWorld(creature)
  -- Creature nie ma isDestroyed (to nie widget); zdjety z mapy zglasza isRemoved
  if creature:isRemoved() then return nil end
  local pos = creature:getPrewalkingPosition()
  if not pos or not pos.x or pos.x >= 65535 then return nil end
  if pos.z ~= transform.tileZ then return nil end
  -- Stwor, za ktorym chodzi kamera, jest rysowany ZAWSZE w srodku panelu mapy:
  -- jego wlasne przesuniecie kroku znosi sie z tym samym przesunieciem w kamerze
  -- (MapView::calcFramebufferSource dolicza walkOffset sledzonego stwora, a
  -- Creature::getDrawOffset odejmuje go z powrotem). Nie ma wiec po co liczyc
  -- kroku recznie - i nie ma jak sie rozjechac w polowie kroku, przy potwierdzeniu
  -- kroku przez serwer czy przy zmianie liczby klatek.
  if isFollowed(creature) then
    return transform.tileX + transform.fracX, transform.tileY + transform.fracY, pos.z
  end

  local wx, wy = pos.x + 0.5, pos.y + 0.5
  -- Reszta stworow: postac jest rysowana miedzy kratkami, a kotwica ma siedziec
  -- dokladnie tam, gdzie klient ja rysuje.
  if creature:isWalking() then
    local direction = creature:getWalkDirection()
    local vector = DIR_VECTOR[direction]
    if vector then
      local progress = clamp(creature:getStepProgress() or 1, 0, 1)
      -- getStepProgress dzieli przez czas kroku juz pomnozony przez 3 za ukos,
      -- a rysowanie przesuwa postac w tempie zwyklego kroku (Creature::updateWalk
      -- liczy z getStepDuration(true)). Bez tego kolko wlokloby sie za postacia
      -- przez dwie trzecie kazdego kroku na ukos.
      if DIAGONAL_DIR[direction] then
        progress = clamp(progress * DIAGONAL_FACTOR, 0, 1)
      end
      if isPrewalking(creature) then
        -- Lokalny gracz w prewalkingu (klient rusza postacia, zanim serwer potwierdzi
        -- krok) liczy sie ODWROTNIE: getPrewalkingPosition oddaje kratke, Z KTOREJ
        -- wyszedl, a przesuniecie wypycha go do przodu - LocalPlayer::updateWalkOffset
        -- ma osobny wzor "in the oposite direction". Cofanie jak u reszty stworow
        -- gubilo tu cala kratke i efekt szedl obok postaci przez cale chodzenie.
        wx = wx + vector[1] * progress
        wy = wy + vector[2] * progress
      elseif progress < 1 then
        -- reszta stworow: getPrewalkingPosition oddaje juz kratke docelowa, wiec
        -- cofamy o niedokonczona czesc kroku
        wx = wx - vector[1] * (1 - progress)
        wy = wy - vector[2] * (1 - progress)
      end
    end
  end
  return wx, wy, pos.z
end

--- Koniec lotu (poczatek albo cel): zywy stwor, a gdy go nie ma - kratka z pakietu albo
--- ostatnie miejsce, w ktorym byl widziany (potwor zabity, zanim pocisk dolecial).
--- offset to piksele mapy wzgledem srodka kratki (np. srodek kuli nad glowa postaci).
local function pathEnd(anchor, key)
  local tile = anchor[key]
  local wx, wy = tile.x + 0.5, tile.y + 0.5
  local creature = anchor[key .. 'Creature']
  if creature then
    local cx, cy
    if not creature:isRemoved() then
      cx, cy = creatureWorld(creature)
    end
    if cx then
      anchor[key .. 'LastX'], anchor[key .. 'LastY'] = cx, cy
      wx, wy = cx, cy
    elseif anchor[key .. 'LastX'] then
      wx, wy = anchor[key .. 'LastX'], anchor[key .. 'LastY']
    end
  end
  local offset = anchor[key .. 'Offset']
  if offset then
    wx = wx + (offset.x or 0) / SPRITE_SIZE
    wy = wy + (offset.y or 0) / SPRITE_SIZE
  end
  return wx, wy
end

--- Gdzie w kratkach stoi kotwica efektu: wx, wy (kratki ulamkowe) i pietro.
--- Zwraca nil, gdy kotwicy juz nie ma (stwor zszedl z mapy) albo gdy efekt jest
--- na innym pietrze niz kamera.
local function resolveAnchor(anchor)
  if not anchor then return nil end

  if anchor.creature then
    return creatureWorld(anchor.creature)
  end

  if anchor.from and anchor.to then
    -- lot pocisku: kotwica jedzie z A do B przez travel ms. Konce moga byc przypiete
    -- do stworow (fromCreature / toCreature) - wtedy pocisk wychodzi z idacej postaci
    -- i goni cel, ktory sie rusza.
    local travel = math.max(1, anchor.travel or 500)
    local t = clamp((g_clock.millis() - (anchor.startTime or 0)) / travel, 0, 1)
    if anchor.from.z ~= transform.tileZ then return nil end
    local fx, fy = pathEnd(anchor, 'from')
    local tx, ty = pathEnd(anchor, 'to')
    return fx + (tx - fx) * t, fy + (ty - fy) * t, anchor.from.z
  end

  local pos = anchor.position
  if not pos then return nil end
  if pos.z ~= transform.tileZ then return nil end
  return pos.x + 0.5, pos.y + 0.5, pos.z
end

-- ------------------------------------------------------------------
-- symulacja
-- ------------------------------------------------------------------

local function spawnParticle(instance, state, anchorX, anchorY, anchorZ)
  local em = state.em
  if aliveParticles >= MAX_PARTICLES then return end

  local ox, oy = em.offsetX, em.offsetY
  local shapeX, shapeY = 0, 0

  if em.shape == 'circle' then
    local angle = math.random() * 2 * math.pi
    local radius = em.edgeOnly and 1 or math.sqrt(math.random())
    shapeX = math.cos(angle) * radius * em.areaW * 0.5
    shapeY = math.sin(angle) * radius * em.areaH * 0.5
  elseif em.shape == 'square' then
    if em.edgeOnly then
      local side = math.random(4)
      local t = math.random() * 2 - 1
      if side == 1 then shapeX, shapeY = t, -1
      elseif side == 2 then shapeX, shapeY = t, 1
      elseif side == 3 then shapeX, shapeY = -1, t
      else shapeX, shapeY = 1, t end
    else
      shapeX, shapeY = math.random() * 2 - 1, math.random() * 2 - 1
    end
    shapeX = shapeX * em.areaW * 0.5
    shapeY = shapeY * em.areaH * 0.5
  elseif em.shape == 'line' then
    shapeX = (math.random() * 2 - 1) * em.areaW * 0.5
  end

  ox = ox + shapeX
  oy = oy + shapeY

  -- kierunek lotu
  local angleDeg
  if em.directionMode == 'outward' or em.directionMode == 'inward' then
    if shapeX == 0 and shapeY == 0 then
      angleDeg = math.random() * 360
    else
      -- atan2(x, -y): 0 stopni to polnoc, rosnie zgodnie z ruchem wskazowek
      angleDeg = math.deg(math.atan2(shapeX, -shapeY))
    end
    if em.directionMode == 'inward' then angleDeg = angleDeg + 180 end
    angleDeg = angleDeg + (math.random() * 2 - 1) * em.spread * 0.5
  else
    angleDeg = em.direction + (math.random() * 2 - 1) * em.spread * 0.5
  end

  local rad = math.rad(angleDeg)
  local speed = between(em.speedMin, em.speedMax)
  local size = between(em.sizeMin, em.sizeMax)

  local particle = {
    x = ox,
    y = oy,
    vx = math.sin(rad) * speed,
    vy = -math.cos(rad) * speed,
    age = 0,
    life = between(em.lifeMin, em.lifeMax) / 1000,
    size = size,
    sizeEnd = size * em.sizeEnd,
    angle = between(em.angleMin, em.angleMax),
    spin = between(em.spinMin, em.spinMax),
    state = state,
    colorStep = -1,
  }

  if not em.follow then
    -- czastka zostaje tam, gdzie powstala - zapamietujemy kratke, nie ekran.
    -- Pietro tez: po wejsciu na schody czastki z dolu nie maja sie rysowac.
    particle.baseX, particle.baseY, particle.baseZ = anchorX, anchorY, anchorZ
  end

  local widget = acquireWidget()
  if not widget then return end
  if widget.particleTexture ~= em.texturePath then
    widget:setImageSource(em.texturePath)
    widget.particleTexture = em.texturePath
  end
  if widget.particleSmooth ~= em.smooth then
    widget:setImageSmooth(em.smooth)
    widget.particleSmooth = em.smooth
  end
  if not em.gradient and widget.particleColor ~= em.colorStart then
    widget:setImageColor(em.colorStart)
    widget.particleColor = em.colorStart
  end
  -- Widget z puli moze nosic wyciecie po poprzedniej czastce. Pusty prostokat
  -- znaczy "cala tekstura" (UIWidget::drawImage sprawdza isValid).
  if not em.spinFrames and not em.animSheet and widget.particleFrame ~= nil then
    scratchClip.x, scratchClip.y = 0, 0
    scratchClip.width, scratchClip.height = 0, 0
    widget:setImageClip(scratchClip)
    widget.particleFrame = nil
  end
  particle.widget = widget
  particle.frame = -1

  local particles = instance.particles
  particles[#particles + 1] = particle
  state.alive = state.alive + 1
  aliveParticles = aliveParticles + 1
end

local function killParticle(instance, index)
  local particles = instance.particles
  local particle = particles[index]
  if not particle then return end
  releaseWidget(particle.widget)
  particle.widget = nil
  particle.state.alive = particle.state.alive - 1
  aliveParticles = aliveParticles - 1
  -- usuwanie przez podmiane z ostatnim: kolejnosc czastek nic nie znaczy
  local last = #particles
  particles[index] = particles[last]
  particles[last] = nil
end

local function updateEmitterState(instance, state, dt, anchorX, anchorY, anchorZ)
  local em = state.em
  state.time = state.time + dt * 1000
  if state.time < em.delay then return false end

  local elapsed = state.time - em.delay
  local running = (em.duration <= 0) or (elapsed <= em.duration)
  if instance.stopping then running = false end
  if not running then return false end

  if not state.bursted then
    state.bursted = true
    for _ = 1, em.burst do
      if state.alive >= em.maxAlive then break end
      spawnParticle(instance, state, anchorX, anchorY, anchorZ)
    end
  end

  if em.rate > 0 then
    state.accumulator = state.accumulator + em.rate * dt
    local count = math.floor(state.accumulator)
    if count > 0 then
      state.accumulator = state.accumulator - count
      for _ = 1, count do
        if state.alive >= em.maxAlive then break end
        spawnParticle(instance, state, anchorX, anchorY, anchorZ)
      end
    end
  end
  return true
end

--- Czy kotwica przepadla na dobre (a nie tylko zeszla z ekranu). Petla na
--- zabitym stworze inaczej wisialaby do konca sesji.
local function anchorLost(anchor)
  return anchor ~= nil and anchor.creature ~= nil and anchor.creature:isRemoved()
end

--- Jedna klatka jednego efektu. Zwraca false, gdy efekt sie skonczyl.
local function updateInstance(instance, dt)
  if anchorLost(instance.anchor) then
    instance.stopping = true
    instance.loop = false
  end

  local anchorX, anchorY, anchorZ = resolveAnchor(instance.anchor)
  local visible = anchorX ~= nil

  -- Bezpiecznik na petle puszczone gdzies na mapie i zapomniane: efekt, ktorego
  -- nikt nie widzi od minuty, konczy sie sam.
  if visible then
    instance.hiddenFor = 0
  else
    instance.hiddenFor = (instance.hiddenFor or 0) + dt
    if instance.hiddenFor > HIDDEN_TIMEOUT then
      instance.stopping = true
      instance.loop = false
    end
  end

  local emitting = false
  if visible then
    for _, state in ipairs(instance.states) do
      if updateEmitterState(instance, state, dt, anchorX, anchorY, anchorZ) then
        emitting = true
      end
    end
  elseif not instance.stopping then
    -- kotwica poza widokiem: czas leci dalej, zeby efekt nie wisial w nieskonczonosc
    for _, state in ipairs(instance.states) do
      state.time = state.time + dt * 1000
      local em = state.em
      if em.duration <= 0 or state.time - em.delay <= em.duration then
        emitting = true
      end
    end
  end

  local screenX, screenY = 0, 0
  if visible then
    screenX, screenY = worldToScreen(anchorX, anchorY)
  end

  local scale = transform.scale
  local particles = instance.particles
  local index = 1
  while index <= #particles do
    local particle = particles[index]
    particle.age = particle.age + dt
    if particle.age >= particle.life then
      killParticle(instance, index)
    else
      local em = particle.state.em
      local t = particle.age / particle.life

      -- ruch
      particle.vx = particle.vx + em.accelX * dt
      particle.vy = particle.vy + (em.accelY + em.gravity) * dt
      if em.drag > 0 then
        local factor = 1 - em.drag * dt
        if factor < 0 then factor = 0 end
        particle.vx = particle.vx * factor
        particle.vy = particle.vy * factor
      end
      particle.x = particle.x + particle.vx * dt
      particle.y = particle.y + particle.vy * dt

      local widget = particle.widget
      if widget and not widget:isDestroyed() then
        local baseX, baseY = screenX, screenY
        local drawable = visible
        if particle.baseX then
          baseX, baseY = worldToScreen(particle.baseX, particle.baseY)
          drawable = particle.baseZ == transform.tileZ
        end

        local size = (particle.size + (particle.sizeEnd - particle.size) * t) * scale
        if size < 1 then size = 1 end
        local half = size * 0.5
        local px = baseX + particle.x * scale
        local py = baseY + particle.y * scale

        if not drawable
           or px + half < transform.left or px - half > transform.right
           or py + half < transform.top or py - half > transform.bottom then
          if widget.particleAlpha ~= 0 then
            widget:setOpacity(0)
            widget.particleAlpha = 0
          end
        else
          -- przezroczystosc: wejscie, wyjscie i staly poziom z emitera
          local alpha = em.opacity
          if em.fadeIn > 0 and t < em.fadeIn then
            alpha = alpha * (t / em.fadeIn)
          end
          if em.fadeOut > 0 and t > 1 - em.fadeOut then
            alpha = alpha * ((1 - t) / em.fadeOut)
          end
          alpha = clamp(alpha, 0, 1)

          ensureWidgetRect(widget)
          scratchRect.x = math.floor(px - half) - transform.layerX
          scratchRect.y = math.floor(py - half) - transform.layerY
          scratchRect.width = math.max(1, math.floor(size))
          scratchRect.height = scratchRect.width
          widget:setImageRect(scratchRect)
          widget:setOpacity(alpha)
          widget.particleAlpha = alpha

          if em.gradient then
            local step = math.floor(t * COLOR_STEPS)
            if step ~= particle.colorStep then
              particle.colorStep = step
              local color = em.gradient[step] or em.colorStart
              widget:setImageColor(color)
              widget.particleColor = color
            end
          end

          -- obrot: klatka z arkusza, podmieniana tylko gdy sie zmieni
          if em.spinFrames then
            local angle = particle.angle + particle.spin * particle.age
            local frame = math.floor((angle % 360) / 360 * em.spinFrames) % em.spinFrames
            if frame ~= particle.frame or widget.particleFrame ~= frame then
              particle.frame = frame
              widget.particleFrame = frame
              scratchClip.x = (frame % SPIN_COLS) * FRAME_SIZE
              scratchClip.y = math.floor(frame / SPIN_COLS) * FRAME_SIZE
              scratchClip.width, scratchClip.height = FRAME_SIZE, FRAME_SIZE
              widget:setImageClip(scratchClip)
            end
          elseif em.animSheet then
            -- animacja: klatka wg wieku czastki. Numer w widgecie przesuniety o 1000, zeby
            -- nie pomylil sie z klatka obrotu po poprzedniej czastce z puli.
            local sheet = em.animSheet
            local frame = math.floor(t * sheet.frames)
            if frame >= sheet.frames then frame = sheet.frames - 1 end
            if frame ~= particle.frame or widget.particleFrame ~= 1000 + frame then
              particle.frame = frame
              widget.particleFrame = 1000 + frame
              scratchClip.x = (frame % sheet.cols) * sheet.cell
              scratchClip.y = math.floor(frame / sheet.cols) * sheet.cell
              scratchClip.width, scratchClip.height = sheet.cell, sheet.cell
              widget:setImageClip(scratchClip)
            end
          end
        end
      end
      index = index + 1
    end
  end

  instance.cycle = (instance.cycle or 0) + dt * 1000

  -- Petla: nowy przebieg dopiero, gdy emitery skoncza i minie zadany odstep.
  -- Przy odstepie 0 czekamy na zgasniecie ostatniej czastki - inaczej fala
  -- 550 ms startowalaby co 120 ms i widac byloby pięć kolek naraz, kazde w
  -- innej fazie (stad "aura pojawia sie roznie").
  local interval = instance.interval or 0
  local cycleDone = (interval > 0 and instance.cycle >= interval) or
                    (interval <= 0 and #particles == 0)
  if instance.loop and not instance.stopping then
    -- Petla zyje az do stop(): nowy przebieg zaczyna sie, gdy emitery skoncza
    -- i minie odstep. Przy odstepie 0 czekamy na zgasniecie ostatniej czastki -
    -- inaczej fala 550 ms startowalaby co 120 ms i widac byloby piec kolek
    -- naraz, kazde w innej fazie (stad "aura pojawia sie roznie").
    if not emitting and cycleDone then
      for _, state in ipairs(instance.states) do
        state.time = 0
        state.accumulator = 0
        state.bursted = false
      end
      instance.cycle = 0
    end
    return true
  end

  return emitting or #particles > 0
end

local function update()
  local now = g_clock.millis()
  local dt = (now - lastUpdate) / 1000
  lastUpdate = now
  if dt <= 0 then return end
  if dt > MAX_DELTA then dt = MAX_DELTA end

  if not refreshTransform() then
    return
  end

  local index = 1
  while index <= #instances do
    local instance = instances[index]
    local alive = updateInstance(instance, dt)
    if alive then
      index = index + 1
    else
      for i = #instance.particles, 1, -1 do
        killParticle(instance, i)
      end
      if instance.onFinish then instance.onFinish(instance.id) end
      table.remove(instances, index)
    end
  end

  -- bez efektow nie ma po co budzic sie 60 razy na sekunde
  if #instances == 0 and updateEvent then
    removeEvent(updateEvent)
    updateEvent = nil
  end
end

local function ensureUpdating()
  if updateEvent then return end
  lastUpdate = g_clock.millis()
  updateEvent = cycleEvent(update, UPDATE_MS)
end

-- ------------------------------------------------------------------
-- API
-- ------------------------------------------------------------------

--- Uruchamia efekt.
---   def    - definicja efektu (tabela) albo nazwa z biblioteki
---   anchor - {position = {x,y,z}} | {creature = <Creature>} | {creatureId = <id>}
---            | {from = pos, to = pos, travel = ms}
---              (opcjonalnie fromCreatureId / toCreatureId i fromOffset / toOffset = {x, y} w px mapy)
---   opts   - {loop = bool, duration = ms, onFinish = function}
--- Zwraca id efektu (do ParticleEngine.stop) albo nil.
function ParticleEngine.play(def, anchor, opts)
  opts = opts or {}
  if type(def) == 'string' then
    def = ParticleEffects and ParticleEffects.get(def)
  end
  if type(def) ~= 'table' then
    g_logger.warning('[particles] play: brak definicji efektu')
    return nil
  end
  -- Warstwa powstaje przy wejsciu do gry, ale modul umie byc przeladowany w
  -- trakcie sesji (wtedy onGameStart juz nie przyjdzie) - probujemy jeszcze raz.
  if not layer or layer:isDestroyed() then
    ParticleEngine.create()
  end
  if not layer or layer:isDestroyed() then
    g_logger.warning('[particles] play: nie ma warstwy czastek (panel mapy?)')
    return nil
  end

  local compiled = ParticleEngine.compile(def)
  if #compiled.emitters == 0 then
    g_logger.warning('[particles] play: efekt nie ma ani jednego wlaczonego emitera')
    return nil
  end

  anchor = anchor or {}
  if anchor.creatureId and not anchor.creature then
    anchor.creature = g_map.getCreatureById(anchor.creatureId)
    if not anchor.creature then return nil end
  end
  if anchor.from and not anchor.startTime then
    anchor.startTime = g_clock.millis()
  end
  -- konce lotu przypiete do stworow; gdy stwora nie znamy, zostaje kratka z pakietu
  if anchor.from and anchor.to then
    if anchor.fromCreatureId and not anchor.fromCreature then
      anchor.fromCreature = g_map.getCreatureById(anchor.fromCreatureId)
    end
    if anchor.toCreatureId and not anchor.toCreature then
      anchor.toCreature = g_map.getCreatureById(anchor.toCreatureId)
    end
  end

  local instance = {
    id = nextInstanceId,
    name = compiled.name,
    anchor = anchor,
    loop = opts.loop or compiled.loop,
    states = {},
    particles = {},
    stopping = false,
    interval = opts.interval or compiled.interval,
    cycle = 0,
    onFinish = opts.onFinish,
  }
  nextInstanceId = nextInstanceId + 1

  for _, em in ipairs(compiled.emitters) do
    if opts.duration then em.duration = opts.duration end
    table.insert(instance.states, {
      em = em, time = 0, accumulator = 0, alive = 0, bursted = false
    })
  end

  table.insert(instances, instance)
  ensureUpdating()
  return instance.id
end

--- Zatrzymuje emisje. Zywe czastki dogasaja, chyba ze hard = true.
function ParticleEngine.stop(id, hard)
  for index = #instances, 1, -1 do
    local instance = instances[index]
    if instance.id == id then
      instance.stopping = true
      instance.loop = false
      if hard then
        for i = #instance.particles, 1, -1 do
          killParticle(instance, i)
        end
        table.remove(instances, index)
      end
      return true
    end
  end
  return false
end

function ParticleEngine.stopAll(hard)
  for index = #instances, 1, -1 do
    local instance = instances[index]
    instance.stopping = true
    instance.loop = false
    if hard then
      for i = #instance.particles, 1, -1 do
        killParticle(instance, i)
      end
      table.remove(instances, index)
    end
  end
end

function ParticleEngine.isPlaying(id)
  for _, instance in ipairs(instances) do
    if instance.id == id then return true end
  end
  return false
end

--- Liczniki dla edytora i debugowania.
function ParticleEngine.getStats()
  return {
    effects = #instances,
    particles = aliveParticles,
    pooled = poolSize,
    maxParticles = MAX_PARTICLES,
  }
end

function ParticleEngine.getLayer()
  return layer
end

--- Warstwa czastek. Celowo NIE jest dzieckiem panelu mapy.
---
--- UIMap przy starcie gry nie ma zadnych dzieci, wiec nie ma tez layoutu.
--- Pierwsze dziecko mu go zaklada, a wtedy kazda zmiana geometrii mapy zaczyna
--- budzic layout - a ta zmienia sie w kolko, bo game_interface.updateSize()
--- wisi na onGeometryChange panelu mapy i sam przestawia jego marginesy.
--- Warstwa wisi wiec w gameRootPanel (ten layout i tak juz jest) i tylko
--- przykleja sie kotwicami do krawedzi mapy.
function ParticleEngine.create()
  if layer and not layer:isDestroyed() then return end
  if not modules.game_interface then return end
  local root = modules.game_interface.getRootPanel()
  local mapPanel = modules.game_interface.getMapPanel()
  if not root or not mapPanel then return end
  layer = g_ui.createWidget('ParticleLayer', root)
  layer:addAnchor(AnchorLeft, 'gameMapPanel', AnchorLeft)
  layer:addAnchor(AnchorRight, 'gameMapPanel', AnchorRight)
  layer:addAnchor(AnchorTop, 'gameMapPanel', AnchorTop)
  layer:addAnchor(AnchorBottom, 'gameMapPanel', AnchorBottom)
  lastUpdate = g_clock.millis()
end

function ParticleEngine.destroy()
  if updateEvent then
    removeEvent(updateEvent)
    updateEvent = nil
  end
  instances = {}
  aliveParticles = 0
  pool, poolSize = {}, 0
  if layer and not layer:isDestroyed() then
    layer:destroy()
  end
  layer = nil
end
