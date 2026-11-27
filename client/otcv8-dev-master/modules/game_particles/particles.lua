--- game_particles - efekty czastek klienta.
---
--- Modul sklada sie z trzech czesci:
---   engine.lua  - symulacja i rysowanie (ParticleEngine)
---   effects.lua - biblioteka efektow (ParticleEffects)
---   editor.lua  - edytor w grze (Ctrl+Alt+P)
--- Ten plik to spoiwo: cykl zycia modulu, opcode 70 i API dla innych modulow.
---
--- Jak tego uzyc z serwera (data/lib/core/particles.lua):
---   Particles.playOnCreature(player, 'heal_sparkles')
---   Particles.playAt(position, 'fire_burst')
---   Particles.playOnCreature(player, 'fire_aura', {loop = true, tag = 'burning'})
---   Particles.stop(player, 'burning')
---
--- Jak tego uzyc z innego modulu klienta:
---   modules.game_particles.playOnCreature(creatureId, 'ice_nova')

local OPCODE = 70

-- efekty puszczone z tagiem: tag -> id efektu w silniku. Serwer gasi petle
-- po tagu, bo nie zna id nadanego po stronie klienta.
local tagged = {}

-- Guzik w pasku (game_buttons sortuje po index; Skills ma 1, wiec 0 stawia nas
-- na lewo od niego). front = true ustawia to samo, gdyby guziki zostaly w gornym menu.
local BUTTON_INDEX = 0
local editorButton = nil

local TEXTURES = {
  'dot', 'glow', 'spark', 'star', 'ring', 'square',
  'smoke', 'flame', 'shard', 'snow', 'bubble'
}

-- Arkusze obrotow (client/make-particles.py). Emiter z obrotem siega po nie
-- zamiast po zwykla teksture - patrz SPIN_SHEETS w engine.lua.
local SPIN_TEXTURES = {
  'star', 'shard', 'snow', 'spark', 'square', 'flame', 'bubble'
}

function init()
  g_ui.importStyle('particles')
  ParticleEffects.loadUser()
  connect(g_game, {onGameStart = onGameStart, onGameEnd = onGameEnd})
  ProtocolGame.registerExtendedOpcode(OPCODE, onExtendedOpcode)
  g_keyboard.bindKeyDown('Ctrl+Alt+P', toggleEditor)
  if modules.client_topmenu then
    editorButton = modules.client_topmenu.addRightGameToggleButton('particleEditorButton',
      tr('Particle Editor') .. ' (Ctrl+Alt+P)', '/images/topbuttons/particles',
      toggleEditor, true, BUTTON_INDEX)
  end
  ParticleEditor.init()
  if g_game.isOnline() then
    onGameStart()
  end
end

function terminate()
  disconnect(g_game, {onGameStart = onGameStart, onGameEnd = onGameEnd})
  ProtocolGame.unregisterExtendedOpcode(OPCODE)
  g_keyboard.unbindKeyDown('Ctrl+Alt+P')
  ParticleEditor.terminate()
  ParticleEngine.destroy()
  if editorButton and not editorButton:isDestroyed() then
    editorButton:destroy()
  end
  editorButton = nil
  tagged = {}
end

--- Edytor woła to po kazdym otwarciu i zamknieciu - guzik ma swiecic tak jak
--- reszta guzikow okien (Skills, Battle).
function updateEditorButton()
  if editorButton and not editorButton:isDestroyed() then
    editorButton:setOn(ParticleEditor.isVisible())
  end
end

function onGameStart()
  -- Tekstury wczytujemy z gory: pierwszy efekt w walce nie ma zacinac klienta.
  for _, texture in ipairs(TEXTURES) do
    g_textures.preload(ParticleEngine.texturePath(texture))
  end
  for _, texture in ipairs(SPIN_TEXTURES) do
    g_textures.preload(ParticleEngine.texturePath(texture .. '_spin'))
  end
  -- Warstwy tu NIE tworzymy. Logowanie to i tak moment, w ktorym caly interfejs
  -- sie przelicza; dokladanie wtedy widgetu tylko dorzuca do tej kaskady.
  -- Powstanie sama przy pierwszym efekcie (ParticleEngine.play).
