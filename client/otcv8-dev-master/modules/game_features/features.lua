function init()
  connect(g_game, { onClientVersionChange = updateFeatures, onGameEnd = dropServerFeatures })
end

function terminate()
  disconnect(g_game, { onClientVersionChange = updateFeatures, onGameEnd = dropServerFeatures })
end

-- UROBOROUS: flage protokolu GameWingsAndAura wlacza SERWER, pakietem 0x43 na samym poczatku
-- logowania (ProtocolGame::sendClientFeatures w silniku). Z ta flaga klient czyta w kazdym
-- outficie o 4 bajty wiecej (wings U16, aura U16), wiec moze byc wlaczona tylko wtedy, gdy
-- serwer naprawde je wysyla. updateFeatures() leci raz na logowanie do konta, a nie na kazde
-- wejscie postacia - dlatego flaga jest gaszona po kazdej sesji gry i serwer musi ja podac
-- od nowa. Dzieki temu cofniecie serwera do starej wersji nie rozjezdza parsowania klientom,
-- ktore w miedzyczasie nie byly restartowane. Patrz notes/22-aury-i-sztandary.md.
function dropServerFeatures()
  g_game.disableFeature(GameWingsAndAura)
  g_game.disableFeature(GameMagicEffectU16)    -- efekty U16 tez wlacza serwer (0x43), notes/23
  g_game.disableFeature(GameDistanceEffectU16)
  g_game.disableFeature(GameRuneEffects)       -- efekty runiczne w outficie: tez tylko z serwera, notes/24
end

