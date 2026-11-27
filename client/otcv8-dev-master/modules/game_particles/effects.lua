--- Biblioteka efektow czastek.
---
--- Efekty wbudowane sa tutaj, w kodzie - ida do gracza razem z modulem, wiec
--- czar moze ich uzyc od razu po opublikowaniu klienta. Efekty zrobione w
--- edytorze siedza w pliku profilu (particles.json) i przykrywaja wbudowane o
--- tej samej nazwie; przyciskiem "Copy Lua" przenosi sie je stad do tego pliku.
---
--- Pola emitera i ich wartosci domyslne: ParticleEngine.EMITTER_DEFAULTS
--- (engine.lua). Definicja podaje tylko to, co zmienia.
---
--- Jednostki: 1 kratka = 32 px, y rosnie w dol, kierunek 0 stopni = polnoc.

ParticleEffects = {}

local builtin = {}
local userEffects = {}
local builtinOrder = {}

local SETTINGS_FILE = 'particles.json'

local function register(def)
  builtin[def.name] = def
  table.insert(builtinOrder, def.name)
end

-- ------------------------------------------------------------------
-- ogien
-- ------------------------------------------------------------------

register({
  name = 'fire_burst',
  emitters = {
    { name = 'flames', texture = 'flame', follow = false,
      duration = 60, rate = 0, burst = 26, maxAlive = 60,
      lifeMin = 350, lifeMax = 650,
      offsetY = -14, shape = 'circle', areaW = 14, areaH = 10,
      directionMode = 'outward', spread = 50, speedMin = 40, speedMax = 95,
      accelY = -30, drag = 2.5,
      sizeMin = 10, sizeMax = 20, sizeEnd = 0.25,
      color = '#ffd863', colorEnd = '#c42400',
      fadeIn = 0.05, fadeOut = 0.55 },
    { name = 'sparks', texture = 'spark', follow = false,
      duration = 60, rate = 0, burst = 16, maxAlive = 40,
      lifeMin = 300, lifeMax = 750,
      offsetY = -14, shape = 'circle', areaW = 8, areaH = 8,
      directionMode = 'outward', spread = 30, speedMin = 70, speedMax = 150,
      gravity = 130, drag = 1.2,
      sizeMin = 4, sizeMax = 9, sizeEnd = 0.4,
      color = '#fff0b4', colorEnd = '#ff7a12',
      spinMin = -200, spinMax = 200,
      fadeOut = 0.4 },
    { name = 'smoke', texture = 'smoke', follow = false,
      delay = 60, duration = 160, rate = 40, burst = 4, maxAlive = 24,
      lifeMin = 700, lifeMax = 1200,
      offsetY = -18, shape = 'circle', areaW = 16, areaH = 12,
      directionMode = 'outward', spread = 90, speedMin = 6, speedMax = 18,
      accelY = -14, drag = 1.5,
      sizeMin = 14, sizeMax = 26, sizeEnd = 2.0,
      color = '#584038', colorEnd = '#1a1416',
      opacity = 0.55, fadeIn = 0.2, fadeOut = 0.6 },
  }
})

register({
  name = 'fire_aura',
  emitters = {
    { name = 'flames', texture = 'flame',
      duration = 0, rate = 26, maxAlive = 40,
      lifeMin = 450, lifeMax = 750,
      offsetY = -6, shape = 'circle', areaW = 26, areaH = 14, edgeOnly = true,
      direction = 0, spread = 24, speedMin = 14, speedMax = 30,
      accelY = -20,
      sizeMin = 8, sizeMax = 15, sizeEnd = 0.2,
      color = '#ffc247', colorEnd = '#b81c00',
      fadeIn = 0.15, fadeOut = 0.5 },
    { name = 'embers', texture = 'dot',
      duration = 0, rate = 8, maxAlive = 16,
      lifeMin = 600, lifeMax = 1000,
      offsetY = -10, shape = 'circle', areaW = 22, areaH = 12,
      direction = 0, spread = 40, speedMin = 10, speedMax = 26,
      sizeMin = 3, sizeMax = 6, sizeEnd = 0.3,
      color = '#ffdf8a', colorEnd = '#ff5a00',
      fadeOut = 0.6 },
  }
})

