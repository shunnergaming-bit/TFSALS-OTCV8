Icons = {}
Icons[PlayerStates.Poison] = { tooltip = tr('You are poisoned'), path = '/images/game/states/poisoned', id = 'condition_poisoned' }
Icons[PlayerStates.Burn] = { tooltip = tr('You are burning'), path = '/images/game/states/burning', id = 'condition_burning' }
Icons[PlayerStates.Energy] = { tooltip = tr('You are electrified'), path = '/images/game/states/electrified', id = 'condition_electrified' }
Icons[PlayerStates.Drunk] = { tooltip = tr('You are drunk'), path = '/images/game/states/drunk', id = 'condition_drunk' }
Icons[PlayerStates.ManaShield] = { tooltip = tr('You are protected by a magic shield'), path = '/images/game/states/magic_shield', id = 'condition_magic_shield' }
Icons[PlayerStates.Paralyze] = { tooltip = tr('You are paralysed'), path = '/images/game/states/slowed', id = 'condition_slowed' }
Icons[PlayerStates.Haste] = { tooltip = tr('You are hasted'), path = '/images/game/states/haste', id = 'condition_haste' }
Icons[PlayerStates.Swords] = { tooltip = tr('You may not logout during a fight'), path = '/images/game/states/logout_block', id = 'condition_logout_block' }
Icons[PlayerStates.Drowning] = { tooltip = tr('You are drowning'), path = '/images/game/states/drowning', id = 'condition_drowning' }
Icons[PlayerStates.Freezing] = { tooltip = tr('You are freezing'), path = '/images/game/states/freezing', id = 'condition_freezing' }
Icons[PlayerStates.Dazzled] = { tooltip = tr('You are dazzled'), path = '/images/game/states/dazzled', id = 'condition_dazzled' }
Icons[PlayerStates.Cursed] = { tooltip = tr('You are cursed'), path = '/images/game/states/cursed', id = 'condition_cursed' }
Icons[PlayerStates.PartyBuff] = { tooltip = tr('You are strengthened'), path = '/images/game/states/strengthened', id = 'condition_strengthened' }
Icons[PlayerStates.PzBlock] = { tooltip = tr('You may not logout or enter a protection zone'), path = '/images/game/states/protection_zone_block', id = 'condition_protection_zone_block' }
Icons[PlayerStates.Pz] = { tooltip = tr('You are within a protection zone'), path = '/images/game/states/protection_zone', id = 'condition_protection_zone' }
Icons[PlayerStates.Bleeding] = { tooltip = tr('You are bleeding'), path = '/images/game/states/bleeding', id = 'condition_bleeding' }
Icons[PlayerStates.Hungry] = { tooltip = tr('You are hungry'), path = '/images/game/states/hungry', id = 'condition_hungry' }

healthInfoWindow = nil
healthBar = nil
manaBar = nil
experienceBar = nil
soulLabel = nil
capLabel = nil
healthTooltip = 'Your character health is %d out of %d.'
manaTooltip = 'Your character mana is %d out of %d.'
experienceTooltip = 'You have %d%% to advance to level %d.'

overlay = nil
healthCircleFront = nil
manaCircleFront = nil
healthCircle = nil
manaCircle = nil
topHealthBar = nil
topManaBar = nil
healthOrb = nil
manaOrb = nil
-- Pasek doswiadczenia z kolkiem poziomu pod paskami akcji (widok rozszerzony).
experienceHud = nil

-- Energy shield (opcode 64, serwer wysyla "biezacy|maksymalny"). Bufor nad zyciem
-- w stylu PoE: biala warstwa lezy NA wskazniku hp - na kuli i na pierscieniu rosnie
-- od dolu, na pasku idzie od lewej krawedzi.
ENERGY_SHIELD_OPCODE = 64
healthCircleShield = nil
topHealthShield = nil
topHealthLabel = nil
energyShield = 0
maxEnergyShield = 0
lastHealth = 0
lastMaxHealth = 0
lastMana = 0
lastMaxMana = 0

-- Kule HP/many (styl StatOrb w data/styles/35-orbs.otui). Grafika ma 128x128,
-- srodek kuli wypada na 64,64, a promien plynu to 59 px - poziom ustawiamy przez
-- image-clip/image-rect, wiec te liczby musza pasowac do PNG z client/make-orbs.py.
ORB_SIZE = 128
ORB_CENTER = 64
ORB_RADIUS = 59
ORB_MARGIN = 6

-- Animacja cieczy w kulach. Jeden cycleEvent obsluguje wszystkie warstwy i banki;
-- kazda warstwa dostaje wlasne przesuniecie fazy, zeby hp, mana i tarcza nie
-- falowaly zgodnie. Wszystko liczy sie na istniejacych PNG - bez przebudowy exe.
-- 40 ms zamiast 60: klatka animacji cieczy wypada wtedy co DOKLADNIE dwa ticki
-- (ORB_FPS * 0.04 = 0.5), wiec nie ma zacinania od gubionych/podwojonych klatek.
ORB_ANIM_INTERVAL = 40      -- ms miedzy klatkami
ORB_SURFACE_SPEED = 34      -- px na sekunde, jak szybko fala plynie wzdluz krawedzi
-- Sam plyn tez zyje: PNG cieczy to pionowy pas klatek 128x128 (client/make-orbs.py,
-- stala FRAMES). Klatke wybieramy przesuwajac zrodlowy clip w dol o wielokrotnosc
-- ORB_SIZE - liczby musza sie zgadzac z generatorem.
ORB_FRAMES = 32
ORB_FPS = 12.5
ORB_SURFACE_TILE = 128      -- szerokosc okna wycinanego z tekstury fali (ma 256 = 2 okresy)
-- Ile sekund zajmuje dojscie do nowej wartosci. Serwer przysyla stan skokowo (raz na
-- tick), wiec bez tego ciecz przeskakiwalaby o cala porcje naraz. 0.9 s jest dobrane
-- tak, zeby przy sekundowych aktualizacjach ciecz plynela bez przystankow - przy
-- ladowaniu 100/s liczba idzie w gore mniej wiecej po jednym.
ORB_FILL_TIME = 0.9

