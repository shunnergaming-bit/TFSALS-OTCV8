local OPCODE = 69
local pending = {}
local cache = {}
local flushEvent
local startEvent

local function flush()
  flushEvent = nil
  local protocol = g_game.getProtocolGame()
  if not protocol or not g_game.isOnline() then pending = {}; return end
  local ids = {}
  for id in pairs(pending) do
    ids[#ids + 1] = id
    if #ids == 64 then
      protocol:sendExtendedOpcode(OPCODE, json.encode({ids = ids}))
      ids = {}
    end
  end
  pending = {}
  if #ids > 0 then protocol:sendExtendedOpcode(OPCODE, json.encode({ids = ids})) end
end

local function onAppear(creature)
  if creature:isNpc() then
    creature:setTitle('NPC', 'verdana-11px-rounded', '#3399ff')
    return
  end
  if not creature:isPlayer() then return end
  -- Floor changes make the same player appear again. Keep the last
  -- authoritative value visible while the server refresh is pending; clearing
  -- it here made titles blink for roughly one request round trip on stairs.
  local saved = cache[creature:getId()]
  if saved and saved.name == creature:getName() then
    if saved.title == '' then creature:clearTitle()
    else creature:setTitle(saved.title, 'verdana-11px-rounded', saved.color) end
  else
    creature:clearTitle()
  end
  pending[creature:getId()] = true
  if not flushEvent then flushEvent = scheduleEvent(flush, 100) end
end

local function onOpcode(protocol, opcode, buffer)
  local ok, data = pcall(json.decode, buffer)
  if not ok or type(data) ~= 'table' or type(data.id) ~= 'number'
      or type(data.title) ~= 'string' or #data.title > 48
      or data.title:find('[%c]') or type(data.color) ~= 'string'
      or not data.color:match('^#%x%x%x%x%x%x$') then return end
  local creature = g_map.getCreatureById(data.id)
  if not creature or not creature:isPlayer() or creature:getName() ~= data.name then return end
  cache[data.id] = {name = data.name, title = data.title, color = data.color}
  if data.title == '' then creature:clearTitle()
  else creature:setTitle(data.title, 'verdana-11px-rounded', data.color) end
end

local function clear()
  if flushEvent then removeEvent(flushEvent); flushEvent = nil end
  if startEvent then removeEvent(startEvent); startEvent = nil end
  pending = {}
  cache = {}
end

local function onStart()
  clear()
  startEvent = scheduleEvent(function()
    startEvent = nil
    local player = g_game.getLocalPlayer()
    if player then
      for _, creature in ipairs(g_map.getSpectators(player:getPosition(), true)) do
        onAppear(creature)
      end
      onAppear(player)
    end
  end, 200)
end

function init()
  ProtocolGame.registerExtendedOpcode(OPCODE, onOpcode)
  connect(Creature, {onAppear = onAppear})
  connect(g_game, {onGameStart = onStart, onGameEnd = clear})
  if g_game.isOnline() then onStart() end
end

function terminate()
  clear()
  disconnect(Creature, {onAppear = onAppear})
  disconnect(g_game, {onGameStart = onStart, onGameEnd = clear})
  ProtocolGame.unregisterExtendedOpcode(OPCODE)
  local player = g_game.getLocalPlayer()
  if player then
    for _, creature in ipairs(g_map.getSpectators(player:getPosition(), true)) do
      if creature:isPlayer() or creature:isNpc() then creature:clearTitle() end
    end
  end
end