-- ------------------------------------------------------------------
-- lod i mroz
-- ------------------------------------------------------------------

register({
  name = 'ice_nova',
  emitters = {
    { name = 'wave', texture = 'ring', follow = false,
      duration = 30, rate = 0, burst = 1, maxAlive = 2,
      lifeMin = 500, lifeMax = 500,
      offsetY = -12, shape = 'point',
      speedMin = 0, speedMax = 0,
      sizeMin = 18, sizeMax = 18, sizeEnd = 6.0,
      color = '#bff0ff', colorEnd = '#3d7fd6',
      opacity = 0.9, fadeIn = 0.05, fadeOut = 0.7 },
    { name = 'shards', texture = 'shard', follow = false,
      duration = 60, rate = 0, burst = 22, maxAlive = 40,
      lifeMin = 400, lifeMax = 800,
      offsetY = -12, shape = 'circle', areaW = 12, areaH = 10, edgeOnly = true,
      directionMode = 'outward', spread = 18, speedMin = 70, speedMax = 120,
      drag = 2.2,
      sizeMin = 6, sizeMax = 12, sizeEnd = 0.3,
      color = '#e4faff', colorEnd = '#2f6ad0',
      spinMin = -120, spinMax = 120,
      fadeOut = 0.45 },
    { name = 'frost', texture = 'snow', follow = false,
      duration = 200, rate = 40, maxAlive = 30,
      lifeMin = 700, lifeMax = 1200,
      offsetY = -10, shape = 'circle', areaW = 40, areaH = 26,
      direction = 180, spread = 60, speedMin = 4, speedMax = 14,
      gravity = 12,
      sizeMin = 5, sizeMax = 10, sizeEnd = 0.5,
      color = '#ffffff', colorEnd = '#8fd0ff',
      spinMin = -60, spinMax = 60,
      opacity = 0.9, fadeOut = 0.5 },
  }
})

register({
  name = 'frost_aura',
  emitters = {
    { name = 'crystals', texture = 'snow',
      duration = 0, rate = 14, maxAlive = 26,
      lifeMin = 800, lifeMax = 1400,
      offsetY = -8, shape = 'circle', areaW = 30, areaH = 16,
      direction = 0, spread = 50, speedMin = 5, speedMax = 16,
      gravity = -8,
      sizeMin = 5, sizeMax = 10, sizeEnd = 0.4,
      color = '#ffffff', colorEnd = '#5aa8ff',
      spinMin = -50, spinMax = 50,
      opacity = 0.85, fadeIn = 0.2, fadeOut = 0.5 },
  }
})

-- ------------------------------------------------------------------
-- swiatlo i leczenie
-- ------------------------------------------------------------------

register({
  name = 'holy_nova',
  emitters = {
    { name = 'wave', texture = 'ring', follow = false,
      duration = 30, rate = 0, burst = 1, maxAlive = 2,
      lifeMin = 550, lifeMax = 550,
      offsetY = -12, shape = 'point',
      speedMin = 0, speedMax = 0,
      sizeMin = 20, sizeMax = 20, sizeEnd = 5.5,
      color = '#fff4c0', colorEnd = '#ffb020',
      opacity = 0.85, fadeIn = 0.08, fadeOut = 0.65 },
    { name = 'stars', texture = 'star', follow = false,
      duration = 120, rate = 120, burst = 10, maxAlive = 50,
      lifeMin = 500, lifeMax = 950,
      offsetY = -12, shape = 'circle', areaW = 20, areaH = 14,
      directionMode = 'outward', spread = 40, speedMin = 30, speedMax = 80,
      drag = 1.8, accelY = -20,
      sizeMin = 8, sizeMax = 16, sizeEnd = 0.2,
      color = '#fffbe0', colorEnd = '#ffc23a',
      spinMin = -90, spinMax = 90,
      fadeOut = 0.5 },
  }
})

