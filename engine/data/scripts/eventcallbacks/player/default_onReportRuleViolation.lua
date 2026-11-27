-- Zgloszenia naruszen zasad (natywne okno "Report" klienta) -> pliki w data/reports/players.
--
-- Poprzednia wersja budowala sciezke pliku z nazwy celu podanej przez klienta i nie
-- miala zadnej kwoty: kazda inna nazwa celu to byl nowy plik, bez limitu na konto,
-- bez limitu wielkosci tresci i bez sprawdzenia, czy taka postac w ogole istnieje.
-- Zalogowany gracz mogl wiec zapelniac dysk serwera. Teraz:
--   * cel musi byc istniejaca postacia,
--   * konto ma odstep miedzy zgloszeniami i dzienny limit,
--   * caly serwer ma dzienny limit plikow,
--   * tresc jest przycinana,
--   * nazwe pliku nadaje serwer (czas, numer, guid zglaszajacego) - nic z pakietu.
-- Liczniki zyja w pamieci procesu: restart je zeruje, co przy tych limitach wystarcza.

local REPORT_COOLDOWN = 60            -- sekundy miedzy zgloszeniami z jednego konta
local REPORTS_PER_ACCOUNT_PER_DAY = 10
local REPORTS_PER_DAY = 300           -- wszystkie konta razem
local MAX_TEXT_LENGTH = 1000          -- komentarz i tlumaczenie, kazde osobno
local REPORT_DIRECTORY = "data/reports/players"

local accounts = {}  -- [accountId] = {day, count, last}
local pending = {}   -- [guid:cel:typ] = true - to samo zgloszenie nie idzie drugi raz
local global = {day = "", count = 0}
local serial = 0

local function today()
	return os.date("%Y-%m-%d")
end

-- Tekst z pakietu: bez znakow sterujacych (poza nowa linia), przyciety do limitu.
local function cleanText(text)
	text = tostring(text or ""):gsub("[%z\1-\9\11-\31]", " ")
	if #text > MAX_TEXT_LENGTH then
		text = text:sub(1, MAX_TEXT_LENGTH) .. " [...]"
	end
	return text
end

local function existingPlayerName(name)
	if type(name) ~= "string" or #name < 2 or #name > 30 or name:find("[^%a%s'%-]") then
		return nil
	end
	local resultId = db.storeQuery("SELECT `name` FROM `players` WHERE `name` = " .. db.escapeString(name) .. " LIMIT 1")
	if resultId == false then
		return nil
	end
	local stored = result.getString(resultId, "name")
	result.free(resultId)
	return stored
end

local event = Event()

event.onReportRuleViolation = function(self, targetName, reportType, reportReason, comment, translation)
	local now, day = os.time(), today()
	local accountId = self:getAccountId()

	local account = accounts[accountId]
	if not account or account.day ~= day then
		account = {day = day, count = 0, last = 0}
		accounts[accountId] = account
	end
	if global.day ~= day then
		global.day, global.count = day, 0
		pending = {}
	end

	if now - account.last < REPORT_COOLDOWN then
		self:sendTextMessage(MESSAGE_EVENT_ADVANCE, string.format("Please wait %d seconds before sending another report.",
			REPORT_COOLDOWN - (now - account.last)))
		return
	end
	if account.count >= REPORTS_PER_ACCOUNT_PER_DAY or global.count >= REPORTS_PER_DAY then
		self:sendTextMessage(MESSAGE_EVENT_ADVANCE, "The report limit for today has been reached. Please contact a gamemaster directly.")
		return
	end

	-- Odstep liczy sie od kazdej proby, takze odrzuconej nizej: sprawdzenie celu
	-- to zapytanie do bazy i nie moze byc darmowe.
	account.last = now

	local storedTarget = existingPlayerName(targetName)
	if not storedTarget then
		self:sendTextMessage(MESSAGE_EVENT_ADVANCE, "There is no such player.")
		return
	end

	reportType = tonumber(reportType) or 0
	local pendingKey = string.format("%d:%s:%d", self:getGuid(), storedTarget:lower(), reportType)
	if pending[pendingKey] then
		self:sendTextMessage(MESSAGE_EVENT_ADVANCE, "Your report is being processed.")
		return
	end

	serial = serial + 1
	local file = io.open(string.format("%s/%d-%04d-%d.txt", REPORT_DIRECTORY, now, serial % 10000, self:getGuid()), "w")
	if not file then
		self:sendTextMessage(MESSAGE_EVENT_ADVANCE, "There was an error when processing your report, please contact a gamemaster.")
		return
	end

	local lines = {
		"------------------------------",
		"Reported by: " .. self:getName(),
		"Target: " .. storedTarget,
		"Type: " .. reportType,
		"Reason: " .. (tonumber(reportReason) or 0),
		"Comment: " .. cleanText(comment),
	}
	if reportType ~= REPORT_TYPE_BOT then
		lines[#lines + 1] = "Translation: " .. cleanText(translation)
	end
	lines[#lines + 1] = "------------------------------"
	file:write(table.concat(lines, "\n"), "\n")
	file:close()

	account.count = account.count + 1
	global.count = global.count + 1
	pending[pendingKey] = true

	self:sendTextMessage(MESSAGE_EVENT_ADVANCE, string.format("Thank you for reporting %s. Your report will be processed by %s team as soon as possible.", storedTarget, configManager.getString(configKeys.SERVER_NAME)))
end

event:register()
