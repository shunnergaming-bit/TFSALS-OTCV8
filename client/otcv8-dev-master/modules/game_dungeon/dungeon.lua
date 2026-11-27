local OPCODE = 68
local panel
local stone
local stoneSession
local stoneCompactWidth
local function showMapDetails(visible)
 if not stone then return end
 local extra=visible and (stone.leftHalf:getWidth()+24) or 0
 stone:setWidth(stoneCompactWidth+extra)
 stone.rightHalf:setVisible(visible)
 stone.divider:setVisible(visible)
 stone.details:setVisible(visible)
end
local function sendStone(action, extra)
 local protocol=g_game.getProtocolGame()
 if not protocol or not stoneSession then return end
 local data=extra or {}; data.action=action; data.session=stoneSession
 protocol:sendExtendedOpcode(OPCODE,json.encode(data))
end
function closeStone()
 sendStone('cancel')
 if stone then stone:destroy(); stone=nil end
 stoneSession=nil
end
function enterStone()
 if not stone or not stone.enterButton:isEnabled() then return end
 stone.enterButton:setEnabled(false)
 sendStone('enter')
end
local function dropMap(slot, source, mousePos)
 local item=source and source.currentDragThing
 if not item or not item:isItem() then return false end
 local pos=item:getPosition()
 stone.enterButton:setEnabled(false)
 slot:setItemId(0)
 showMapDetails(false)
 stone.mapName:setText('Checking map...')
 stone.mapName:setColor('#dddddd')
 stone.details:setText('Map modifiers will appear here.')
 stone.notice:setText('The map is consumed when four portals open.')
 sendStone('pick',{x=pos.x,y=pos.y,z=pos.z})
 return true
end
local function stoneMessage(data)
 if data.action=='openStone' then
  closeStone()
  stoneSession=data.session
  -- Modeless: the inventory must remain usable while dragging a map.
  stone=g_ui.loadUI('stone',modules.game_interface.getRootPanel())
  stoneCompactWidth=stone:getWidth()
  stone.leftHalf:setWidth(stoneCompactWidth-stone:getPaddingLeft()-stone:getPaddingRight())
  showMapDetails(false)
  stone.mapSlot.onDrop=dropMap
  stone.onEnter=enterStone
  stone:show(); stone:raise(); stone:focus()
  return true
 end
 if data.action~='stoneMap' and data.action~='stoneError' and data.action~='stoneRetry' and data.action~='closeStone' then return false end
 if not stone or data.session~=stoneSession then return true end
 if data.action=='closeStone' then
  stoneSession=nil; closeStone()
 elseif data.action=='stoneMap' then
  stone.mapSlot:setItemId(data.clientId)
  stone.mapSlot:getItem():setCustomAttribute(1, data.frameCode or 0)
  refreshItemFrame(stone.mapSlot)
  stone.mapName:setText(data.name)
  stone.mapName:setColor(data.color)
  stone.notice:setText('The map is consumed when four portals open.')
  local lines=data.lines or {}
  stone.details:setText(table.concat(lines,'\n'))
  showMapDetails(true)
  stone.enterButton:setEnabled(true)
 elseif data.action=='stoneRetry' then
  stone.enterButton:setEnabled(true)
 else
  stone.mapSlot:setItemId(0)
  showMapDetails(false)
  stone.mapName:setText('No map selected')
  stone.mapName:setColor('#dddddd')
  stone.notice:setText(data.message or 'Choose a dungeon map.')
  stone.details:setText('Map modifiers will appear here.')
  stone.enterButton:setEnabled(false)
 end
 return true
end
function hide()
 closeStone()
 if panel then panel:hide() end
end
function onOpcode(protocol, opcode, buffer)
 local ok, data = pcall(json.decode, buffer)
 if not ok or type(data) ~= 'table' then return end
 if stoneMessage(data) then return end
 if data.action ~= 'status' then
  if panel then panel:hide() end
  return
 end
 if not panel then panel = g_ui.loadUI('dungeon', modules.game_interface.getMapPanel()) end
 panel:setBorderColor(data.color or '#c8c8c8')
 panel.title:setText(data.name)
 panel.title:setColor(data.color or '#dddddd')
 panel.difficulty:setText('Difficulty: ' .. data.difficulty)
 local seconds = math.max(0, tonumber(data.seconds) or 0)
 panel.timer:setText(string.format('Exit in: %02d:%02d', math.floor(seconds/60), seconds%60))
 panel.entries:setText('Chances left: ' .. data.remaining .. ' / 4')
 panel.progress:setPercent(data.kills * 100 / math.max(1, data.goal))
 panel.progress:setText('Boss: ' .. data.kills .. ' / ' .. data.goal)
 panel.guardian:setText(data.guardian .. (data.kills > 0 and '  0 / 1' or '  1 / 1'))
 panel.boss:setText(data.boss .. (data.stage == 'guardian' and '  Locked' or '  Active'))
 local lines = {}
 for i, line in ipairs(data.affixes or {}) do
  if i >= 3 then lines[#lines+1] = line end
 end
 panel.affixes:setText(table.concat(lines, '\n'))
 panel:show()
end
function init()
 initMapFrames()
 ProtocolGame.registerExtendedOpcode(OPCODE, onOpcode)
 connect(g_game, {onGameEnd=hide})
end
function terminate()
 terminateMapFrames()
 ProtocolGame.unregisterExtendedOpcode(OPCODE)
 disconnect(g_game, {onGameEnd=hide})
 if panel then panel:destroy(); panel=nil end
end