register({
  name = 'heal_sparkles',
  emitters = {
    { name = 'sparkles', texture = 'star',
      duration = 700, rate = 34, burst = 6, maxAlive = 40,
      lifeMin = 650, lifeMax = 1100,
      offsetY = 6, shape = 'circle', areaW = 26, areaH = 12,
      direction = 0, spread = 26, speedMin = 18, speedMax = 38,
      accelY = -14,
      sizeMin = 6, sizeMax = 13, sizeEnd = 0.25,
      color = '#e8ffd8', colorEnd = '#3ec46a',
      spinMin = -140, spinMax = 140,
      fadeIn = 0.1, fadeOut = 0.45 },
    { name = 'glow', texture = 'glow',
      duration = 400, rate = 0, burst = 1, maxAlive = 2,
      lifeMin = 600, lifeMax = 600,
      offsetY = -10, shape = 'point',
      speedMin = 0, speedMax = 0,
      sizeMin = 30, sizeMax = 30, sizeEnd = 1.6,
      color = '#8effa8',
      opacity = 0.5, fadeIn = 0.15, fadeOut = 0.7 },
  }
})

register({
  name = 'mana_sparkles',
  emitters = {
    { name = 'sparkles', texture = 'star',
      duration = 700, rate = 30, burst = 5, maxAlive = 36,
      lifeMin = 650, lifeMax = 1100,
      offsetY = 6, shape = 'circle', areaW = 26, areaH = 12,
      direction = 0, spread = 26, speedMin = 18, speedMax = 36,
      accelY = -14,
      sizeMin = 6, sizeMax = 12, sizeEnd = 0.25,
      color = '#dff0ff', colorEnd = '#2f6ad0',
      spinMin = -140, spinMax = 140,
      fadeIn = 0.1, fadeOut = 0.45 },
  }
})

-- Kotwica efektu to SRODEK KRATKI, a sprite stwora jest rysowany o wlasne
-- displacement (dla wiekszosci outfitow 8 px w lewo i w gore, thingtype.cpp),
-- wiec efekt liczony od srodka kratki siedzi obok postaci. Stad offsetX/offsetY
-- w obu emiterach - i stad oba maja te sama pare liczb: kolko ma byc
-- wspolsrodkowe z pierscieniem iskier, a nie tylko gdzies obok.
local LEVEL_UP_OFFSET_X = -6
local LEVEL_UP_OFFSET_Y = -2

register({
  name = 'level_up',
  emitters = {
    { name = 'column', texture = 'star',
      duration = 1100, rate = 45, burst = 10, maxAlive = 70,
      lifeMin = 800, lifeMax = 1400,
      offsetX = LEVEL_UP_OFFSET_X, offsetY = LEVEL_UP_OFFSET_Y,
      shape = 'circle', areaW = 26, areaH = 12, edgeOnly = true,
      direction = 0, spread = 4, speedMin = 40, speedMax = 75,
      sizeMin = 8, sizeMax = 16, sizeEnd = 0.2,
      color = '#fffbe0', colorEnd = '#ffb020',
      -- angleMax <= angleMin znaczy staly kat startowy: kazda gwiazdka rusza
      -- przechylona o 30 stopni i dopiero stad kreci ja spin.
      angleMin = 30, angleMax = 0,
      spinMin = -120, spinMax = 120,
      fadeIn = 0.1, fadeOut = 0.5 },
    { name = 'wave', texture = 'ring',
      duration = 30, rate = 0, burst = 1, maxAlive = 2,
      lifeMin = 700, lifeMax = 700,
      offsetX = LEVEL_UP_OFFSET_X, offsetY = LEVEL_UP_OFFSET_Y,
      shape = 'point',
      speedMin = 0, speedMax = 0,
      sizeMin = 16, sizeMax = 16, sizeEnd = 5.0,
      color = '#fff0b0', colorEnd = '#ff9a20',
      opacity = 0.8, fadeIn = 0.1, fadeOut = 0.7 },
  }
})