-- === Liczniki hp / many / energy shielda =================================
-- Wartosc zmienia sie NATYCHMIAST (serwer juz ja ma), ale liczba na ekranie
-- dochodzi do niej stopniowo, w takcie animacji cieczy. Krok bierzemy z ciagu
-- ladnych jednostek - najmniejszej takiej, zeby licznik zdazyl dojsc w
-- ORB_FILL_TIME. Dzieki temu maly regen idzie po jednym, a duzy skacze rownymi
-- porcjami (4 000 -> 4 500 -> 5 000) zamiast sypac przypadkowymi liczbami.
-- Przy takcie 40 ms i ORB_FILL_TIME 0.9 s miesci sie 22 kroki, wiec:
--   +5 -> po 1, +100 -> po 5, +1000 -> po 50, +10000 -> po 500.
local COUNTER_UNITS = { 1, 2, 5, 10, 25, 50, 100, 250, 500,
                        1000, 2500, 5000, 10000, 25000, 50000, 100000 }
local counters = {}

local function counterPickUnit(diff)
  local maxSteps = math.max(math.floor(ORB_FILL_TIME * 1000 / ORB_ANIM_INTERVAL), 1)
  for _, unit in ipairs(COUNTER_UNITS) do
    if diff <= unit * maxSteps then return unit end
  end
  -- przyrost wiekszy niz najwieksza jednostka z listy - dzielimy na rowno
  return math.ceil(diff / maxSteps)
end

-- Ustawia nowy cel licznika. Zwraca true, gdy wyswietlana liczba zmienila sie
-- juz teraz (pierwsza wartosc albo ubytek).
local function counterSet(id, value)
  value = math.max(math.floor(value or 0), 0)

  local c = counters[id]
  if not c then
    counters[id] = { shown = value, target = value, unit = 1, stepTime = 0, acc = 0 }
    return true
  end

  c.target = value
  -- Ubytek pokazujemy od razu: obrazenia maja byc widoczne natychmiast, a nie
  -- "splywac" - opozniony spadek hp w walce to mylaca informacja.
  if value <= c.shown then
    local changed = c.shown ~= value
    c.shown = value
    c.acc = 0
    return changed
  end

  local diff = value - c.shown
  c.unit = counterPickUnit(diff)
  c.stepTime = ORB_FILL_TIME / math.max(math.ceil(diff / c.unit), 1)
  c.acc = 0
  return false
end

-- Przesuwa licznik o cale jednostki. Wolane co klatke z onOrbAnimTick.
local function counterAdvance(c, dt)
  if not c or c.stepTime <= 0 or c.shown >= c.target then return false end

  c.acc = c.acc + dt
  local moved = false
  while c.acc >= c.stepTime and c.shown < c.target do
    c.acc = c.acc - c.stepTime
    c.shown = math.min(c.target, c.shown + c.unit)
    moved = true
  end
  return moved
end

local function counterShown(id, fallback)
  local c = counters[id]
  if not c then return fallback or 0 end
  return c.shown
end

-- Po wylogowaniu liczniki musza zniknac, inaczej po nastepnym wejsciu liczba
-- wspinalaby sie od stanu poprzedniej postaci.
local function resetCounters()
  counters = {}
end

local orbAnimPhase = 0
local orbAnimEvent = nil
-- Warstwy cieczy do przerysowania w kazdej klatce. Trzymamy je w TABLICY, a wpis
-- przypinamy do samego widgetu (fill.orbLayerEntry). Kluczowanie tablicy widgetem
-- nie przechodzi: getChildById potrafi oddac nowe userdata dla tego samego widgetu,
-- wiec przy kazdym wywolaniu powstawalby nowy wpis, a stare - z nieaktualnym
-- procentem - dalej byly przerysowywane i zamalowywaly biezacy stan.
local orbLayers = {}
-- zapowiedz: onOrbAnimTick jest wyzej w pliku niz definicja, a bez tego
-- domkniecie zlapaloby globalny nil zamiast tej funkcji
local drawOrbLayer
local advanceOrbLayer

-- Kule stoja w rogach CZATU, nie przy krawedziach okna. W widoku rozszerzonym mapa
-- wypelnia cale okno i siega pod czat, a kule sa jej dziecmi - bez tego rysowalyby
-- sie pod nim i przy samych brzegach ekranu. Wszystkie trzy liczby (wysokosc bloku
-- z czatem i jego boczne wciecia) daje game_interface, zeby dok questow liczyl je
-- tak samo. W widoku klasycznym wychodzi zero i kule zostaja tam, gdzie byly.
-- Przycisk Q z game_questlog jest dzieckiem kuli, wiec jedzie razem z nia.
function getBottomOverlayOffset()
  local interface = modules.game_interface
  if not interface or not interface.getBottomOverlayOffset then return 0 end
  return interface.getBottomOverlayOffset()
