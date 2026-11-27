-- Efekty na ziemi i celownik czarow (notes/24-efekty-runiczne.md). Serwer: lib/core/groundfx.lua, opcode 73.
--
--   * efekty przypiete do kafli (strefy sztandarow): g_map.addBottomEffect / clearBottomEffects -
--     rysowane pod postaciami i przedmiotami, barwione, trwaja do odwolania. Wymaga nowego exe;
--     na starszym te wiadomosci sa pomijane (strefa dziala, tylko jej nie widac).
--   * jednorazowe efekty barwione: g_map.addColoredEffect (starszy exe: zwykly efekt bez barwy),
--   * celownik: pierscien zasiegu przy kursorze; klik lewym odsyla kratke, inny przycisk anuluje
--     (sam znika po 10 s). Bez skrotu Esc: g_keyboard trzyma jedno wiazanie na klawisz i widget,
--     wiec podpiecie sie tu zdejmowaloby Esc innym modulom.

local OPCODE = 73
local SPRITE_SIZE = 32
local AIM_TIMEOUT = 10000

local touched = {}   -- "x,y,z" -> pozycja kafla, na ktorym postawilismy efekt (do sprzatania)
local aim = nil      -- {key = , size = , ring = , grabber = , event = , timeout = }

local function supported()
  return g_map.addBottomEffect ~= nil and g_map.clearBottomEffects ~= nil
end

local function int(value, min, max)
  value = tonumber(value)
  if not value or value ~= math.floor(value) or value < min or value > max then return nil end
  return value
end

local function color(value)
  if type(value) == 'string' and value:match('^#%x%x%x%x%x%x$') then return value end
  return ''
end