-- ------------------------------------------------------------------
-- energia, trucizna, smierc
-- ------------------------------------------------------------------

register({
  name = 'energy_zap',
  emitters = {
    { name = 'arcs', texture = 'spark', follow = false,
      duration = 50, rate = 0, burst = 22, maxAlive = 40,
      lifeMin = 150, lifeMax = 400,
      offsetY = -14, shape = 'circle', areaW = 10, areaH = 10,
      directionMode = 'outward', spread = 60, speedMin = 90, speedMax = 190,
      drag = 6,
      sizeMin = 6, sizeMax = 14, sizeEnd = 0.2,
      color = '#eaf6ff', colorEnd = '#3a78ff',
      spinMin = -300, spinMax = 300,
      fadeOut = 0.5 },
    { name = 'flash', texture = 'glow', follow = false,
      duration = 30, rate = 0, burst = 1, maxAlive = 2,
      lifeMin = 220, lifeMax = 220,
      offsetY = -14, shape = 'point',
      speedMin = 0, speedMax = 0,
      sizeMin = 40, sizeMax = 40, sizeEnd = 0.6,
      color = '#cfe6ff',
      opacity = 0.8, fadeIn = 0.1, fadeOut = 0.8 },
  }
})

register({
  name = 'poison_cloud',
  emitters = {
    { name = 'fumes', texture = 'smoke', follow = false,
      duration = 0, rate = 12, maxAlive = 26,
      lifeMin = 1400, lifeMax = 2200,
      offsetY = -8, shape = 'circle', areaW = 28, areaH = 18,
      direction = 0, spread = 120, speedMin = 3, speedMax = 9,
      accelY = -6,
      sizeMin = 16, sizeMax = 30, sizeEnd = 1.7,
      color = '#8ddc52', colorEnd = '#2c5c1c',
      opacity = 0.5, fadeIn = 0.25, fadeOut = 0.5 },
    { name = 'bubbles', texture = 'bubble', follow = false,
      duration = 0, rate = 5, maxAlive = 12,
      lifeMin = 700, lifeMax = 1200,
      offsetY = -4, shape = 'circle', areaW = 24, areaH = 14,
      direction = 0, spread = 50, speedMin = 6, speedMax = 16,
      sizeMin = 5, sizeMax = 10, sizeEnd = 0.4,
      color = '#c8ff8a', colorEnd = '#4f9a2a',
      opacity = 0.8, fadeOut = 0.5 },
  }
})

register({
  name = 'death_shroud',
  emitters = {
    { name = 'shroud', texture = 'smoke',
      duration = 0, rate = 16, maxAlive = 30,
      lifeMin = 900, lifeMax = 1500,
      offsetY = -6, shape = 'circle', areaW = 26, areaH = 16,
      direction = 0, spread = 70, speedMin = 5, speedMax = 16,
      accelY = -10,
      sizeMin = 14, sizeMax = 28, sizeEnd = 1.5,
      color = '#6b3a8f', colorEnd = '#140a1c',
      opacity = 0.6, fadeIn = 0.2, fadeOut = 0.55 },
  }
})

register({
  name = 'blood_splatter',
  emitters = {
    { name = 'drops', texture = 'bubble', follow = false,
      duration = 40, rate = 0, burst = 18, maxAlive = 30,
      lifeMin = 350, lifeMax = 800,
      offsetY = -14, shape = 'circle', areaW = 8, areaH = 8,
      directionMode = 'outward', spread = 50, speedMin = 40, speedMax = 120,
      gravity = 240,
      sizeMin = 4, sizeMax = 9, sizeEnd = 0.6,
      color = '#d02020', colorEnd = '#5c0606',
      fadeOut = 0.3 },
  }
})