function updateFeatures(version)
    g_game.resetFeatures()
    if version <= 0 then
      return
    end
    
    -- you can add custom features here, list of them is in the modules\gamelib\const.lua
    g_game.enableFeature(GameBot)
    --g_game.enableFeature(GameExtendedOpcode)
    --g_game.enableFeature(GameMinimapLimitedToSingleFloor) -- it will generate minimap only for current floor
    g_game.enableFeature(GameSpritesAlphaChannel) -- Tibia.spr w RGBA (merge-effects.py)
    -- Tibia.spr ma od 22.11.2026 ok. 840 MB. Bez tej flagi klient (exe 32-bitowe, ok. 2 GB pamieci)
    -- wczytywal caly plik do pamieci jednym kawalkiem: raz konczylo sie to bad_alloc w loadSpr, a raz
    -- zamarznieciem przy wejsciu do gry, gdy brakowalo pamieci na tekstury i mape. Z flaga sprite'y
    -- (i Tibia.dat) czytaja sie z dysku na zadanie (notes/10-pulapki.md).
    g_game.enableFeature(GameDontCacheFiles)
    
    if(version >= 770) then
        g_game.enableFeature(GameLooktypeU16)
        g_game.enableFeature(GameMessageStatements)
        g_game.enableFeature(GameLoginPacketEncryption)
    end

    if(version >= 780) then
        g_game.enableFeature(GamePlayerAddons)
        g_game.enableFeature(GamePlayerStamina)
        g_game.enableFeature(GameNewFluids)
        g_game.enableFeature(GameMessageLevel)
        g_game.enableFeature(GamePlayerStateU16)
        g_game.enableFeature(GameNewOutfitProtocol)
    end

    if(version >= 790) then
        g_game.enableFeature(GameWritableDate)
    end

    if(version >= 840) then
        g_game.enableFeature(GameProtocolChecksum)
        g_game.enableFeature(GameAccountNames)
        g_game.enableFeature(GameDoubleFreeCapacity)
    end

    if(version >= 841) then
        g_game.enableFeature(GameChallengeOnLogin)
        g_game.enableFeature(GameMessageSizeCheck)
        g_game.enableFeature(GameTileAddThingWithStackpos)
    end

    if(version >= 854) then
        g_game.enableFeature(GameCreatureEmblems)
    end

    if(version >= 860) then
        g_game.enableFeature(GameAttackSeq)
    end

    if(version >= 862) then
        g_game.enableFeature(GamePenalityOnDeath)
    end

    if(version >= 870) then
        g_game.enableFeature(GameDoubleExperience)
        g_game.enableFeature(GamePlayerMounts)
        g_game.enableFeature(GameSpellList)
    end

    if(version >= 910) then
        g_game.enableFeature(GameNameOnNpcTrade)
        g_game.enableFeature(GameTotalCapacity)
        g_game.enableFeature(GameSkillsBase)
        g_game.enableFeature(GamePlayerRegenerationTime)
        g_game.enableFeature(GameChannelPlayerList)
        g_game.enableFeature(GameEnvironmentEffect)
        g_game.enableFeature(GameItemAnimationPhase)
    end

    if(version >= 940) then
        g_game.enableFeature(GamePlayerMarket)
    end

    if(version >= 953) then
        g_game.enableFeature(GamePurseSlot)
        g_game.enableFeature(GameClientPing)
    end

    if(version >= 960) then
        g_game.enableFeature(GameSpritesU32)
        g_game.enableFeature(GameOfflineTrainingTime)
    end

    if(version >= 963) then
        g_game.enableFeature(GameAdditionalVipInfo)
    end

    if(version >= 972) then
        g_game.enableFeature(GameDoublePlayerGoodsMoney)
    end

    if(version >= 980) then
        g_game.enableFeature(GamePreviewState)
        g_game.enableFeature(GameClientVersion)
    end

    if(version >= 981) then
        g_game.enableFeature(GameLoginPending)
        g_game.enableFeature(GameNewSpeedLaw)
    end

    if(version >= 984) then
        g_game.enableFeature(GameContainerPagination)
        g_game.enableFeature(GameBrowseField)
    end

    if(version >= 1000) then
        g_game.enableFeature(GameThingMarks)
        g_game.enableFeature(GamePVPMode)
    end

    if(version >= 1035) then
        g_game.enableFeature(GameDoubleSkills)
        g_game.enableFeature(GameBaseSkillU16)
    end

    if(version >= 1036) then
        g_game.enableFeature(GameCreatureIcons)
        g_game.enableFeature(GameHideNpcNames)
    end

    if(version >= 1038) then
        g_game.enableFeature(GamePremiumExpiration)
    end

    if(version >= 1050) then
        g_game.enableFeature(GameEnhancedAnimations)
    end

    if(version >= 1053) then
        g_game.enableFeature(GameUnjustifiedPoints)
    end

    if(version >= 1054) then
        g_game.enableFeature(GameExperienceBonus)
    end

    if(version >= 1055) then
        g_game.enableFeature(GameDeathType)
    end

    if(version >= 1057) then
        g_game.enableFeature(GameIdleAnimations)
    end

    if(version >= 1061) then
        g_game.enableFeature(GameOGLInformation)
    end

    if(version >= 1071) then
        g_game.enableFeature(GameContentRevision)
    end

    if(version >= 1072) then
        g_game.enableFeature(GameAuthenticator)
    end

    if(version >= 1074) then
        g_game.enableFeature(GameSessionKey)
    end

    if(version >= 1080) then
        g_game.enableFeature(GameIngameStore)
    end

    if(version >= 1092) then
        g_game.enableFeature(GameIngameStoreServiceType)
    end

    if(version >= 1093) then
        g_game.enableFeature(GameIngameStoreHighlights)
    end

    if(version >= 1094) then
        g_game.enableFeature(GameAdditionalSkills)
    end
    
    -- UROBOROUS: aury outfitu. Tu sa tylko warianty RYSOWANIA - bez aury w outficie nic nie
    -- zmieniaja. Flagi GameWingsAndAura celowo tu NIE MA (patrz dropServerFeatures wyzej):
    -- wlaczona stad przy serwerze, ktory nie wysyla wings/aura, psulaby kazdy pakiet z outfitem.
    if(version >= 1098) then
        g_game.enableFeature(GameAuraFrontAndBack) -- warstwa 0 sprite'a pod postacia, warstwa 1 nad nia
        g_game.enableFeature(GameBigAurasCenter)   -- aura wieksza niz 32x32 wysrodkowana na postaci
        -- GameMapDrawGroundFirst (najpierw wszystkie podlogi pietra, potem reszta): kregi efektow
        -- runicznych i znaczniki stref leza wtedy na ziemi i nie sa ciete przez sasiednie kafle (notes/24),
        -- ALE gory wygladaja inaczej niz w edytorze map - podloga "mountain" 2x2 przestaje zaslaniac
        -- kawalki gor z sasiednich kratek (notes/10-pulapki.md).
        -- 25.11.2026: user chce jednego i drugiego. Nowy exe dorysowuje nawis duzej podlogi nad
        -- sasiednimi kratkami (Tile::drawGroundOverhang) i tylko z nim flaga jest wlaczana. Starszy exe
        -- nie ma g_game.drawsGroundOverhang - rysuje klasycznie (gory dobrze, kregi run ciete).
        if g_game.drawsGroundOverhang then
            g_game.enableFeature(GameMapDrawGroundFirst)
        end
    end

    if(version >= 1100) then
        g_game.enableFeature(GamePrey)    
    end
    
    if(version >= 1200) then
      g_game.enableFeature(GameSequencedPackets)
      --g_game.enableFeature(GameSendWorldName)
      g_game.enableFeature(GamePlayerStateU32)
      g_game.enableFeature(GameTibia12Protocol)
    end
    
    modules.game_things.load()
end
