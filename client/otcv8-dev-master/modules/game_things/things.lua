filename =  nil

-- looktype -> {w prawo, w dol} w pikselach (patrz load)
OUTFIT_DRAW_OFFSETS = {
  [8459] = {41, 33}, -- golem blyskawic, atak
  [8460] = {41, 33}, -- golem blyskawic
}
loaded = false

function setFileName(name)
  filename = name
end

function isLoaded()
  return loaded
end

function load()
  local version = g_game.getClientVersion()
  local things = g_settings.getNode('things')
  
  local datPath, sprPath
  if things and things["data"] ~= nil and things["sprites"] ~= nil then
    datPath = resolvepath('/things/' .. things["data"])
    sprPath = resolvepath('/things/' .. things["sprites"])
  else
    if filename then
      datPath = resolvepath('/things/' .. filename)
      sprPath = resolvepath('/things/' .. filename)
    else
      datPath = resolvepath('/things/' .. version .. '/Tibia')
      sprPath = resolvepath('/things/' .. version .. '/Tibia')
    end
  end

  -- UROBOROUS: GameDontCacheFiles (wlaczane w game_features) ma dzialac tylko na Tibia.spr (840 MB).
  -- Plik bez cache PHYSFS czyta bez bufora, wiec z ta flaga kazdy getU8/getU16/getU32 z Tibia.dat byl
  -- osobnym odczytem z dysku (2,5 mln przy 8 MB) i okno stalo przy logowaniu. Tibia.dat i minimapa
  -- (wczytywana przy wejsciu do gry) ida wiec do pamieci, a flaga jest wlaczona tylko na loadSpr -
  -- otwarty plik sprite'ow zostaje czytany z dysku tez po jej zgaszeniu (notes/10-pulapki.md).
  local sprDontCache = g_game.getFeature(GameDontCacheFiles)
  g_game.disableFeature(GameDontCacheFiles)

  local errorMessage = ''
  if not g_things.loadDat(datPath) then
    if not g_game.getFeature(GameSpritesU32) then
      g_game.enableFeature(GameSpritesU32)
      if not g_things.loadDat(datPath) then
        errorMessage = errorMessage .. tr("Unable to load dat file, please place a valid dat in '%s'", datPath) .. '\n'
      end
    else
      errorMessage = errorMessage .. tr("Unable to load dat file, please place a valid dat in '%s'", datPath) .. '\n'
    end
  end
  if sprDontCache then
    g_game.enableFeature(GameDontCacheFiles)
  end
  if not g_sprites.loadSpr(sprPath) then
    errorMessage = errorMessage .. tr("Unable to load spr file, please place a valid spr in '%s'", sprPath)
  end
  g_game.disableFeature(GameDontCacheFiles)

  -- Wlasne grafiki przedmiotow (gemy, narzedzia socketow): Tibia.otml podpina PNG pod
  -- typy z Tibia.dat (pole image), zamiast dokladac sprite'y do 500-MB Tibia.spr.
  -- Plik pisze client/custom-items.py; musi isc po loadDat, bo dopisuje sie do typow.
  if errorMessage:len() == 0 and g_resources.fileExists(datPath .. '.otml') then
    g_things.loadOtml(datPath .. '.otml')
  end

  -- UROBOROUS: przesuniecie rysunku duzych outfitow w pikselach (w prawo, w dol). Rysunek golema
  -- blyskawic (4x4 kratki, na srodku plotna) wypadal w lewo i w gore od kratki i paska zycia.
  -- Dziala tylko na exe z ThingType.setDrawOffset; starszy exe rysuje jak dotad.
  if errorMessage:len() == 0 then
    for id, offset in pairs(OUTFIT_DRAW_OFFSETS) do
      local thingType = g_things.getThingType(id, ThingCategoryCreature)
      if thingType and thingType.setDrawOffset then
        thingType:setDrawOffset(offset[1], offset[2])
      end
    end
  end

  loaded = (errorMessage:len() == 0)

  if errorMessage:len() > 0 then
    local messageBox = displayErrorBox(tr('Error'), errorMessage)
    addEvent(function() messageBox:raise() messageBox:focus() end)

    g_game.setClientVersion(0)
    g_game.setProtocolVersion(0)
  end
end