-- ------------------------------------------------------------------
-- reszta: kurz, dym, teleport, tarcza, loot
-- ------------------------------------------------------------------

register({
  name = 'dust_impact',
  emitters = {
    { name = 'dust', texture = 'smoke', follow = false,
      duration = 40, rate = 0, burst = 12, maxAlive = 20,
      lifeMin = 400, lifeMax = 800,
      offsetY = -2, shape = 'circle', areaW = 22, areaH = 8,
      directionMode = 'outward', spread = 40, speedMin = 20, speedMax = 55,
      drag = 3,
      sizeMin = 10, sizeMax = 22, sizeEnd = 1.8,
      color = '#b09a7a', colorEnd = '#5a4a38',
      opacity = 0.6, fadeIn = 0.1, fadeOut = 0.6 },
  }
})

register({
  name = 'smoke_puff',
  emitters = {
    { name = 'puff', texture = 'smoke', follow = false,
      duration = 60, rate = 0, burst = 10, maxAlive = 18,
      lifeMin = 600, lifeMax = 1100,
      offsetY = -12, shape = 'circle', areaW = 14, areaH = 10,
      directionMode = 'outward', spread = 90, speedMin = 8, speedMax = 24,
      accelY = -18, drag = 1.5,
      sizeMin = 12, sizeMax = 24, sizeEnd = 1.9,
      color = '#9a9a9a', colorEnd = '#2a2a2a',
      opacity = 0.55, fadeIn = 0.15, fadeOut = 0.6 },
  }
})

register({
  name = 'teleport_swirl',
  emitters = {
    { name = 'swirl', texture = 'star', follow = false,
      duration = 500, rate = 70, maxAlive = 50,
      lifeMin = 400, lifeMax = 600,
      offsetY = -14, shape = 'circle', areaW = 64, areaH = 40, edgeOnly = true,
      directionMode = 'inward', spread = 30, speedMin = 50, speedMax = 90,
      sizeMin = 6, sizeMax = 12, sizeEnd = 0.2,
      color = '#e0ccff', colorEnd = '#7a3ad0',
      spinMin = -180, spinMax = 180,
      fadeIn = 0.15, fadeOut = 0.4 },
    { name = 'flash', texture = 'glow', follow = false,
      delay = 420, duration = 30, rate = 0, burst = 1, maxAlive = 2,
      lifeMin = 350, lifeMax = 350,
      offsetY = -14, shape = 'point',
      speedMin = 0, speedMax = 0,
      sizeMin = 8, sizeMax = 8, sizeEnd = 6.0,
      color = '#d8b8ff',
      opacity = 0.8, fadeIn = 0.2, fadeOut = 0.6 },
  }
})

register({
  name = 'shield_bubble',
  emitters = {
    -- rate zamiast burst: w emiterze bez konca wyrzut idzie RAZ i powloka
    -- gasla po 0.9 s na zawsze. Teraz nowa banka wchodzi co ~0.8 s i zachodzi
    -- na poprzednia, wiec tarcza "oddycha" bez przerwy.
    { name = 'shell', texture = 'bubble',
      duration = 0, rate = 1.2, maxAlive = 2,
      lifeMin = 1000, lifeMax = 1000,
      offsetY = -12, shape = 'point',
      speedMin = 0, speedMax = 0,
      sizeMin = 40, sizeMax = 40, sizeEnd = 1.1,
      color = '#bfe4ff',
      opacity = 0.45, fadeIn = 0.25, fadeOut = 0.35 },
    { name = 'motes', texture = 'dot',
      duration = 0, rate = 10, maxAlive = 18,
      lifeMin = 600, lifeMax = 1000,
      offsetY = -12, shape = 'circle', areaW = 38, areaH = 26, edgeOnly = true,
      directionMode = 'inward', spread = 30, speedMin = 4, speedMax = 12,
      sizeMin = 3, sizeMax = 7, sizeEnd = 0.3,
      color = '#ffffff', colorEnd = '#5aa8ff',
      fadeIn = 0.2, fadeOut = 0.5 },
  }
})

