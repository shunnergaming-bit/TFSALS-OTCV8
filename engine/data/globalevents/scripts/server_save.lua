local function ServerSave()
	if configManager.getBoolean(configKeys.SERVER_SAVE_SHUTDOWN) then
		Game.setGameState(GAME_STATE_SHUTDOWN)
	else
		local closeAtServerSave = configManager.getBoolean(configKeys.SERVER_SAVE_CLOSE)
		if closeAtServerSave then
			Game.setGameState(GAME_STATE_CLOSED)
		end

		-- saveServer() zwraca prawdziwy wynik (Game::saveGameState). Po nieudanym
		-- zapisie nie czyscimy mapy: sprzatniete przedmioty nie mialyby juz kopii.
		local saved = saveServer()
		if not saved then
			print("[Error - ServerSave] The server save did not complete - see the errors above. Map cleaning skipped.")
		elseif configManager.getBoolean(configKeys.SERVER_SAVE_CLEAN_MAP) then
			cleanMap()
		end

		if closeAtServerSave then
			Game.setGameState(GAME_STATE_NORMAL)
		end
	end
end

-- Odlicza do zapisu od ABSOLUTNEGO czasu, ktory zostal: ostrzezenie co minute, zapis
-- dokladnie po `remaining` ms od startu. Poprzednia wersja zawsze czekala minute przed
-- pierwszym krokiem i minute przed zapisem, wiec ustawienie 0 albo 1 minuty dawalo dwie.
local function ServerSaveCountdown(remaining)
	if remaining <= 0 then
		ServerSave()
		return
	end

	if configManager.getBoolean(configKeys.SERVER_SAVE_NOTIFY_MESSAGE) then
		Game.broadcastMessage("Server is saving game in " .. math.ceil(remaining / 60000) .. " minute(s). Please logout.", MESSAGE_STATUS_WARNING)
	end

	local step = math.min(60000, remaining)
	addEvent(ServerSaveCountdown, step, remaining - step)
end

function onTime(interval)
	ServerSaveCountdown(math.max(0, configManager.getNumber(configKeys.SERVER_SAVE_NOTIFY_DURATION)) * 60000)
	return not configManager.getBoolean(configKeys.SERVER_SAVE_SHUTDOWN)
end
