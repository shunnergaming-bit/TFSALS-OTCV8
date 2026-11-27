-- Test serii pakietow przy logowaniu (klient) - notes/10-pulapki.md, "Seria pakietow przy logowaniu".
-- Uruchamianie z katalogu serwera:  lua5.4 tests/login_burst.lua
--
-- 22.11.2026 serwer wyrzucal postac zaraz po zalogowaniu ("exceeding packet per second limit",
-- maxPacketsPerSecond = 25): okno postaci wysylalo na KAZDY zalozony przedmiot dwie wiadomosci
-- (opis przedmiotu + odswiezenie statystyk), a serwer wysyla caly ekwipunek naraz.
-- Sprawdza na atrapie OTClienta (funkcje wyciete ze zrodel, jak w spells_pz.lua):
--  1) game_skillpoints: seria zmian ekwipunku = jedna prosba o stan, z opoznieniem,
--  2) game_itemtooltip: setItemPreview z lazy = true nie pyta serwera przed najechaniem myszka,
--  3) okno postaci ustawia ikony ekwipunku jako lazy.

local passed, failed = 0, 0
local function check(label, condition)
	if condition then
		passed = passed + 1
	else
		failed = failed + 1
		print('BLAD: ' .. label)
	end
end

local CLIENT = '../client/otcv8-dev-master/modules/'
local function read(path)
	return assert(io.open(CLIENT .. path)):read('a')
end

-- ============================================================================
-- 1) game_skillpoints: jedna prosba o stan na serie zmian ekwipunku
-- ============================================================================
local skillpoints = read('game_skillpoints/skillpoints.lua')
local block = skillpoints:match('\n(%-%- Zbiorcza prosba o stan.-)\n%-%- Avatar i imie')
check('blok onGameEnd..onInventoryChange jest w skillpoints.lua', block ~= nil)

local online = true
local events, requests, slotUpdates = {}, 0, 0
g_game = {isOnline = function() return online end}
function scheduleEvent(callback, delay)
	local event = {callback = callback, delay = delay}
	events[#events + 1] = event
	return event
end
function removeEvent(event)
	for i, candidate in ipairs(events) do
		if candidate == event then table.remove(events, i) return end
	end
end
local function runEvents()
	local queue = events
	events = {}
	for _, event in ipairs(queue) do event.callback() end
end
function requestState() requests = requests + 1 end
function updateEquipmentSlot() slotUpdates = slotUpdates + 1 end
function updateAvatar() end
local hidden = {hide = function() end}
infoWindow, inspectWindow = hidden, hidden
inspectSerial = 0

assert(load(block))()

-- logowanie: serwer wysyla caly ekwipunek naraz (15 slotow)
for slot = 1, 15 do onInventoryChange(nil, slot, {}, nil) end
check('ikony slotow odswiezaja sie od razu', slotUpdates == 15)
check('zadnej prosby w trakcie serii', requests == 0)
check('zaplanowana dokladnie jedna prosba', #events == 1)
check('opoznienie prosby 100-1000 ms', #events == 1 and events[1].delay >= 100 and events[1].delay <= 1000)
runEvents()
check('po serii idzie jedna prosba', requests == 1)

-- pojedyncza zmiana w trakcie gry nadal odswieza statystyki
onInventoryChange(nil, 4, {}, nil)
runEvents()
check('pojedyncza zmiana = jedna prosba', requests == 2)

-- wylogowanie przed uplywem opoznienia: nic nie leci
onInventoryChange(nil, 5, nil, {})
onGameEnd()
check('onGameEnd kasuje zaplanowana prosbe', #events == 0)
runEvents()
check('po wylogowaniu bez prosby', requests == 2)

-- prosba zaplanowana tuz przed rozlaczeniem nie idzie offline
onInventoryChange(nil, 6, {}, nil)
online = false
runEvents()
check('offline zaplanowana prosba jest pomijana', requests == 2)
online = true
onInventoryChange(nil, 6, {}, nil)
runEvents()
check('po powrocie online prosby dzialaja dalej', requests == 3)

-- ============================================================================
-- 2) game_itemtooltip: setItemPreview(widget, item, snapshot, lazy)
-- ============================================================================
local tooltip = read('game_itemtooltip/itemtooltip.lua')
local body = tooltip:match('\n(function setItemPreview%(.-\nend)\n')
check('setItemPreview jest w itemtooltip.lua', body ~= nil)

local asked, hovers = 0, 0
function alive(widget) return widget ~= nil end
function connect() end
function ignoreMouse() end
function clearItemPreview(widget) widget.itemPreviewState = nil end
function locate() return {x = 0xFFFF, y = 1, z = 0, stack = 0} end
function thingKey() return 'key' end
function requestItemPreview() asked = asked + 1 end
onItemPreviewHover = function() hovers = hovers + 1 end
itemPreviewWidgets = {}
itemPreviewSerial = 0

assert(load(body))()

local function slotWidget(hovered)
	return {
		removeTooltip = function() end, setPhantom = function() end,
		getChildren = function() return {} end,
		isHovered = function() return hovered end,
	}
end
local item = {isItem = function() return true end, getId = function() return 100 end}

local lazyWidget = slotWidget(false)
setItemPreview(lazyWidget, item, nil, true)
check('lazy: podglad ustawiony', lazyWidget.itemPreviewState ~= nil)
check('lazy: bez prosby do serwera', asked == 0)

local hoveredWidget = slotWidget(true)
setItemPreview(hoveredWidget, item, nil, true)
check('lazy + kursor na ikonie: obsluga najechania (ona pyta serwer)', hovers == 1 and asked == 0)

local marketWidget = slotWidget(false)
setItemPreview(marketWidget, item)
check('bez lazy (Market): prosba od razu, jak dotad', asked == 1)

-- ============================================================================
-- 3) okno postaci prosi o leniwe podglady
-- ============================================================================
check('skillpoints ustawia ikony ekwipunku jako lazy',
	skillpoints:match('setItemPreview%(widget, tooltipItem, tooltipInfo, true%)') ~= nil)

print(string.format('login_burst: %d ok, %d bledow', passed, failed))
os.exit(failed == 0 and 0 or 1)
