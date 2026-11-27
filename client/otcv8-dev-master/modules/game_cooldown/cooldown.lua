local ProgressCallback = {
  update = 1,
  finish = 2
}

-- Cooldowny (grup i pojedynczych zaklec) oraz ikony stanow siedza w pasku na dole
-- ekranu (cooldownbar.otui). Osobnego okna "Spell Cooldowns" juz nie ma.
cooldownBar = nil
cooldownPanel = nil
lastPlayer = nil

cooldown = {}
cooldowns = {}
groupCooldown = {}

-- UROBOROUS: wlaczone aury (czary przelaczane). Serwer (lib/core/auras.lua) wysyla opcodem 75
-- pelna liste {auras = {{id = spellid, name = nazwa}, ...}} po kazdym wlaczeniu i zgaszeniu.
-- Ikona takiego czaru stoi na pasku w zlotej ramce, dopoki aura trwa - takze po tym, jak
-- minie jej cooldown.
local AURA_OPCODE = 75
local AURA_BORDER_COLOR = '#f2c94c'
activeAuras = {}

function init()
  connect(g_game, { onGameStart = online,
                    onGameEnd = offline,
                    onSpellGroupCooldown = onSpellGroupCooldown,
                    onSpellCooldown = onSpellCooldown })
  ProtocolGame.registerExtendedOpcode(AURA_OPCODE, onAuraOpcode)

  cooldownBar = g_ui.loadUI('cooldownbar', modules.game_interface.getRootPanel())
  cooldownPanel = cooldownBar:getChildById('cooldownPanel')

  -- preload cooldown images
  for k,v in pairs(SpelllistSettings) do
    g_textures.preload(v.iconFile)
  end

  if g_game.isOnline() then
    online()
  end
end

function terminate()
  disconnect(g_game, { onGameStart = online,
                       onGameEnd = offline,
                       onSpellGroupCooldown = onSpellGroupCooldown,
                       onSpellCooldown = onSpellCooldown })
  ProtocolGame.unregisterExtendedOpcode(AURA_OPCODE)

  for key, val in pairs(cooldowns) do
    removeCooldown(key)
  end
  cooldowns = {}

  cooldownBar:destroy()
end

-- UROBOROUS: czary drzewek (okno Spells) maja w silniku id 10000 + id czaru w drzewku (serwer
-- wysyla je jako U16, flaga GameSpellIdU16 - notes/28-czary-profesji.md). Nie ma ich w SpellInfo:
-- ikona to plik 64x64 z data/images/game/spelltree/<id w drzewku>.png (brak = placeholder).
SPELL_TREE_ID_BASE = 10000
local SPELL_TREE_ICON_DIR = '/images/game/spelltree/'

local function loadTreeIcon(iconId, treeId)
  local path = SPELL_TREE_ICON_DIR .. tostring(treeId or (iconId - SPELL_TREE_ID_BASE))
  if not g_resources.fileExists(path .. '.png') then
    path = SPELL_TREE_ICON_DIR .. 'placeholder'
  end
  local icon = cooldownPanel:getChildById(iconId)
  if not icon then
    icon = g_ui.createWidget('SpellIcon')
    icon:setId(iconId)
  end
  icon:setImageSource(path)
  icon:setImageClip({x = 0, y = 0, width = 64, height = 64})
  if icon.setImageSmooth then icon:setImageSmooth(true) end
  return icon
end

function loadIcon(iconId)
  if iconId >= SPELL_TREE_ID_BASE then
    return loadTreeIcon(iconId)
  end
  -- czary drzewek ze starym id (sztandary 210-213) - id w drzewku zna stan okna Spells
  local spelltree = modules.game_spelltree
  local treeId = spelltree and spelltree.treeIdForSpellId and spelltree.treeIdForSpellId(iconId)
  if treeId then
    return loadTreeIcon(iconId, treeId)
  end
  local spell, profile, spellName = Spells.getSpellByIcon(iconId)
  if not spellName then return end
  if not profile then return end

  local clientIconId = Spells.getClientId(spellName)
  if not clientIconId then return end

  local icon = cooldownPanel:getChildById(iconId)
  if not icon then
    icon = g_ui.createWidget('SpellIcon')
    icon:setId(iconId)
  end

  local spellSettings = SpelllistSettings[profile]
  if spellSettings then
    icon:setImageSource(spellSettings.iconFile)
    icon:setImageClip(Spells.getImageClip(clientIconId, profile))
  else
    icon = nil
  end
  return icon
end

-- Ikony stanow siedza w pasku na dole ekranu, ale wypelnia je game_healthinfo.
function getConditionPanel()
  return cooldownBar and cooldownBar:getChildById('conditionPanel')
end

function online()
  if not lastPlayer or lastPlayer ~= g_game.getCharacterName() then
    refresh()
    lastPlayer = g_game.getCharacterName()
  end
end

function refresh()
  cooldownPanel:destroyChildren()
  activeAuras = {}
end

