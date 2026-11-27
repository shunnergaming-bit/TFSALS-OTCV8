local stone = Action()
function stone.onUse(player, item, fromPosition, target, toPosition, isHotkey)
 if item:getPosition()~=DUNGEON.stone then return false end
 DUNGEON.choose(player)
 return true
end
stone:id(DUNGEON.stoneId)
stone:register()

local map = Action()
function map.onUse(player, item, fromPosition, target, toPosition, isHotkey)
 DUNGEON.choose(player,item)
 return true
end
for _,id in ipairs(DUNGEON.mapIds) do map:id(id) end
map:register()

local portal = MoveEvent()
portal:type('stepin')
function portal.onStepIn(creature, item, position, fromPosition)
 if creature:isPlayer() then DUNGEON.enter(creature,item,fromPosition)
 else creature:teleportTo(fromPosition,true) end
 return true
end
portal:aid(DUNGEON.portalAid)
portal:register()

local health=CreatureEvent('DungeonMonsterHealth')
health.onHealthChange=DUNGEON.monsterHealth
health:register()
local death=CreatureEvent('DungeonMonsterDeath')
death.onDeath=DUNGEON.monsterDeath
death:register()
local playerDeath=CreatureEvent('DungeonPlayerDeath')
playerDeath.onDeath=DUNGEON.playerDeath
playerDeath:register()
local login=CreatureEvent('DungeonLogin')
login.onLogin=DUNGEON.login
login:register()
local logout=CreatureEvent('DungeonLogout')
logout.onLogout=DUNGEON.logout
logout:register()
local shutdown=GlobalEvent('DungeonShutdown')
function shutdown.onShutdown() DUNGEON.close(nil,true); return true end
shutdown:register()

local talk=TalkAction('/dmap')
function talk.onSay(player,words,param)
 if not player:getGroup():getAccess() then return true end
 local kind,tier=param:match('^(%S+)%s*(%S*)')
 local id
 for mapId,map in pairs(DUNGEON.maps) do
  if (kind or 'aquatic'):lower()==map.name:lower() or tonumber(kind)==mapId then id=mapId; break end
 end
 if not id then player:sendCancelMessage('Maps: Aquatic, Infernal, Frozen, Toxic, Necrotic, Storm, Ancient, Abyssal.'); return false end
 local difficulty
 if tier and tier~='' then
  for index,name in ipairs(DUNGEON.difficulty) do
   if name:lower()==tier:lower() then difficulty=index-1; break end
  end
  if difficulty==nil then player:sendCancelMessage('Usage: /dmap <map name or ID> [normal|hard|nightmare|corrupted]'); return false end
 end
 local item=Game.createItem(id,1)
 if item then
  DUNGEON.roll(item,difficulty)
  if player:addItemEx(item,false)~=RETURNVALUE_NOERROR then item:remove(); player:sendCancelMessage('Not enough room.') end
 end
 return false
end
talk:separator(' ')
talk:register()