-- Blask nad przedmiotem na ziemi. follow jest wylaczone, bo kotwica to kratka -
-- przy probie na chodzacej postaci iskry zostaja za nia jak slad, i tak ma byc.
register({
  name = 'loot_shine',
  emitters = {
    { name = 'glow', texture = 'glow', follow = false,
      duration = 0, rate = 1.1, maxAlive = 2,
      lifeMin = 1100, lifeMax = 1100,
      offsetY = -4, shape = 'point',
      speedMin = 0, speedMax = 0,
      sizeMin = 26, sizeMax = 26, sizeEnd = 1.15,
      color = '#ffd98a',
      opacity = 0.35, fadeIn = 0.3, fadeOut = 0.45 },
    { name = 'shine', texture = 'star', follow = false,
      duration = 0, rate = 9, maxAlive = 14,
      lifeMin = 600, lifeMax = 1000,
      offsetY = -6, shape = 'circle', areaW = 18, areaH = 10,
      direction = 0, spread = 24, speedMin = 8, speedMax = 18,
      sizeMin = 5, sizeMax = 11, sizeEnd = 0.2,
      color = '#fff6cc', colorEnd = '#ffb020',
      spinMin = -90, spinMax = 90,
      fadeIn = 0.15, fadeOut = 0.45 },
  }
})

-- ------------------------------------------------------------------
-- aury: stale kolko wokol postaci
-- ------------------------------------------------------------------

-- Jedna czastka z tekstura pierscienia, przyklejona do postaci. Zadnego ruchu,
-- zadnej zmiany rozmiaru - kolko wyglada tak samo przez caly czas. Zyje godzine,
-- czyli praktycznie do PARTICLES.stop(tag).
register({
  name = 'aura_ring',
  emitters = {
    { name = 'ring', texture = 'ring', follow = true,
      duration = 0, rate = 0, burst = 1, maxAlive = 1,
      lifeMin = 3600000, lifeMax = 3600000,
      offsetY = 0, shape = 'point',
      speedMin = 0, speedMax = 0,
      sizeMin = 46, sizeMax = 46, sizeEnd = 1,
      color = '#bfe4ff',
      -- 0.0002 zycia to ~0.7 s: kolko wchodzi miekko i juz nie gasnie
      opacity = 0.55, fadeIn = 0.0002, fadeOut = 0 },
  }
})

-- To samo kolko, ale pulsujace co 1.2 s - pokazuje, do czego jest "interval".
register({
  name = 'aura_pulse',
  loop = true,
  interval = 1200,
  emitters = {
    { name = 'wave', texture = 'ring', follow = true,
      duration = 30, rate = 0, burst = 1, maxAlive = 3,
      lifeMin = 900, lifeMax = 900,
      offsetY = 0, shape = 'point',
      speedMin = 0, speedMax = 0,
      sizeMin = 18, sizeMax = 18, sizeEnd = 3.2,
      color = '#e4f6ff', colorEnd = '#2f6ad0',
      opacity = 0.8, fadeIn = 0.05, fadeOut = 0.7 },
  }
})

-- Zlote kolo pod nogami dla czaru Holy Aura (spells/scripts/attack/holy_aura.lua).
-- To samo, co aura_ring, tylko szersze (110 px to mniej wiecej kratka w kazda
-- strone, czyli tyle, ile siega obrazenia czaru) i w kolorze swietym. Wartosci
-- wprost z edytora (Ctrl+Alt+P).
register({
  name = 'holy_aura',
  emitters = {
    { name = 'ring', texture = 'ring', follow = true,
      duration = 0, rate = 0, burst = 1, maxAlive = 1,
      lifeMin = 3600000, lifeMax = 3600000,
      offsetX = -10, offsetY = -10, shape = 'circle', areaW = 0, areaH = 0,
      direction = 0, spread = 360, speedMin = 0, speedMax = 0,
      sizeMin = 110, sizeMax = 110, sizeEnd = 1,
      color = '#ffb020',
      opacity = 0.55, fadeIn = 0, fadeOut = 0 },
  }
})