end

function onGameEnd()
  tagged = {}
  ParticleEngine.destroy()
  ParticleEditor.hide()
end

-- ------------------------------------------------------------------
-- API dla innych modulow
-- ------------------------------------------------------------------

--- Efekt na stworze (idzie za nim, takze gdy chodzi).
--- creature: Creature albo id stwora.
function playOnCreature(creature, effect, opts)
  if type(creature) == 'number' then
    creature = g_map.getCreatureById(creature)
  end
  if not creature then return nil end
  return ParticleEngine.play(effect, {creature = creature}, opts)
end

--- Efekt na kratce.
function playAt(position, effect, opts)
  if not position or not position.x then return nil end
  return ParticleEngine.play(effect, {position = position}, opts)
end

--- Efekt lecacy z kratki na kratke (pocisk, smuga za strzala).
--- ends (opcjonalne): {fromId, toId = id stwora, fromOffset, toOffset = {x, y} w px mapy} -
--- konce lotu przypiete do stworow zamiast do kratek (pocisk z kuli nad postacia w potwora).
function playPath(from, to, travel, effect, opts, ends)
  if not from or not to then return nil end
  local anchor = {from = from, to = to, travel = travel}
  if type(ends) == 'table' then
    anchor.fromCreatureId = tonumber(ends.fromId)
    anchor.toCreatureId = tonumber(ends.toId)
    if type(ends.fromOffset) == 'table' then anchor.fromOffset = ends.fromOffset end
    if type(ends.toOffset) == 'table' then anchor.toOffset = ends.toOffset end
  end
  return ParticleEngine.play(effect, anchor, opts)
end

function stop(id, hard)
  return ParticleEngine.stop(id, hard)
end

function stopAll(hard)
  tagged = {}
  return ParticleEngine.stopAll(hard)
end

function getEngine()
  return ParticleEngine
end

function getEffects()
  return ParticleEffects
end

function getTextures()
  return TEXTURES
end

function toggleEditor()
  ParticleEditor.toggle()
end

-- ------------------------------------------------------------------
-- opcode 70
-- ------------------------------------------------------------------

--- Serwer -> klient. Format:
---   {effect = "fire_burst", pos = {x,y,z}}            efekt na kratce
---   {effect = "heal_sparkles", id = <id stwora>}      efekt na stworze
---   {effect = "arrow_trail", from = {..}, to = {..}, travel = 400}
---     + fromId / toId (id stworow) i fromOffset / toOffset ({x, y} w px mapy): lot od stwora do stwora
---   {action = "stop", tag = "burning"}                gasi petle po tagu
--- Pola dodatkowe: loop (bool), duration (ms), tag (string).
function onExtendedOpcode(protocol, opcode, buffer)
  local status, data = pcall(function() return json.decode(buffer) end)
  if not status or type(data) ~= 'table' then
    g_logger.error('[particles] zly pakiet opcode ' .. OPCODE)
    return
  end

  if data.action == 'stop' then
    if data.tag and tagged[data.tag] then
      ParticleEngine.stop(tagged[data.tag], data.hard)
      tagged[data.tag] = nil
    elseif data.all then
      stopAll(data.hard)
    end
    return
  end

  if not data.effect then return end
  if not ParticleEffects.get(data.effect) then
    g_logger.warning('[particles] nieznany efekt: ' .. tostring(data.effect))
    return
  end

  local opts = {loop = data.loop, duration = data.duration}
  local id
  if data.id then
    id = playOnCreature(data.id, data.effect, opts)
  elseif data.from and data.to then
    id = playPath(data.from, data.to, data.travel, data.effect, opts, data)
  elseif data.pos then
    id = playAt(data.pos, data.effect, opts)
  end

  if id and data.tag then
    -- ten sam tag drugi raz: stara petla gasnie, zeby sie nie mnozyly
    if tagged[data.tag] then
      ParticleEngine.stop(tagged[data.tag], true)
    end
    tagged[data.tag] = id
  end
end