-- Aury zyja w pamieci serwera i gasna przy wylogowaniu - ikony tez.
function offline()
  setActiveAuras({})
end

local function markAura(icon, name)
  icon:setBorderWidth(name and 1 or 0)
  icon:setBorderColor(AURA_BORDER_COLOR)
  icon:setTooltip(name and (name .. ' (active)') or nil)
end

-- auras: [spellid] = nazwa czaru
function setActiveAuras(auras)
  for iconId in pairs(activeAuras) do
    if not auras[iconId] then
      local icon = cooldownPanel:getChildById(iconId)
      if icon then
        if cooldown[iconId] then
          -- cooldown jeszcze leci: ikona zostaje do jego konca, juz bez ramki
          markAura(icon, nil)
        else
          icon:destroy()
        end
      end
    end
  end

  activeAuras = auras
  for iconId, name in pairs(auras) do
    local icon = loadIcon(iconId)
    if icon then
      icon:setParent(cooldownPanel)
      markAura(icon, name)
    end
  end
end

function onAuraOpcode(protocol, opcode, buffer)
  local ok, data = pcall(function() return json.decode(buffer) end)
  if not ok or type(data) ~= 'table' or type(data.auras) ~= 'table' then
    return
  end
  local auras = {}
  for _, aura in pairs(data.auras) do
    if type(aura) == 'table' and type(aura.id) == 'number' then
      auras[aura.id] = tostring(aura.name or '')
    end
  end
  setActiveAuras(auras)
end

function removeCooldown(progressRect)
  removeEvent(progressRect.event)
  if progressRect.icon then
    progressRect.icon:destroy()
    progressRect.icon = nil
  end
  cooldowns[progressRect] = nil
  progressRect = nil
end

function turnOffCooldown(progressRect)
  removeEvent(progressRect.event)
  if progressRect.icon then
    progressRect.icon:setOn(false)
    progressRect.icon = nil
  end

  -- create particles
  --[[local particle = g_ui.createWidget('GroupCooldownParticles', progressRect)
  particle:fill('parent')
  scheduleEvent(function() particle:destroy() end, 1000) -- hack until onEffectEnd]]

  cooldowns[progressRect] = nil
  progressRect = nil
end

function initCooldown(progressRect, updateCallback, finishCallback)
  progressRect:setPercent(0)

  progressRect.callback = {}
  progressRect.callback[ProgressCallback.update] = updateCallback
  progressRect.callback[ProgressCallback.finish] = finishCallback

  updateCallback()
end

function updateCooldown(progressRect, duration)
  progressRect:setPercent(progressRect:getPercent() + 10000/duration)

  if progressRect:getPercent() < 100 then
    removeEvent(progressRect.event)

    progressRect.event = scheduleEvent(function() 
      if not progressRect.callback then return end
      progressRect.callback[ProgressCallback.update]() 
    end, 100)
  else
    progressRect.callback[ProgressCallback.finish]()
  end
end

function isGroupCooldownIconActive(groupId)
  return groupCooldown[groupId]
end

function isCooldownIconActive(iconId)
  return cooldown[iconId]
end

function onSpellCooldown(iconId, duration)
  local icon = loadIcon(iconId)
  if not icon then
    return
  end
  icon:setParent(cooldownPanel)

  local progressRect = icon:getChildById(iconId)
  if not progressRect then
    progressRect = g_ui.createWidget('SpellProgressRect', icon)
    progressRect:setId(iconId)
    progressRect.icon = icon
    progressRect:fill('parent')
  else
    progressRect:setPercent(0)
  end
  local spell, profile, spellName = Spells.getSpellByIcon(iconId)
  progressRect:setTooltip(spellName)

  local updateFunc = function()
    updateCooldown(progressRect, duration)
  end
  local finishFunc = function()
    cooldown[iconId] = false
    if activeAuras[iconId] then
      -- aura nadal wlaczona: znika tylko przyciemnienie, ikona zostaje
      removeEvent(progressRect.event)
      cooldowns[progressRect] = nil
      progressRect:destroy()
    else
      removeCooldown(progressRect)
    end
  end
  initCooldown(progressRect, updateFunc, finishFunc)
  cooldown[iconId] = true
  cooldowns[progressRect] = true
end

function onSpellGroupCooldown(groupId, duration)
  if not SpellGroups[groupId] then return end

  local icon = cooldownBar:getChildById('groupIcon' .. SpellGroups[groupId])
  local progressRect = cooldownBar:getChildById('progressRect' .. SpellGroups[groupId])
  if icon then
    icon:setOn(true)
    removeEvent(icon.event)
  end

  progressRect.icon = icon
  if progressRect then
    removeEvent(progressRect.event)
    local updateFunc = function()
      updateCooldown(progressRect, duration)
    end
    local finishFunc = function()
      turnOffCooldown(progressRect)
      groupCooldown[groupId] = false
    end
    initCooldown(progressRect, updateFunc, finishFunc)
    groupCooldown[groupId] = true
  end
end
