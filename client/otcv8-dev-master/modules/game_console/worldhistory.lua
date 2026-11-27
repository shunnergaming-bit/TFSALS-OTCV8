-- Keep received World messages across logout and client restarts.
WorldHistory = { entries = {}, key = nil, limit = 100 }

local function decodeEntries(encoded)
  if type(encoded) ~= 'string' then return {} end
  local ok, entries = pcall(json.decode, encoded)
  if not ok or type(entries) ~= 'table' then return {} end
  local valid = {}
  for _, entry in ipairs(entries) do
    if type(entry) == 'table' and type(entry.text) == 'string'
        and type(entry.color) == 'string' and type(entry.time) == 'string' then
      table.insert(valid, entry)
    end
  end
  return valid
end

function WorldHistory.load(world)
  WorldHistory.key = tostring(#world) .. ':' .. world
  local histories = g_settings.getNode('worldChatHistoryShared') or {}
  local encoded = histories[WorldHistory.key]
  WorldHistory.entries = decodeEntries(encoded)
  if encoded == nil then
    -- Import every character's old history on this world, even if another
    -- character is the first one to log in after updating the client.
    local legacy = g_settings.getNode('worldChatHistory') or {}
    local keys = {}
    for key in pairs(legacy) do
      if key:sub(1, #WorldHistory.key) == WorldHistory.key then
        table.insert(keys, key)
      end
    end
    table.sort(keys)
    local imported = {}
    for _, key in ipairs(keys) do
      local occurrences = {}
      for _, entry in ipairs(decodeEntries(legacy[key])) do
        local signature = json.encode({entry.text, entry.color, entry.time, entry.name or ''})
        occurrences[signature] = (occurrences[signature] or 0) + 1
        if occurrences[signature] > (imported[signature] or 0) then
          table.insert(WorldHistory.entries, entry)
          imported[signature] = occurrences[signature]
        end
      end
    end
  end
  while #WorldHistory.entries > WorldHistory.limit do
    table.remove(WorldHistory.entries, 1)
  end
  -- Save even an empty history so Clear Messages never imports old data again.
  WorldHistory.save()
end

function WorldHistory.save()
  if not WorldHistory.key then return end
  local histories = g_settings.getNode('worldChatHistoryShared') or {}
  histories[WorldHistory.key] = json.encode(WorldHistory.entries)
  g_settings.setNode('worldChatHistoryShared', histories)
end

function WorldHistory.append(text, color, name, time)
  table.insert(WorldHistory.entries, {text = text, color = color, name = name, time = time})
  while #WorldHistory.entries > WorldHistory.limit do
    table.remove(WorldHistory.entries, 1)
  end
  WorldHistory.save()
end

function WorldHistory.clear()
  WorldHistory.entries = {}
  WorldHistory.save()
  g_settings.save()
end
