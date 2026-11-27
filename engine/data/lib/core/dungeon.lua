-- Single test arena. All positions, balance and map definitions live here.
--
-- /reload global wykonuje ten plik ponownie. Definicje maja sie wtedy odswiezyc, ale
-- tabela DUNGEON zostaje TA SAMA: zaplanowane timery i zarejestrowane skrypty trzymaja
-- ja w zamknieciach (local D), wiec nowa tabela oznaczalaby dwa rejestry - pusty dla
-- nowych wywolan i stary, zywy, dla timera. Aktywny przebieg, oczekujace wybory i
-- licznik serii przenosimy bez zmian.
local previousDungeon = rawget(_G, "DUNGEON")
local dungeonDefinition = {
 opcode = 68, stoneId = 57537, portalId = 1387, portalAid = 56068,
 marker = 56068, duration = 25 * 60, dropChance = 100, -- /10000 = 1% eligible kills
 -- ms: powrot pod kamien po smierci w arenie idzie dopiero PO wejsciu do gry (patrz D.login)
 loginReturnDelay = 1000,
 -- sekundy: tyle gracz zostaje w arenie po zabiciu bossa, zeby zebrac lup (patrz D.monsterDeath)
 completeDelay = 30,
 stone = Position(4068, 3026, 2), entry = Position(4031, 3024, 6),
 spawn = Position(4031, 3026, 6), exit = Position(4068, 3031, 2),
 portals = {Position(4067,3026,2), Position(4069,3026,2), Position(4068,3025,2), Position(4068,3027,2)},
 maps = {
  [60119] = {name = 'Aquatic', color = '#45b9ed', spriteSource = 1956, guardian = 'Dungeon Tide Guardian', boss = 'Dungeon Tide Lord',
   ranges = {vitality={20,60}, haste={10,25}, time={10,20}}, affixCount={1,3}},
  [60120] = {name = 'Infernal', color = '#ff783e', spriteSource = 1957, guardian = 'Dungeon Ember Guardian', boss = 'Dungeon Ember Lord',
   ranges = {vitality={30,80}, haste={15,35}, time={15,30}}, affixCount={1,3}},
  [60121] = {name = 'Frozen', color = '#8de5ff', spriteSource = 1956, guardian = 'Dungeon Frozen Guardian', boss = 'Dungeon Frozen Lord',
   ranges = {vitality={25,65}, haste={10,20}, time={10,25}}, affixCount={1,3}},
  [60122] = {name = 'Toxic', color = '#83d64b', spriteSource = 1957, guardian = 'Dungeon Toxic Guardian', boss = 'Dungeon Toxic Lord',
   ranges = {vitality={25,70}, haste={10,30}, time={10,25}}, affixCount={1,3}},
  [60123] = {name = 'Necrotic', color = '#bc8aff', spriteSource = 1956, guardian = 'Dungeon Necrotic Guardian', boss = 'Dungeon Necrotic Lord',
   ranges = {vitality={30,75}, haste={10,25}, time={15,25}}, affixCount={1,3}},
  [60124] = {name = 'Storm', color = '#68a6ff', spriteSource = 1957, guardian = 'Dungeon Storm Guardian', boss = 'Dungeon Storm Lord',
   ranges = {vitality={20,55}, haste={20,40}, time={15,30}}, affixCount={1,3}},
  [60125] = {name = 'Ancient', color = '#d9b66f', spriteSource = 1956, guardian = 'Dungeon Ancient Guardian', boss = 'Dungeon Ancient Lord',
   ranges = {vitality={40,90}, haste={5,20}, time={10,20}}, affixCount={1,3}},
  [60126] = {name = 'Abyssal', color = '#9656df', spriteSource = 1956, guardian = 'Dungeon Abyssal Guardian', boss = 'Dungeon Abyssal Lord',
   ranges = {vitality={40,100}, haste={15,35}, time={20,35}}, affixCount={1,3}},
 },
 difficulty = {'Normal', 'Hard', 'Nightmare', 'Corrupted'},
 difficultyWeights = {50,30,15,5}, -- independent of equipment rarity
 difficultyHealth = {0,30,60,90},
 affixes = {
  {key = 'vitality', label = 'Monster health +%d%%'},
  {key = 'haste', label = 'Monster speed +%d%%'},
  {key = 'time', label = 'Time limit -%d%%'},
 },
 pending = {}, serial = 0,
}
if type(previousDungeon) == "table" then
 for key, value in pairs(dungeonDefinition) do
  if key ~= "pending" and key ~= "serial" then previousDungeon[key] = value end
 end
 DUNGEON = previousDungeon