end

function getBottomOverlayInsets()
  local interface = modules.game_interface
  if not interface or not interface.getBottomOverlayInsets then return 0, 0 end
  return interface.getBottomOverlayInsets()
end

-- Margines kuli od danej krawedzi mapy. ORB_MARGIN jest podloga, zeby kula nigdy
-- nie dotykala krawedzi okna, gdy czat siega do samego brzegu.
function getOrbSideMargin(inset)
  return math.max(ORB_MARGIN, inset or 0)
end

-- Srodkowy blok dolu ekranu (widok rozszerzony): kula hp | paski akcji i pasek
-- doswiadczenia | kula many. Gdzie co stoi, liczy game_interface (getBottomHud);
-- nil oznacza widok klasyczny albo mobile, czyli kule w rogach czatu jak dawniej.
function getBottomHud()
  local interface = modules.game_interface
  if not interface or not interface.getBottomHud then return nil end
  return interface.getBottomHud()
end

-- Pasek doswiadczenia widac tylko razem ze srodkowym blokiem. Wysokosc bierze
-- z game_interface, bo o tyle wyzej stoi nad nim pasek cooldownow.
-- isExplicitlyVisible, nie isVisible: to drugie liczy tez ukrytych rodzicow, a caly
-- interfejs gry jest ukryty po wylogowaniu - pasek nie dalby sie wtedy schowac.
function updateExperienceHud(hud)
  if not experienceHud or experienceHud:isDestroyed() then return end
  if hud then
    if experienceHud:getHeight() ~= hud.expHeight then experienceHud:setHeight(hud.expHeight) end
    if not experienceHud:isExplicitlyVisible() then experienceHud:show() end
  elseif experienceHud:isExplicitlyVisible() then
    experienceHud:hide()
  end
end

-- Wolane przy kazdej zmianie geometrii czatu, paskow akcji albo mapy (przeciaganie
-- splittera, dokladanie paneli bocznych, zmiana widoku, zmiana rozmiaru okna).
function updateOrbMargins()
  local hud = getBottomHud()
  updateExperienceHud(hud)

  local bottom, leftInset, rightInset
  if hud and overlay then
    -- Kule sa dziecmi nakladki na mapie, a blok liczony jest w pikselach ekranu.
    local left = overlay:getX()
    local right = left + overlay:getWidth()
    bottom = ORB_MARGIN
    leftInset = hud.healthOrbX - left
    rightInset = right - (hud.manaOrbX + ORB_SIZE)
  else
    bottom = ORB_MARGIN + getBottomOverlayOffset()
    leftInset, rightInset = getBottomOverlayInsets()
  end

  -- setMargin* budzi uklad rodzica nawet wtedy, gdy wartosc sie nie zmienila
  local function apply(orb, side)
    if not orb or orb:isDestroyed() then return end
    if orb:getMarginBottom() ~= bottom then orb:setMarginBottom(bottom) end
    if side == 'left' then
      local margin = getOrbSideMargin(leftInset)
      if orb:getMarginLeft() ~= margin then orb:setMarginLeft(margin) end
    else
      local margin = getOrbSideMargin(rightInset)
      if orb:getMarginRight() ~= margin then orb:setMarginRight(margin) end
    end
  end

  apply(healthOrb, 'left')
  apply(manaOrb, 'right')
end

-- Kula w rogu ekranu gry. Wszystkie warstwy sa phantom, zeby nie blokowaly
-- klikania w mape pod spodem.
function createOrb(id, side, backSource, fillSource)
  local orb = g_ui.createWidget('StatOrb', overlay)
  orb:setId(id)
  orb:getChildById('orbBack'):setImageSource(backSource)
  orb:getChildById('orbFill'):setImageSource(fillSource)

  -- Same kotwice; marginesy (rogi czatu) ustawia updateOrbMargins.
  orb:addAnchor(AnchorBottom, 'parent', AnchorBottom)
  if side == 'left' then
    orb:addAnchor(AnchorLeft, 'parent', AnchorLeft)
  else
    orb:addAnchor(AnchorRight, 'parent', AnchorRight)
  end

  return orb
end

local function onOrbAnimTick()
  local dt = ORB_ANIM_INTERVAL / 1000
  orbAnimPhase = orbAnimPhase + dt

  for _, entry in ipairs(orbLayers) do
    advanceOrbLayer(entry, dt)
    drawOrbLayer(entry)
  end

  -- Liczniki chodza w tym samym takcie co ciecz, wiec liczba i poziom plynu
  -- dochodza do celu razem.
  if counterAdvance(counters.health, dt) then updateHealthWidgets() end
  if counterAdvance(counters.mana, dt) then updateManaWidgets() end
  if counterAdvance(counters.shield, dt) then updateShieldWidgets() end
end

function startOrbAnimation()
  if orbAnimEvent then return end
  orbAnimEvent = cycleEvent(onOrbAnimTick, ORB_ANIM_INTERVAL)
end

function stopOrbAnimation()
  if orbAnimEvent then
    orbAnimEvent:cancel()
    orbAnimEvent = nil
  end
end