-- Lista {x1, y1, x2, y2, ...} + wspolne z -> wywolanie fn(pozycja) dla kazdej poprawnej kratki.
local function eachTile(data, fn)
  local z = int(data.z, 0, 15)
  if not z or type(data.l) ~= 'table' then return end
  local count = math.min(#data.l, 400)
  for i = 1, count - 1, 2 do
    local x, y = int(data.l[i], 0, 65534), int(data.l[i + 1], 0, 65534)
    if x and y then
      fn({x = x, y = y, z = z})
    end
  end
end

local function onReplace(data)
  if not supported() then return end
  local owner, effect = int(data.o, 1, 2147483647), int(data.e, 1, 65535)
  if not owner or not effect then return end
  local ox, oy = int(data.ox, -128, 128) or 0, int(data.oy, -128, 128) or 0
  local tint, deep, loop = color(data.c), data.d == 1, data.lp == 1
  eachTile(data, function(pos)
    g_map.clearBottomEffects(pos, owner)
    g_map.addBottomEffect(pos, effect, owner, ox, oy, tint, deep, loop)
    touched[pos.x .. ',' .. pos.y .. ',' .. pos.z] = pos
  end)
end

local function onClear(data)
  if not supported() then return end
  local owner = int(data.o, 1, 2147483647)
  if not owner then return end
  eachTile(data, function(pos)
    g_map.clearBottomEffects(pos, owner)
  end)
end

local function onEffect(data)
  local effect = int(data.e, 1, 65535)
  if not effect then return end
  local ox, oy = int(data.ox, -128, 128) or 0, int(data.oy, -128, 128) or 0
  local tint = color(data.c)
  eachTile(data, function(pos)
    if g_map.addColoredEffect then
      g_map.addColoredEffect(pos, effect, tint, ox, oy)
    else
      local thing = Effect.create()
      thing:setId(effect)
      g_map.addThing(thing, pos)
    end
  end)
end

-- ------------------------------------------------------------------
-- celownik
-- ------------------------------------------------------------------

local function mapPanel()
  return modules.game_interface and modules.game_interface.getMapPanel() or nil
end

-- Ile pikseli ekranu ma jedna kratka (tak samo liczy game_particles).
local function tileScreenSize(panel)
  local dimension = panel:getVisibleDimension()
  local rect = panel:getPaddingRect()
  local tsX = (rect.width - 2) / math.max(1, dimension.width)
  local tsY = (rect.height - 2) / math.max(1, dimension.height)
  return math.max(8, math.min(tsX, tsY))
end

local function sendAim(key, pos)
  local protocol = g_game.getProtocolGame()
  if not protocol or not g_game.isOnline() then return end
  if pos then
    protocol:sendExtendedOpcode(OPCODE, json.encode({a = 'aim', s = key, x = pos.x, y = pos.y, z = pos.z}))
  else
    protocol:sendExtendedOpcode(OPCODE, json.encode({a = 'aim', s = key, cancel = true}))
  end
end

local function stopAim(pos)
  local state = aim
  if not state then return end
  aim = nil
  removeEvent(state.event)
  removeEvent(state.timeout)
  if state.grabber and not state.grabber:isDestroyed() then
    state.grabber:ungrabMouse()
    state.grabber:destroy()
  end
  if state.ring and not state.ring:isDestroyed() then
    state.ring:destroy()
  end
  g_mouse.popCursor('target')
  sendAim(state.key, pos)
end

local function moveRing()
  if not aim then return end
  local panel = mapPanel()
  if not panel then return end
  local size = math.floor(tileScreenSize(panel) * aim.size)
  local mouse = g_window.getMousePosition()
  aim.ring:setSize({width = size, height = size})
  aim.ring:setPosition({x = mouse.x - math.floor(size / 2), y = mouse.y - math.floor(size / 2)})
end

local function startAim(key, size)
  if type(key) ~= 'string' or #key > 64 then return end
  size = int(size, 1, 15) or 5
  if aim then stopAim(nil) end
  local panel = mapPanel()
  if not panel or g_ui.isMouseGrabbed() then
    sendAim(key, nil)
    return
  end

  local root = modules.game_interface.getRootPanel()
  local ring = g_ui.createWidget('UIWidget', root)
  ring:setImageSource('/images/crosshair/spell/ring')
  ring:setPhantom(true)
  ring:setFocusable(false)
  ring:raise()

  local grabber = g_ui.createWidget('UIWidget', root)
  grabber:setFocusable(false)
  grabber:setSize({width = 1, height = 1})
  grabber.onMouseRelease = function(self, mousePos, mouseButton)
    local target = nil
    if mouseButton == MouseLeftButton then
      local current = mapPanel()
      local tile = current and current:containsPoint(mousePos) and current:getTile(mousePos) or nil
      target = tile and tile:getPosition() or nil
    end
    stopAim(target)
    return true
  end

  aim = {key = key, size = size, ring = ring, grabber = grabber}
  grabber:grabMouse()
  g_mouse.pushCursor('target')
  moveRing()
  aim.event = cycleEvent(moveRing, 30)
  aim.timeout = scheduleEvent(function() stopAim(nil) end, AIM_TIMEOUT)
end

-- ------------------------------------------------------------------

local function onOpcode(protocol, opcode, buffer)
  local ok, data = pcall(json.decode, buffer)
  if not ok or type(data) ~= 'table' then return end
  if data.a == 'replace' then
    onReplace(data)
  elseif data.a == 'clear' then
    onClear(data)
  elseif data.a == 'fx' then
    onEffect(data)
  elseif data.a == 'aim' then
    startAim(data.s, data.size)
  end
end

local function onGameEnd()
  if aim then
    local state = aim
    aim = nil
    removeEvent(state.event)
    removeEvent(state.timeout)
    if state.grabber and not state.grabber:isDestroyed() then state.grabber:destroy() end
    if state.ring and not state.ring:isDestroyed() then state.ring:destroy() end
    g_mouse.popCursor('target')
  end
  if supported() then
    for _, pos in pairs(touched) do
      g_map.clearBottomEffects(pos, 0)
    end
  end
  touched = {}
end

function init()
  ProtocolGame.registerExtendedOpcode(OPCODE, onOpcode)
  connect(g_game, {onGameEnd = onGameEnd})
end

function terminate()
  ProtocolGame.unregisterExtendedOpcode(OPCODE)
  disconnect(g_game, {onGameEnd = onGameEnd})
  onGameEnd()
end