-- Void Orb Spell (server: spells/scripts/attack/void_orb.lua): pocisk z czarnej kuli efektu
-- runicznego 65 w potwora. Leci po kotwicy lotu (from/to przypiete do stworow), wiec emitery
-- maja offset 0 - miejsce startu i celu podaje serwer (fromOffset / toOffset). Czas emisji
-- nadpisuje serwer (duration = czas przelotu). Barwy jak odlamki krazace wokol postaci.
register({
  name = 'void_orb_bolt',
  emitters = {
    { name = 'trail', texture = 'spark', follow = false,
      duration = 400, rate = 110, maxAlive = 70,
      lifeMin = 220, lifeMax = 380,
      offsetX = 0, offsetY = 0, shape = 'circle', areaW = 5, areaH = 5,
      direction = 0, spread = 360, speedMin = 0, speedMax = 14,
      sizeMin = 6, sizeMax = 10, sizeEnd = 0.15,
      color = '#d9b8ff', colorEnd = '#5a1ec8',
      spinMin = -240, spinMax = 240,
      fadeIn = 0, fadeOut = 0.7 },
    { name = 'halo', texture = 'glow', follow = true,
      duration = 400, rate = 45, maxAlive = 8,
      lifeMin = 70, lifeMax = 100,
      offsetX = 0, offsetY = 0, shape = 'point',
      speedMin = 0, speedMax = 0,
      sizeMin = 20, sizeMax = 24, sizeEnd = 0.8,
      color = '#9a55ff',
      opacity = 0.75, fadeIn = 0, fadeOut = 0.5 },
    { name = 'head', texture = 'dot', follow = true,
      duration = 400, rate = 45, maxAlive = 8,
      lifeMin = 70, lifeMax = 100,
      offsetX = 0, offsetY = 0, shape = 'point',
      speedMin = 0, speedMax = 0,
      sizeMin = 7, sizeMax = 8, sizeEnd = 0.9,
      color = '#f6ecff',
      fadeIn = 0, fadeOut = 0.4 },
  }
})

-- Tornado (server: spells/scripts/attack/tornado_test.lua): wir lecacy z postaci w cel. Jedna
-- czastka na kotwicy lotu, rysowana klatkami efektu 969 puszczonego od tylu (tekstura-animacja
-- tornado_grow, engine.lua ANIM_SHEETS) - zaczyna jako maly klab i rozwija sie do pelnych 5x5
-- kratek dokladnie przy celu. Zycie czastki = czas lotu ustawiany przez serwer (TRAVEL).
register({
  name = 'tornado_grow',
  emitters = {
    { name = 'vortex', texture = 'tornado_grow', follow = true, smooth = false,
      duration = 50, rate = 0, burst = 1, maxAlive = 1,
      lifeMin = 1000, lifeMax = 1000,
      offsetX = 0, offsetY = 0, shape = 'point',
      speedMin = 0, speedMax = 0,
      sizeMin = 160, sizeMax = 160, sizeEnd = 1,
      color = '#ffffff',
      fadeIn = 0, fadeOut = 0.08 },
  }
})