-- Poziom plynu liczymy w pikselach tekstury: gora plynu schodzi od 123 (pusto)
-- do 5 (pelno). Kreske powierzchni rozciagamy na cieciwe kola na tej wysokosci.
-- side: nil = cala kula, 'left' = lewa polowa, 'right' = prawa. Polowki sluza do
-- rozdzielenia hp i energy shielda, zeby nie leżaly jedno na drugim.
-- Rysuje jedna warstwe cieczy w biezacej klatce animacji. Poziom buja sie sinusem
-- (ORB_WAVE_AMPLITUDE), polysk na powierzchni dryfuje w bok i pulsuje jasnoscia.
drawOrbLayer = function(entry)
  local fill, surface, percent, side = entry.fill, entry.surface, entry.percent, entry.side

  if percent <= 0 then
    fill:setVisible(false)
    if surface then surface:setVisible(false) end
    entry.top = nil
    return
  end

  local x, width = 0, ORB_SIZE
  if side == 'left' then
    width = ORB_CENTER
  elseif side == 'right' then
    x, width = ORB_CENTER, ORB_SIZE - ORB_CENTER
  end

  -- Poziom cieczy stoi w miejscu - rusza sie tylko fala wzdluz jego krawedzi.
  -- Przy pelnej kuli gora cieczy wypada w czubku kopuly, cieciwa ma zerowa szerokosc
  -- i ponizsze "half <= 4" samo chowa fale. Tak ma byc: pelna kula stoi gladka.
  local top = ORB_CENTER + ORB_RADIUS - math.floor(2 * ORB_RADIUS * percent + 0.5)
  top = math.max(0, math.min(ORB_SIZE - 1, top))
  entry.top = top

  local rect = { x = x, y = top, width = width, height = ORB_SIZE - top }
  fill:setVisible(true)
  -- Zrodlo bierzemy z klatki animacji, cel rysowania zostaje ten sam.
  local frame = math.floor(orbAnimPhase * ORB_FPS) % ORB_FRAMES
  fill:setImageClip({ x = x, y = top + frame * ORB_SIZE, width = width, height = ORB_SIZE - top })
  fill:setImageRect(rect)

  if not surface then return end

  local dy = top - ORB_CENTER
  local half = math.floor(math.sqrt(math.max(ORB_RADIUS * ORB_RADIUS - dy * dy, 0)))
  if half <= 4 then
    surface:setVisible(false)
    return
  end

  -- cieciwa kola na tej wysokosci, przycieta do polowy kuli jesli trzeba
  local left, lineWidth = ORB_CENTER - half, half * 2
  if side == 'left' then
    lineWidth = half
  elseif side == 'right' then
    left, lineWidth = ORB_CENTER, half
  end

  surface:setVisible(true)
  surface:setWidth(lineWidth)
  surface:setMarginLeft(left)
  surface:setMarginTop(top - 3)
  -- Fala biegnie wzdluz krawedzi z lewej w prawo. Wycinamy z tekstury okno o
  -- szerokosci jednego okresu i przesuwamy je - tekstura ma dwa okresy, wiec przy
  -- zawinieciu nie ma szwu. Samo setImageOffsetX nie dzialalo: przesuwalo cala
  -- rozciagnieta grafike i zostawialo dziure przy krawedzi zamiast plynacej fali.
  local scroll = math.floor(orbAnimPhase * ORB_SURFACE_SPEED + entry.phase * 20) % ORB_SURFACE_TILE
  surface:setImageClip({ x = scroll, y = 0, width = ORB_SURFACE_TILE, height = 7 })
  surface:setOpacity(0.7 + 0.3 * (0.5 + 0.5 * math.sin(orbAnimPhase * 2.1 + entry.phase)))
end

