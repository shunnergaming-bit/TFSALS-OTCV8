-- Pierwsze logowanie: okno outfitu, powitanie i tracker ida do klienta dopiero PO wejsciu do gry.
-- onLogin wykonuje sie przed pakietem logowania (0x17) i opisem mapy; wszystko, co skrypt wysle
-- od razu, laduje w strumieniu przed nimi. Przy pierwszym logowaniu klient zostawal wtedy na
-- "Connecting to game server" (notes/10-pulapki.md, 2026-11-23). To samo robi first_items.lua.
local FIRST_LOGIN_DELAY = 1000 -- ms

local function welcomeNewPlayer(playerId)
	local player = Player(playerId)
	if not player then
		return
	end
	player:sendOutfitWindow()
	player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "Your adventure begins here.")
	player:sendExtendedOpcode(67, json.encode({action = "openTracker", questId = 3, mission = "3.1"}))
end

function onLogin(player)
	local serverName = configManager.getString(configKeys.SERVER_NAME)
	local loginStr = "Welcome to " .. serverName .. "!"
	-- Powitanie wraca takze wtedy, gdy pierwsze logowanie urwalo sie przed wydaniem przedmiotow
	-- (znacznik z first_items.lua; ten skrypt wykonuje sie przed nim, wiec przy samym pierwszym
	-- logowaniu znacznika jeszcze nie ma i decyduje data).
	local firstLogin = player:getLastLoginSaved() <= 0
		or player:getStorageValue(PlayerStorageKeys.firstLoginPending) == 0
	if firstLogin then
		loginStr = loginStr .. " Please choose your outfit."
		addEvent(welcomeNewPlayer, FIRST_LOGIN_DELAY, player:getId())
	else
		loginStr = string.format("Your last visit in %s: %s.", serverName, os.date("%d %b %Y %X", player:getLastLoginSaved()))
	end
	player:sendTextMessage(MESSAGE_STATUS_DEFAULT, loginStr)

	-- Temporary starting quest. Start it automatically until a proper quest giver
	-- takes ownership of this storage.
	if player:getStorageValue(1001) < 1 then
		player:setStorageValue(1001, 1)
	end
	if player:getStorageValue(1003) < 1 then
		player:setStorageValue(1003, 1)
	end

	-- Update client exp display
	player:updateClientExpDisplay()

	-- Zlom: saldo + tabela rzadkosci dla etykiet lootu (modules/game_lootlabels)
	player:sendScrapState(true)

	-- Pet wybrany w oknie Set Pet wraca na outfit (lib/core/pets.lua)
	if PETS then
		PETS.onLogin(player)
	end

	-- Events
	player:registerEvent("SkillPointsAdvance")
	player:registerEvent("LevelUpParticles")
	player:registerEvent("PlayerDeath")
	player:registerEvent("DropLoot")
	return true
end