-- Trafienie pocisku Void Orb: fioletowy rozprysk na celu (offset -8: srodek sprite'a, nie kratki).
register({
  name = 'void_orb_hit',
  emitters = {
    { name = 'shards', texture = 'spark', follow = false,
      duration = 50, rate = 0, burst = 16, maxAlive = 30,
      lifeMin = 180, lifeMax = 380,
      offsetX = -8, offsetY = -8, shape = 'circle', areaW = 8, areaH = 8,
      directionMode = 'outward', spread = 50, speedMin = 60, speedMax = 140,
      drag = 5,
      sizeMin = 5, sizeMax = 11, sizeEnd = 0.2,
      color = '#e6d0ff', colorEnd = '#5a1ec8',
      spinMin = -300, spinMax = 300,
      fadeOut = 0.6 },
    { name = 'flash', texture = 'glow', follow = false,
      duration = 30, rate = 0, burst = 1, maxAlive = 2,
      lifeMin = 200, lifeMax = 200,
      offsetX = -8, offsetY = -8, shape = 'point',
      speedMin = 0, speedMax = 0,
      sizeMin = 34, sizeMax = 34, sizeEnd = 0.5,
      color = '#8a45ff',
      opacity = 0.8, fadeIn = 0.1, fadeOut = 0.8 },
  }
})

-- Punkt wyjscia dla nowego efektu w edytorze.
register({
  name = 'blank',
  emitters = {
    { name = 'emitter', texture = 'dot', duration = 600, rate = 60,
      lifeMin = 500, lifeMax = 900,
      shape = 'circle', areaW = 20, areaH = 20,
      directionMode = 'outward', spread = 360, speedMin = 20, speedMax = 50,
      sizeMin = 8, sizeMax = 14, sizeEnd = 0.4,
      color = '#ffffff' },
  }
})

-- ------------------------------------------------------------------
-- dostep i zapis
-- ------------------------------------------------------------------

function ParticleEffects.get(name)
  return userEffects[name] or builtin[name]
end

function ParticleEffects.isBuiltIn(name)
  return builtin[name] ~= nil
end

function ParticleEffects.isModified(name)
  return userEffects[name] ~= nil
end

--- Nazwy efektow: najpierw wbudowane w kolejnosci z pliku, potem wlasne.
function ParticleEffects.list()
  local names, seen = {}, {}
  for _, name in ipairs(builtinOrder) do
    names[#names + 1] = name
    seen[name] = true
  end
  local extra = {}
  for name in pairs(userEffects) do
    if not seen[name] then extra[#extra + 1] = name end
  end
  table.sort(extra)
  for _, name in ipairs(extra) do names[#names + 1] = name end
  return names
end

--- Glebokie kopiowanie - edytor nie ma grzebac w tablicy wbudowanej.
function ParticleEffects.copy(value)
  if type(value) ~= 'table' then return value end
  local copy = {}
  for key, item in pairs(value) do
    copy[key] = ParticleEffects.copy(item)
  end
  return copy
end

function ParticleEffects.save(name, def)
  def = ParticleEffects.copy(def)
  def.name = name
  userEffects[name] = def
  ParticleEffects.saveUser()
end

--- Kasuje wlasna wersje efektu. Wbudowany wraca do postaci z tego pliku.
function ParticleEffects.remove(name)
  userEffects[name] = nil
  ParticleEffects.saveUser()
end

function ParticleEffects.saveUser()
  if not modules.client_profiles then return end
  local path = modules.client_profiles.getSettingsFilePath(SETTINGS_FILE)
  local list = {}
  for _, def in pairs(userEffects) do
    list[#list + 1] = def
  end
  local ok, result = pcall(function() return json.encode({effects = list}, 2) end)
  if not ok then
    g_logger.error('[particles] nie udalo sie zapisac efektow: ' .. tostring(result))
    return
  end
  g_resources.writeFileContents(path, result)
end

function ParticleEffects.loadUser()
  userEffects = {}
  if not modules.client_profiles then return end
  local path = modules.client_profiles.getSettingsFilePath(SETTINGS_FILE)
  if not g_resources.fileExists(path) then return end
  local ok, data = pcall(function()
    return json.decode(g_resources.readFileContents(path))
  end)
  if not ok or type(data) ~= 'table' then
    g_logger.error('[particles] particles.json jest uszkodzony, pomijam')
    return
  end
  for _, def in ipairs(data.effects or {}) do
    if type(def) == 'table' and def.name then
      userEffects[def.name] = def
    end
  end
end