else
 DUNGEON = dungeonDefinition
end
local D = DUNGEON
D.mapIds={}
for id in pairs(D.maps) do D.mapIds[#D.mapIds+1]=id end
table.sort(D.mapIds)
function D.isMap(item) return item and D.maps[item:getId()] ~= nil end
function D.rollDifficulty()
 local total=0
 for _,weight in ipairs(D.difficultyWeights) do total=total+weight end
 local roll=math.random(total)
 for index,weight in ipairs(D.difficultyWeights) do
  roll=roll-weight
  if roll<=0 then return index-1 end
 end
 return 0
end
function D.roll(item, level)
 if not D.isMap(item) then return end
 level=math.max(0,math.min(3,math.floor(tonumber(level) or D.rollDifficulty())))
 local map=D.maps[item:getId()]
 item:removeAttribute('rarity')
 item:setAttribute('name',map.name..' Dungeon Map')
 item:setCustomAttribute('dungeonDifficulty',level)
 local pool,rolled={},{}
 for _,a in ipairs(D.affixes) do if map.ranges[a.key] then pool[#pool+1]=a end end
 for _=1,math.min(#pool,math.random(map.affixCount[1],map.affixCount[2])) do
  local a=table.remove(pool,math.random(#pool))
  local range=map.ranges[a.key]
  rolled[a.key]=math.random(range[1],range[2])
 end
 item:setCustomAttribute('dungeonAffixes',json.encode(rolled))
 item:setCustomAttribute('dungeonRolled',1)
 item:setCustomAttribute('dungeonVersion',2)
 local data=D.describe(item)
 item:setAttribute('description',table.concat(data.lines,'. ')..'. Use the dungeon stone to insert this map.')
 return level
end
function D.ensure(item)
 if not D.isMap(item) then return end
 if item:getCustomAttribute('dungeonRolled')~=1 then D.roll(item); return end
 if item:getCustomAttribute('dungeonVersion')~=2 then
  -- Preserve existing difficulty and rolled values; do not reroll owned maps.
  local level=math.max(0,math.min(3,tonumber(item:getAttribute('rarity')) or 0))
  item:setCustomAttribute('dungeonDifficulty',level)
  item:setCustomAttribute('dungeonVersion',2)
  item:removeAttribute('rarity')
  local data=D.describe(item)
  item:setAttribute('description',table.concat(data.lines,'. ')..'. Use the dungeon stone to insert this map.')
 else
  item:removeAttribute('rarity')
 end
end
function D.describe(item)
 D.ensure(item)
 local level=math.max(0,math.min(3,tonumber(item:getCustomAttribute('dungeonDifficulty')) or 0))
 local ok,mods=pcall(json.decode,item:getCustomAttribute('dungeonAffixes') or '{}')
 if not ok or type(mods)~='table' then mods={} end
 local hp=D.difficultyHealth[level+1]
 local lines={'Difficulty: '..D.difficulty[level+1],'4 portal entries','Monster health +'..hp..'% (difficulty)'}
 local safe={}
 for _,a in ipairs(D.affixes) do
  local value=tonumber(mods[a.key])
  if value and value==value then
   -- Legacy rolls retain their values even outside a new map-specific range.
   safe[a.key]=math.max(0,math.min(a.key=='vitality' and 1000 or 90,math.floor(value)))
   lines[#lines+1]=string.format(a.label,safe[a.key])
  end
 end
 -- Common is only the neutral compatibility value for the shared tooltip protocol.
 return {tier=0,key='common',name='',color=D.maps[item:getId()].color,lines=lines,ilvl=1,
  level=level,healthBonus=hp,mods=safe,difficulty=D.difficulty[level+1]}
end
function D.nearStone(player)
 local p=player:getPosition()
 return p.z==D.stone.z and p:getDistance(D.stone)<=1
end
function D.owner(run)
 local p = run and Player(run.playerId)
 return p and p:getGuid()==run.guid and p or nil
end
function D.send(player)
 local r=D.run
 if not r or r.guid~=player:getGuid() or not r.inside then
  player:sendExtendedOpcode(D.opcode, json.encode({action='hide'})); return
 end
 player:sendExtendedOpcode(D.opcode, json.encode({action='status', name=r.map.name,
  difficulty=r.data.difficulty, color=r.data.color,
  seconds=math.max(0,r.deadline-os.time()), remaining=r.remaining,
  kills=r.stage=='guardian' and 0 or 1, goal=1,
  guardian=r.map.guardian, boss=r.map.boss, stage=r.stage, affixes=r.data.lines}))
end
function D.returnPlayer(player)
 -- The crystal's forecourt is reserved as the return point.
 if player:teleportTo(D.exit, true) then
  player:setStorageValue(D.marker, -1)
  D.exit:sendMagicEffect(CONST_ME_TELEPORT)
  return true
 end
 return false
end
function D.getPortal(r, index)
 local tile=Tile(D.portals[index])
 if not tile or not r.portals[index] then return nil end
 local portal=tile:getItemById(D.portalId)
 if portal and portal:getCustomAttribute('dungeonPortal')==r.portals[index] then return portal end
 return nil
end
function D.close(reason, returnPlayer)
 local r=D.run
 if not r then return end
 D.run=nil
 if r.timer then stopEvent(r.timer) end
 for index in pairs(r.portals) do
  local portal=D.getPortal(r,index)
  if portal then portal:remove() end
 end
 if r.monster then local m=Monster(r.monster); if m then m:remove() end end
 local player=D.owner(r)
 if player then
  if returnPlayer and r.inside then D.returnPlayer(player) end
  D.send(player)
  if reason then player:sendTextMessage(MESSAGE_EVENT_ADVANCE, reason) end
 end
end
function D.spawnMonster(r)
 local name = r.stage=='guardian' and r.map.guardian or r.map.boss
 local m=Game.createMonster(name, D.spawn, r.stage=='boss', false)
 if not m then return false end
 r.monster=m:getId()
 local hp=math.floor(m:getMaxHealth()*(100+r.data.healthBonus+(r.data.mods.vitality or 0))/100)
 m:setMaxHealth(hp); m:setHealth(hp)
 m:changeSpeed(math.floor(m:getSpeed()*(r.data.mods.haste or 0)/100))
 m:registerEvent('DungeonMonsterDeath')
 m:registerEvent('DungeonMonsterHealth')
 return true
end
function D.tick(serial)
 local r=D.run
 if not r or r.serial~=serial then return end
 if os.time()>=r.deadline then D.close('Dungeon expired. All portals have closed.', true); return end
 local p=D.owner(r)
 if p then
  -- External teleports also count as leaving the current attempt.
  if r.inside and p:getPosition().z~=D.entry.z then
   r.inside=false; p:setStorageValue(D.marker,-1)
   if r.remaining==0 then D.close('No dungeon entries remaining.', false); return end
  end
  D.send(p)
 elseif not r.awaitingRespawn then
  D.close(nil, false); return
 end
 r.timer=addEvent(D.tick, 1000, serial)
end
function D.start(player, item)
 if D.run then player:sendCancelMessage('The test dungeon is already in use.'); return false end
 if not D.nearStone(player) or not D.isMap(item) or item:getTopParent()~=player then
  player:sendCancelMessage('Stand next to the stone with the selected map in your inventory.'); return false
 end
 local stone=Tile(D.stone)
 if not stone or not stone:getItemById(D.stoneId) then return false end
 D.ensure(item)
 local tiles={D.entry, D.spawn, D.exit}
 for _,p in ipairs(D.portals) do tiles[#tiles+1]=p end
 for _,p in ipairs(tiles) do
  local tile=Tile(p)
  if not tile or not tile:getGround() or tile:hasFlag(TILESTATE_BLOCKSOLID)
    or (tile:getTopCreature() and tile:getTopCreature()~=player) or tile:getItemById(D.portalId) then
   player:sendCancelMessage('Dungeon entrance or arena is obstructed. Clear the tiles and try again.'); return false
  end
 end
 D.serial=D.serial+1
 local data=D.describe(item)
 local r={serial=D.serial,guid=player:getGuid(),playerId=player:getId(),map=D.maps[item:getId()],
  data=data,remaining=4,portals={},stage='guardian',inside=false,
  deadline=os.time()+math.floor(D.duration*(100-(data.mods.time or 0))/100)}
 D.run=r
 for i,p in ipairs(D.portals) do
  local portal=Game.createItem(D.portalId,1,p)
  if not portal then D.close(nil,false); player:sendCancelMessage('Could not create all portals. Map retained.'); return false end
  portal:setActionId(D.portalAid)
  r.portals[i]=tostring(r.serial)..':'..i
  portal:setCustomAttribute('dungeonPortal',r.portals[i])
 end
 if not D.spawnMonster(r) then
  D.close(nil,false); player:sendCancelMessage('Could not spawn the dungeon guardian. Map retained.'); return false
 end
 if not item:remove(1) then D.close(nil,false); return false end
 D.tick(r.serial)
 player:sendTextMessage(MESSAGE_EVENT_ADVANCE,'Map consumed. Four portals are ready; each grants one entry. Logout closes the dungeon.')
 return true
end
function D.enter(player, portal, fromPosition)
 local r=D.run
 local index
 if r then
  for i,token in pairs(r.portals) do
   if token==portal:getCustomAttribute('dungeonPortal') and portal:getPosition()==D.portals[i] then index=i; break end
  end
 end
 if not r or not index or r.guid~=player:getGuid() or r.inside or r.remaining<1 then
  player:teleportTo(fromPosition,true); player:sendCancelMessage('This portal belongs to another explorer or is inactive.'); return
 end
 if os.time()>=r.deadline then player:teleportTo(fromPosition,true); D.close('Dungeon expired.',true); return end
 if not player:teleportTo(D.entry,true) then player:teleportTo(fromPosition,true); return end
 -- Consume only after a successful teleport. The other portals remain available after death.
 portal:remove(); r.portals[index]=nil; r.remaining=r.remaining-1
 r.inside=true; r.awaitingRespawn=false
 player:setStorageValue(D.marker,1)
 player:registerEvent('DungeonPlayerDeath')
 D.entry:sendMagicEffect(CONST_ME_TELEPORT); D.send(player)
end
function D.monsterHealth(creature, attacker, primaryDamage, primaryType, secondaryDamage, secondaryType)
 local r=D.run
 if r and r.monster==creature:getId() then
  local source=attacker and (attacker:getMaster() or attacker)
  if not r.inside or not source or not source:isPlayer() or source:getGuid()~=r.guid then
   return 0,primaryType,0,secondaryType
  end
 end
 return primaryDamage,primaryType,secondaryDamage,secondaryType
end
function D.monsterDeath(creature)
 local r=D.run
 if not r or r.monster~=creature:getId() then return true end
 r.monster=nil
 local serial=r.serial
 if r.stage=='guardian' then
  r.stage='boss'
  addEvent(function()
   if not D.run or D.run.serial~=serial then return end
   if not D.spawnMonster(D.run) then D.close('Boss could not spawn. Dungeon closed.',true); return end
   local p=D.owner(D.run); if p then D.send(p) end
  end,500)
 else
  r.stage='complete'
  -- Lup bossa laduje na ziemi wokol zwlok. Wyjscie po pol sekundy zostawialo go w arenie
  -- (audyt 26.11.2026, znalezisko 06-02) - gracz dostaje D.completeDelay sekund na zebranie.
  local p=D.owner(r)
  if p then
   D.send(p)
   p:sendTextMessage(MESSAGE_EVENT_ADVANCE, string.format('Boss defeated! You will leave the dungeon in %d seconds.', D.completeDelay))
  end
  addEvent(function()
   if D.run and D.run.serial==serial then D.close('Dungeon complete! Boss defeated.',true) end
  end,D.completeDelay*1000)
 end
 return true
end
function D.playerDeath(player)
 local r=D.run
 if r and r.guid==player:getGuid() then
  -- Timer zamyka przebieg, gdy wlasciciela nie ma w grze - chyba ze czeka na powrot po
  -- smierci. Ta informacja nie zalezy od tego, GDZIE zginal: smierc poza arena (przed
  -- wejsciem albo po teleporcie) kasowala caly przebieg razem z wolnymi wejsciami.
  r.awaitingRespawn=true
  if r.inside then
   r.inside=false
   -- Keep the return marker through respawn, including the last attempt or expiry.
   player:setStorageValue(D.marker,1)
   D.send(player)
   if r.remaining==0 then D.close('No dungeon entries remaining.',false) end
  end
 end
 return true
end
function D.logout(player)
 D.pending[player:getGuid()]=nil
 local r=D.run
 -- TFS also disconnects a dead character; this is not a voluntary logout.
 if r and r.guid==player:getGuid() and player:getHealth()>0 then D.close(nil,true) end
 return true
end
function D.login(player)
 D.inventoryMaps(player)
 player:registerEvent('DungeonPlayerDeath')
 -- Pod kamien wraca tylko ten, kto zginal W arenie (znacznik). Smierc poza nia
 -- zostawia postac tam, gdzie sie zwykle odradza - przebieg i wejscia i tak czekaja.
 -- onLogin wykonuje sie PRZED pakietem logowania (0x17) i opisem mapy. Teleport stad wysylal
 -- klientowi ruch postaci i opis mapy nowego miejsca, zanim ten wiedzial, ze jest w grze, i
 -- pierwsze logowanie po smierci w arenie stalo na "Connecting to game server" (audyt
 -- 26.11.2026, znalezisko 06-01; ta sama pulapka co w login.lua - notes/10-pulapki.md).
 -- Powrot idzie wiec po wejsciu do gry. Znacznik kasuje dopiero udany teleport, wiec
 -- wylogowanie w tej sekundzie niczego nie gubi - nastepne logowanie sprobuje znowu.
 if player:getStorageValue(D.marker)==1 then
  addEvent(function(playerId)
   local p=Player(playerId)
   if p and p:getStorageValue(D.marker)==1 then D.returnPlayer(p) end
  end, D.loginReturnDelay, player:getId())
 end
 local r=D.run
 if r and r.guid==player:getGuid() then
  r.playerId=player:getId(); r.awaitingRespawn=false
  D.send(player)
 end
 return true
end
function D.inventoryMaps(player)
 local result={}
 local function scan(item)
  if not item or #result>=100 then return end
  if D.isMap(item) then
   D.ensure(item)
   -- Token is private to this selection; no stale userdata is kept in callbacks.
   local token=item:getCustomAttribute('dungeonToken')
   if not token then D.serial=D.serial+1; token=tostring(os.time())..':'..D.serial; item:setCustomAttribute('dungeonToken',token) end
   result[#result+1]={item=item,token=token}
  elseif item:isContainer() then
   for i=0,item:getSize()-1 do scan(item:getItem(i)) end
  end
 end
 for slot=CONST_SLOT_HEAD,CONST_SLOT_LAST do scan(player:getSlotItem(slot)) end
 return result
end
-- Klikniecie mapy i przeciagniecie do okna wybieraja te sama konkretna sztuke.
local function selectMap(player,pending,item)
 if not D.isMap(item) or item:getTopParent()~=player then return nil end
 D.ensure(item)
 D.serial=D.serial+1
 local token=tostring(os.time())..':'..D.serial
 item:setCustomAttribute('dungeonToken',token)
 pending.selected=token
 local data=D.describe(item)
 return {clientId=ItemType(item:getId()):getClientId(),name=item:getName(),
  difficulty=data.difficulty,color=data.color,lines=data.lines,frameCode=item:getClientFrame()}
end
function D.choose(player,item)
 if not D.nearStone(player) then
  player:sendCancelMessage('Stand within one tile of Stone Eye to use a dungeon map.'); return false
 end
 local stone=Tile(D.stone)
 if not stone or not stone:getItemById(D.stoneId) then return false end
 if D.run then player:sendCancelMessage('The dungeon is active. Use one of its remaining portals.'); return false end
 D.serial=D.serial+1
 local pending={expires=os.time()+120,session=D.serial}
 local selected=item and selectMap(player,pending,item) or nil
 if item and not selected then
  player:sendCancelMessage('Use a dungeon map from your inventory.'); return false
 end
 D.pending[player:getGuid()]=pending
 player:sendExtendedOpcode(D.opcode,json.encode({action='openStone',session=pending.session}))
 if selected then
  selected.action='stoneMap'; selected.session=pending.session
  player:sendExtendedOpcode(D.opcode,json.encode(selected))
 end
 return true
end
function D.handleOpcode(player,buffer,resolveItem)
 if type(buffer)~='string' or #buffer>8192 then return end
 local ok,request=pcall(json.decode,buffer)
 if not ok or type(request)~='table' then return end
 local guid=player:getGuid()
 local pending=D.pending[guid]
 if not pending or request.session~=pending.session then return end
 local function reply(action,message,extra)
  local data=extra or {}; data.action=action; data.session=pending.session; data.message=message
  player:sendExtendedOpcode(D.opcode,json.encode(data))
 end
 if request.action=='cancel' then D.pending[guid]=nil; return end
 if pending.expires<os.time() or not D.nearStone(player) then
  D.pending[guid]=nil; reply('closeStone'); player:sendCancelMessage('Use the dungeon stone again.'); return
 end
 if request.action=='pick' then
  pending.selected=nil
  -- Only inventory/container pseudo-positions are accepted; never consume a ground item.
  local item=tonumber(request.x)==65535 and resolveItem(player,request) or nil
  local selected=selectMap(player,pending,item)
  if not selected then
   reply('stoneError','Drag a dungeon map from your inventory.'); return
  end
  reply('stoneMap',nil,selected)
 elseif request.action=='enter' then
  if not pending.selected then reply('stoneError','Drag a map into the slot first.'); return end
  for _,entry in ipairs(D.inventoryMaps(player)) do
   if entry.token==pending.selected then
    if D.start(player,entry.item) then D.pending[guid]=nil; reply('closeStone')
    else reply('stoneRetry') end
    return
   end
  end
  pending.selected=nil
  reply('stoneError','The selected map is no longer in your inventory.')
 end
end
function D.rollDrop(monster)
 if monster:getMaster() or monster:getType():experience()<=0 or math.random(10000)>D.dropChance then return nil end
 local item=Game.createItem(D.mapIds[math.random(#D.mapIds)],1)
 if item then D.roll(item) end
 return item
end