-- Zapamietuje stan warstwy i rysuje ja od razu. Animacja przerysowuje pozniej te
-- same wpisy, wiec nie potrzebuje nowych danych z serwera.
function fillOrbLayer(fill, surface, percent, side)
  if not fill then return end

  local entry = fill.orbLayerEntry
  if not entry then
    -- kazda warstwa dostaje inna faze, zeby kule nie falowaly rownoczesnie
    entry = { fill = fill, phase = #orbLayers * 1.7 }
    fill.orbLayerEntry = entry
    orbLayers[#orbLayers + 1] = entry
  end

  entry.surface = surface
  entry.side = side

  -- Ciecz dochodzi do nowej wartosci plynnie (jak nalewanie), ale ubytek pokazujemy
  -- natychmiast - obrazenia maja byc widoczne od razu, a nie "wyciekac".
  local target = math.max(percent or 0, 0)
  if entry.percent == nil or target <= entry.percent then
    entry.percent = target
    entry.fillSpeed = 0
  elseif target ~= entry.target then
    -- Tempo liczymy TYLKO przy nowym celu. Licznik przerysowuje kule co klatke,
    -- a gdyby predkosc liczyla sie za kazdym razem od pozostalej drogi, ciecz
    -- dochodzilaby wykladniczo - coraz wolniej i zawsze w tyle za liczba.
    entry.fillSpeed = (target - entry.percent) / ORB_FILL_TIME
  end
  entry.target = target

  drawOrbLayer(entry)
end

-- Przesuwa poziom cieczy w strone celu. Wolane co klatke z onOrbAnimTick.
advanceOrbLayer = function(entry, dt)
  if not entry.target or entry.percent >= entry.target then
    return
  end
  entry.percent = math.min(entry.target, entry.percent + (entry.fillSpeed or 0) * dt)
end

-- value  - prawdziwa wartosc z serwera; poziom cieczy plynie do niej gladko
-- shown  - wartosc licznika; liczba wspina sie ladnymi porcjami (domyslnie = value)
function updateOrb(orb, value, maxValue, side, shown)
  if not orb then return end

  maxValue = math.max(maxValue or 0, 0)
  value = math.max(value or 0, 0)

  local percent = 0
  if maxValue > 0 then
    percent = math.min(value / maxValue, 1)
  end

  orb:getChildById('orbText'):setText(comma_value(shown or value) .. ' / ' .. comma_value(maxValue))
  fillOrbLayer(orb:getChildById('orbFill'), orb:getChildById('orbSurface'), percent, side)
end

-- Kula: energy shield dostaje prawa polowe i rosnie od dolu, wysokosc = ES/maxES.
function updateOrbShield(orb, value, maxValue)
  if not orb then return end

  local shield = orb:getChildById('orbShield')
  if not shield then return end

  local percent = 0
  if maxValue and maxValue > 0 then
    percent = math.min(math.max(value or 0, 0) / maxValue, 1)
  end

  fillOrbLayer(shield, orb:getChildById('orbShieldSurface'), percent, 'right')
end

-- Dopoki gracz nie ma ES, hp zajmuje cala kule; z tarcza zwieza sie do lewej polowy.
function getHealthOrbSide()
  if maxEnergyShield > 0 then return 'left' end
  return nil
end

-- Pasek i pierscien nie maja wlasnej animacji, wiec ida za licznikiem - inaczej
-- skakalyby o cala porcje, podczas gdy liczba obok jeszcze by sie wspinala.
function getShieldPercent()
  if maxEnergyShield <= 0 then return 0 end
  return math.min(math.max(counterShown('shield', energyShield), 0) / maxEnergyShield, 1)
end

-- Pasek na gorze ekranu: biala warstwa od lewej krawedzi paska hp.
function updateShieldBar()
  if not topHealthShield then return end

  local percent = getShieldPercent()
  if percent <= 0 then
    topHealthShield:setVisible(false)
    return
  end

  local width = math.max(math.floor((topHealthBar:getWidth() - 2) * percent), 1)
  topHealthShield:setWidth(width)
  topHealthShield:setVisible(topHealthBar:isVisible())
end

-- Pierscien: biala warstwa rosnie od dolu, tak samo jak wskaznik hp pod nia.
function updateShieldCircle()
  if not healthCircleShield then return end

  local percent = getShieldPercent()
  if percent <= 0 then
    healthCircleShield:setVisible(false)
    return
  end

  local height = math.max(math.floor(208 * percent), 1)
  local rect = { x = 0, y = 208 - height, width = 63, height = height }
  healthCircleShield:setImageClip(rect)
  healthCircleShield:setImageRect(rect)
  healthCircleShield:setVisible(true)
end

-- Na kuli hp trzymamy dwie linie: ES nad wartoscia zycia (tylko gdy ES istnieje).
function refreshHealthOrbText()
  if not healthOrb then return end

  local text = comma_value(counterShown('health', lastHealth)) .. ' / ' .. comma_value(lastMaxHealth)
  if maxEnergyShield > 0 then
    local shield = counterShown('shield', energyShield)
    text = comma_value(shield) .. ' / ' .. comma_value(maxEnergyShield) .. '\n' .. text
  end
  healthOrb:getChildById('orbText'):setText(text)
end

-- Wszystko, co pokazuje zycie. Liczba, pasek i pierscien czytaja LICZNIK
-- (wartosc wspinajaca sie do tej z serwera), ciecz w kuli - wartosc prawdziwa,
-- bo ma wlasne, gladkie dochodzenie do celu. Oba trwaja ORB_FILL_TIME, wiec
-- docieraja na miejsce razem.
function updateHealthWidgets()
  local health = counterShown('health', lastHealth)
  local maxHealth = lastMaxHealth
  local text = comma_value(health) .. ' / ' .. comma_value(maxHealth)

  -- Pasek hp w oknie zostal wyciety (patrz styl HealthInfoWindow) - zostaja orby
  -- i pasek na gorze ekranu. Sprawdzamy, bo styl moze go kiedys przywrocic.
  if healthBar then
    healthBar:setText(text)
    healthBar:setTooltip(tr(healthTooltip, health, maxHealth))
    healthBar:setValue(health, 0, maxHealth)
  end

  if topHealthBar then
    if topHealthLabel then
      -- napis siedzi nad biala nakladka ES, wiec sam pasek zostaje bez tekstu
      topHealthBar:setText('')
      topHealthLabel:setText(text)
    else
      topHealthBar:setText(text)
    end
    topHealthBar:setTooltip(tr(healthTooltip, health, maxHealth))
    topHealthBar:setValue(health, 0, maxHealth)
  end

  updateOrb(healthOrb, lastHealth, lastMaxHealth, getHealthOrbSide(), health)

  if healthCircleFront then
    -- procent liczymy sami, a nie z getHealthPercent(): tick animacji potrafi
    -- wypasc, gdy gracza juz nie ma, a i tak ma isc za licznikiem
    local healthPercent = 0
    if maxHealth > 0 then
      healthPercent = math.floor(health * 100 / maxHealth)
    end
    local Yhppc = math.floor(208 * (1 - (healthPercent / 100)))
    local rect = { x = 0, y = Yhppc, width = 63, height = 208 - Yhppc + 1 }
    healthCircleFront:setImageClip(rect)
    healthCircleFront:setImageRect(rect)

    if healthPercent > 92 then
      healthCircleFront:setImageColor("#00BC00FF")
    elseif healthPercent > 60 then
      healthCircleFront:setImageColor("#50A150FF")
    elseif healthPercent > 30 then
      healthCircleFront:setImageColor("#A1A100FF")
    elseif healthPercent > 8 then
      healthCircleFront:setImageColor("#BF0A0AFF")
    elseif healthPercent > 3 then
      healthCircleFront:setImageColor("#910F0FFF")
    else
      healthCircleFront:setImageColor("#850C0CFF")
    end
  end

  refreshHealthOrbText()
end

function updateManaWidgets()
  local mana = counterShown('mana', lastMana)
  local maxMana = lastMaxMana
  local text = comma_value(mana) .. ' / ' .. comma_value(maxMana)

  if manaBar then
    manaBar:setText(text)
    manaBar:setTooltip(tr(manaTooltip, mana, maxMana))
    manaBar:setValue(mana, 0, maxMana)
  end

  if topManaBar then
    topManaBar:setText(text)
    topManaBar:setTooltip(tr(manaTooltip, mana, maxMana))
    topManaBar:setValue(mana, 0, maxMana)
  end

  updateOrb(manaOrb, lastMana, lastMaxMana, nil, mana)

  if manaCircleFront then
    local manaPercent = 0
    if maxMana > 0 then
      manaPercent = math.floor(mana * 100 / maxMana)
    end
    local Ymppc = math.floor(208 * (1 - (manaPercent / 100)))
    local rect = { x = 0, y = Ymppc, width = 63, height = 208 - Ymppc + 1 }
    manaCircleFront:setImageClip(rect)
    manaCircleFront:setImageRect(rect)
  end
end

function updateShieldWidgets()
  updateOrbShield(healthOrb, energyShield, maxEnergyShield)
  updateShieldBar()
  updateShieldCircle()
  refreshHealthOrbText()
end

-- Tarcza dzieli kule z hp (getHealthOrbSide), wiec jej zmiana przerysowuje oba.
function updateEnergyShieldWidgets()
  updateHealthWidgets()
  updateShieldWidgets()
end

function setEnergyShield(value, maxValue)
  energyShield = math.max(tonumber(value) or 0, 0)
  maxEnergyShield = math.max(tonumber(maxValue) or 0, 0)
  if energyShield > maxEnergyShield then
    energyShield = maxEnergyShield
  end
  counterSet('shield', energyShield)
  updateEnergyShieldWidgets()
end

function onEnergyShieldOpcode(protocol, opcode, buffer)
  local current, maximum = tostring(buffer):match('^(%-?%d+)|(%-?%d+)$')
  if not current then return end
  setEnergyShield(tonumber(current), tonumber(maximum))
end

function setOrbsVisible(visible)
  if healthOrb then healthOrb:setVisible(visible) end
  if manaOrb then manaOrb:setVisible(visible) end
end

function init()
  connect(LocalPlayer, { onHealthChange = onHealthChange,
                         onManaChange = onManaChange,
                         onLevelChange = onLevelChange,
                         onExperienceChange = onExperienceChange,
                         onStatesChange = onStatesChange,
                         onSoulChange = onSoulChange,
                         onFreeCapacityChange = onFreeCapacityChange })

  connect(g_game, { onGameEnd = offline })

  healthInfoWindow = g_ui.loadUI('healthinfo', modules.game_interface.getRightPanel())
  healthInfoWindow:disableResize()
  
  if not healthInfoWindow.forceOpen then
    healthInfoButton = modules.client_topmenu.addRightGameToggleButton('healthInfoButton', tr('Health Information'), '/images/topbuttons/healthinfo', toggle)
    if g_app.isMobile() then
      healthInfoButton:hide()
    else
      healthInfoButton:setOn(true)
    end
  end

  healthBar = healthInfoWindow:recursiveGetChildById('healthBar')
  manaBar = healthInfoWindow:recursiveGetChildById('manaBar')
  experienceBar = healthInfoWindow:recursiveGetChildById('experienceBar')
  soulLabel = healthInfoWindow:recursiveGetChildById('soulLabel')
  capLabel = healthInfoWindow:recursiveGetChildById('capLabel')

  overlay = g_ui.createWidget('HealthOverlay', modules.game_interface.getMapPanel())  
  healthCircleFront = overlay:getChildById('healthCircleFront')
  manaCircleFront = overlay:getChildById('manaCircleFront')
  healthCircle = overlay:getChildById('healthCircle')
  manaCircle = overlay:getChildById('manaCircle')
  topHealthBar = overlay:getChildById('topHealthBar')
  topManaBar = overlay:getChildById('topManaBar')
  healthCircleShield = overlay:getChildById('healthCircleShield')
  topHealthShield = overlay:recursiveGetChildById('topHealthShield')
  topHealthLabel = overlay:recursiveGetChildById('topHealthLabel')

  ProtocolGame.registerExtendedOpcode(ENERGY_SHIELD_OPCODE, onEnergyShieldOpcode)
  
  healthOrb = createOrb('healthOrb', 'left', '/images/game/orbs/orb_health_empty',
                        '/images/game/orbs/orb_health')
  manaOrb = createOrb('manaOrb', 'right', '/images/game/orbs/orb_mana_empty',
                      '/images/game/orbs/orb_mana')

  -- Dziecko gameRootPanel, nie mapy: jest przypiete kotwicami do paskow akcji
  -- (gameBottomActionPanel), a kotwica dziala tylko miedzy rodzenstwem.
  experienceHud = g_ui.createWidget('ExperienceHud', modules.game_interface.getRootPanel())
  experienceHud:hide()
  -- przed pierwszym setPercent pasek postepu rysuje sie pelny
  experienceHud:getChildById('expBar'):setPercent(0)

  connect(overlay, { onGeometryChange = onOverlayGeometryChange })
  connect(modules.game_interface.getBottomPanel(), { onGeometryChange = updateOrbMargins })
  connect(modules.game_interface.getBottomActionPanel(), { onGeometryChange = updateOrbMargins })
  updateOrbMargins()

  -- load condition icons
  for k,v in pairs(Icons) do
    g_textures.preload(v.path)
  end

  if g_game.isOnline() then
    local localPlayer = g_game.getLocalPlayer()
    onHealthChange(localPlayer, localPlayer:getHealth(), localPlayer:getMaxHealth())
    onManaChange(localPlayer, localPlayer:getMana(), localPlayer:getMaxMana())
    onLevelChange(localPlayer, localPlayer:getLevel(), localPlayer:getLevelPercent())
    updateIcons(localPlayer:getStates())
    onSoulChange(localPlayer, localPlayer:getSoul())
    onFreeCapacityChange(localPlayer, localPlayer:getFreeCapacity())
  end


  hideLabels()
  hideExperience()

  healthInfoWindow:setup()

  -- Okno nie ma juz czego pokazywac: paski hp/many wyciete ze stylu, ikony stanow
  -- poszly do paska na dole ekranu, a etykiety i pasek expa chowa hideLabels/
  -- hideExperience powyzej. Puste okno zabieralo tylko miejsce w panelu bocznym
  -- (miedzy ekwipunkiem a reszta). Chowamy je zamiast close(), bo w layoucie retro
  -- jest forceOpen i close() nic by nie zrobil; ukryte okno wypada z ukladu panelu.
  healthInfoWindow:hide()
  startOrbAnimation()
  if healthInfoButton then
    healthInfoButton:hide()
  end
  
  if g_app.isMobile() then
    healthInfoWindow:close()
    healthInfoButton:setOn(false)  
  end
end

function terminate()
  disconnect(LocalPlayer, { onHealthChange = onHealthChange,
                            onManaChange = onManaChange,
                            onLevelChange = onLevelChange,
                            onExperienceChange = onExperienceChange,
                            onStatesChange = onStatesChange,
                            onSoulChange = onSoulChange,
                            onFreeCapacityChange = onFreeCapacityChange })

  stopOrbAnimation()
  disconnect(g_game, { onGameEnd = offline })
  disconnect(overlay, { onGeometryChange = onOverlayGeometryChange })
  disconnect(modules.game_interface.getBottomPanel(), { onGeometryChange = updateOrbMargins })
  disconnect(modules.game_interface.getBottomActionPanel(), { onGeometryChange = updateOrbMargins })

  ProtocolGame.unregisterExtendedOpcode(ENERGY_SHIELD_OPCODE)
  
  healthInfoWindow:destroy()
  if healthInfoButton then
    healthInfoButton:destroy()
  end
  overlay:destroy()
  healthOrb = nil
  manaOrb = nil
  if experienceHud then
    experienceHud:destroy()
    experienceHud = nil
  end
end

function toggle()
  if not healthInfoButton then return end
  if healthInfoButton:isOn() then
    healthInfoWindow:close()
    healthInfoButton:setOn(false)
  else
    healthInfoWindow:open()
    healthInfoButton:setOn(true)
  end
end

-- Ikony stanow ustawiamy zawsze wedlug aktualnej maski z serwera, a nie przez
-- przelaczanie zmienionych bitow. Przy przelaczaniu jedno zgubione (albo podwojnie
-- policzone) zdarzenie odwracalo panel na cala sesje - np. ikona PZ znikala w
-- strefie ochronnej, a pojawiala sie poza nia.
-- Ikony stanow pokazuje pasek na dole ekranu, wypelniany przez game_inventory.
-- Ten modul ma wlasny panel tylko historycznie - w stylu okna juz go nie ma, wiec
-- ponizsze funkcje po prostu nie maja co robic.
local function getConditionPanel()
  return healthInfoWindow and healthInfoWindow:recursiveGetChildById('conditionPanel')
end

function updateIcons(states)
  local content = getConditionPanel()
  if not content then return end

  states = states or 0

  for i = 1, 32 do
    local state = math.pow(2, i-1)
    local info = Icons[state]
    if info then
      local icon = content:getChildById(info.id)
      if bit32.band(states, state) ~= 0 then
        if not icon then
          icon = g_ui.createWidget('ConditionWidget', content)
          icon:setId(info.id)
          icon:setImageSource(info.path)
          icon:setTooltip(info.tooltip)
        end
      elseif icon then
        icon:destroy()
      end
    end
  end
end

function offline()
  local content = getConditionPanel()
  resetCounters()
  setEnergyShield(0, 0)
  if content then
    content:destroyChildren()
  end
end

-- hooked events
function onMiniWindowClose()
  if healthInfoButton then
    healthInfoButton:setOn(false)
  end
end

function onHealthChange(localPlayer, health, maxHealth)
  if health > maxHealth then
    maxHealth = health
  end

  lastHealth = health
  lastMaxHealth = maxHealth
  counterSet('health', health)
  updateEnergyShieldWidgets()
end

function onManaChange(localPlayer, mana, maxMana)
  if mana > maxMana then
    maxMana = mana
  end

  lastMana = mana
  lastMaxMana = maxMana
  counterSet('mana', mana)
  updateManaWidgets()
end

function onLevelChange(localPlayer, value, percent)
  experienceBar:setText(percent .. '%')
  experienceBar:setTooltip(tr(experienceTooltip, percent, value+1))
  experienceBar:setPercent(percent)
  updateExperienceHudValues(value, percent)
end

-- Dymek paska doswiadczenia: ile brakuje do nastepnego poziomu, a gdy game_skills
-- zdazyl policzyc tempo (expSpeed, co 30 s), takze doswiadczenie na godzine i czas do
-- poziomu - to samo, co pokazywal wiersz Level w oknie Skills, zanim zostal schowany.
-- Wzor na doswiadczenie jest w jednym miejscu: game_skills.expToAdvance.
function getExperienceHudTooltip(level, percent)
  local player = g_game.getLocalPlayer()
  local skills = modules.game_skills
  if not player or not skills or not skills.expToAdvance then
    return tr(experienceTooltip, percent, level + 1)
  end

  local left = math.max(0, math.floor(skills.expToAdvance(level, player:getExperience())))
  local text = tr('%s experience left to level %d (%d%% done)', comma_value(left), level + 1, percent)

  local perHour = player.expSpeed and math.floor(player.expSpeed * 3600) or 0
  if perHour > 0 then
    local minutes = math.floor(left / perHour * 60)
    text = text .. '\n' .. tr('%s experience per hour', comma_value(perHour))
    text = text .. '\n' .. tr('Next level in %d hours and %d minutes', math.floor(minutes / 60), minutes % 60)
  end
  return text
end

-- Kolko z numerem poziomu i wypelnienie paska doswiadczenia nad paskami akcji.
function updateExperienceHudValues(level, percent)
  if not experienceHud or experienceHud:isDestroyed() then return end
  experienceHud:getChildById('expBar'):setPercent(percent)
  experienceHud:recursiveGetChildById('levelText'):setText(tostring(level))
  experienceHud:setTooltip(getExperienceHudTooltip(level, percent))
end

-- Doswiadczenie rosnie czesciej niz procent poziomu, a dymek pokazuje dokladna liczbe.
function onExperienceChange(localPlayer, value)
  updateExperienceHudValues(localPlayer:getLevel(), localPlayer:getLevelPercent())
end

function onSoulChange(localPlayer, soul)
  soulLabel:setText(tr('Soul') .. ': ' .. soul)
end

function onFreeCapacityChange(player, freeCapacity)
  capLabel:setText(tr('Cap') .. ': ' .. freeCapacity)
end

function onStatesChange(localPlayer, now, old)
  updateIcons(now)
end

-- personalization functions
function hideLabels()
  -- Panel stanow wyprowadzony do paska cooldownow, wiec moze go tu nie byc wcale -
  -- wtedy chowamy same etykiety Cap/Soul.
  local content = getConditionPanel()
  local removeHeight = math.max(capLabel:getMarginRect().height, soulLabel:getMarginRect().height) - 3
  if content then
    removeHeight = removeHeight + content:getMarginRect().height
    content:setVisible(false)
  end
  capLabel:setOn(false)
  soulLabel:setOn(false)
  healthInfoWindow:setHeight(math.max(healthInfoWindow.minimizedHeight, healthInfoWindow:getHeight() - removeHeight))
end

function hideExperience()
  local removeHeight = experienceBar:getMarginRect().height
  experienceBar:setOn(false)
  healthInfoWindow:setHeight(math.max(healthInfoWindow.minimizedHeight, healthInfoWindow:getHeight() - removeHeight))
end

function setHealthTooltip(tooltip)
  healthTooltip = tooltip

  local localPlayer = g_game.getLocalPlayer()
  if localPlayer and healthBar then
    healthBar:setTooltip(tr(healthTooltip, localPlayer:getHealth(), localPlayer:getMaxHealth()))
  end
end

function setManaTooltip(tooltip)
  manaTooltip = tooltip

  local localPlayer = g_game.getLocalPlayer()
  if localPlayer and manaBar then
    manaBar:setTooltip(tr(manaTooltip, localPlayer:getMana(), localPlayer:getMaxMana()))
  end
end

function setExperienceTooltip(tooltip)
  experienceTooltip = tooltip

  local localPlayer = g_game.getLocalPlayer()
  if localPlayer then
    experienceBar:setTooltip(tr(experienceTooltip, localPlayer:getLevelPercent(), localPlayer:getLevel()+1))
    updateExperienceHudValues(localPlayer:getLevel(), localPlayer:getLevelPercent())
  end
end

function onOverlayGeometryChange() 
  -- Kule w srodkowym bloku licza sie od krawedzi nakladki, wiec ida za jej rozmiarem.
  updateOrbMargins()

  if g_app.isMobile() then
    topHealthBar:setMarginTop(35)
    topManaBar:setMarginTop(35)
    local width = overlay:getWidth() 
    local margin = width / 3 + 10
    topHealthBar:setMarginLeft(margin)
    topManaBar:setMarginRight(margin)    
    return
  end

  local classic = g_settings.getBoolean("classicView")
  local minMargin = 40
  if classic then
    topHealthBar:setMarginTop(15)
    topManaBar:setMarginTop(15)
  else
    topHealthBar:setMarginTop(45 - overlay:getParent():getMarginTop())
    topManaBar:setMarginTop(45 - overlay:getParent():getMarginTop())  
    minMargin = 200
  end

  local height = overlay:getHeight()
  local width = overlay:getWidth()
     
  topHealthBar:setMarginLeft(math.max(minMargin, (width - height + 50) / 2 + 2))
  topManaBar:setMarginRight(math.max(minMargin, (width - height + 50) / 2 + 2))

  updateShieldBar()
end