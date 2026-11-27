-- Test ukladu dolu ekranu w widoku rozszerzonym (klient): czat w lewym dolnym rogu,
-- na srodku blok "kula hp | pasek doswiadczenia nad paskami akcji | kula many".
-- Uruchamianie z katalogu serwera:  lua5.4 tests/bottom_hud.lua
--
-- Sprawdza na atrapie OTClienta:
--  1) computeBottomHud - same liczby, dla wielu szerokosci okna i paneli bocznych,
--  2) updateBottomLayout - kotwice i marginesy w obu widokach, przelaczanie, brak
--     zbednych zapisow (setMargin* budzi uklad nawet bez zmiany wartosci),
--  3) getBottomOverlayOffset na linii nakladek,
--  4) game_healthinfo: kule po bokach bloku i pasek doswiadczenia z dymkiem,
--  5) game_skills: wzor na doswiadczenie, schowane wiersze, wysokosc okna.
-- Nie sprawdza samego silnika ukladu OTClienta (kotwic z .otui) - to widac tylko w grze.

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

-- === atrapa klienta ===
AnchorTop, AnchorBottom, AnchorLeft, AnchorRight = 'top', 'bottom', 'left', 'right'
AnchorHorizontalCenter, AnchorVerticalCenter = 'hcenter', 'vcenter'
g_clock = {millis = function() return 0 end}
local settings = {classicView = false}
g_settings = {
	getBoolean = function(key) return settings[key] and true or false end,
	getNumber = function(key) return tonumber(settings[key]) or 0 end,
	set = function(key, value) settings[key] = value end,
}
local mobile = false
g_app = {isMobile = function() return mobile end}
function tr(text, ...) return select('#', ...) > 0 and string.format(text, ...) or text end

local writes = 0 -- ile razy wolano jakikolwiek setMargin*/addAnchor/setHeight/show/hide
local function widget(id, rect)
	local w = {id = id, x = 0, y = 0, width = 0, height = 0, margins = {left = 0, right = 0, top = 0, bottom = 0},
		anchors = {}, visible = true, children = {}}
	for key, value in pairs(rect or {}) do w[key] = value end
	function w:getId() return self.id end
	function w:getX() return self.x end
	function w:getY() return self.y end
	function w:getWidth() return self.width end
	function w:getHeight() return self.height end
	function w:setHeight(value) writes = writes + 1; self.height = value end
	function w:isVisible() return self.visible end
	function w:isExplicitlyVisible() return self.visible end
	function w:setPhantom(value) self.phantom = value end
	function w:show() writes = writes + 1; self.visible = true end
	function w:hide() writes = writes + 1; self.visible = false end
	function w:isDestroyed() return false end
	for _, side in ipairs({'Left', 'Right', 'Top', 'Bottom'}) do
		local key = side:lower()
		w['getMargin' .. side] = function(self) return self.margins[key] end
		w['setMargin' .. side] = function(self, value) writes = writes + 1; self.margins[key] = value end
	end
	function w:addAnchor(edge, hooked, hookedEdge)
		writes = writes + 1
		self.anchors[edge] = hooked .. '.' .. hookedEdge
	end
	function w:getChildById(childId) return self.children[childId] end
	function w:recursiveGetChildById(childId)
		if self.children[childId] then return self.children[childId] end
		for _, child in pairs(self.children) do
			local found = child:recursiveGetChildById(childId)
			if found then return found end
		end
		return nil
	end
	function w:setPercent(value) self.percent = value end
	function w:setText(value) self.text = value end
	function w:setTooltip(value) self.tooltip = value end
	return w
end

-- ============================================================================
-- 1) game_interface: liczby
-- ============================================================================
dofile(CLIENT .. 'game_interface/gameinterface.lua')

local ORB, GAP, CHROME, BUTTON = 128, 4, 56, 37

-- ekran ze zgloszenia: okno 1920, lewy panel do 245, prawe od 1432
local hud = computeBottomHud(1920, 245, 1432)
check('1920: 10 przyciskow', hud.buttons == 10 and hud.blockWidth == CHROME + 10 * BUTTON)
check('1920: blok na srodku okna', hud.healthOrbLeft == math.floor((1920 - (426 + 2 * (ORB + GAP))) / 2))
check('1920: kula hp tuz przed blokiem', hud.healthOrbLeft + ORB + GAP == hud.blockLeft)
check('1920: kula many tuz za blokiem', hud.manaOrbLeft == hud.blockLeft + hud.blockWidth + GAP)
check('1920: czat 2,2 raza wezszy niz dawne 1139 px', hud.chatWidth == math.floor((1432 - 245 - 48) / 2.2))
check('1920: czat w rogu, nie nad kula', hud.chatLeft == 6 and hud.chatRaised == false)
check('1920: czat konczy sie przed kula hp', hud.chatLeft + hud.chatWidth + 10 <= hud.healthOrbLeft)

-- bez paneli bocznych czat nie rosnie w nieskonczonosc - ogranicza go kula
hud = computeBottomHud(1920, 0, 1920)
check('bez paneli: czat do kuli hp', hud.chatRaised == false and hud.chatLeft + hud.chatWidth + 10 <= hud.healthOrbLeft)

-- srodek okna pod prawym panelem: blok dosuwa sie do panelu
hud = computeBottomHud(1600, 0, 900)
check('blok nie wchodzi pod prawy panel', hud.manaOrbLeft + ORB <= 900)
check('blok dosuniety do panelu', hud.manaOrbLeft + ORB == 900)

-- waskie okno: mniej przyciskow, czat nad kula
hud = computeBottomHud(1000, 200, 800)
check('waskie okno: blok zwezony', hud.buttons < 10 and hud.buttons >= 6)
check('waskie okno: czat nad kula', hud.chatRaised == true and hud.chatWidth >= 260)

-- brak miejsca nawet na najwezszy blok: srodek wolnego miejsca, po rowno pod panele
hud = computeBottomHud(800, 200, 600)
local total = hud.blockWidth + 2 * (ORB + GAP)
check('bez miejsca: 6 przyciskow', hud.buttons == 6)
check('bez miejsca: wysrodkowany miedzy panelami',
	math.abs((hud.healthOrbLeft - 200) - (600 - (hud.healthOrbLeft + total))) <= 1)

-- smieci na wejsciu nie wywracaja liczenia
hud = computeBottomHud(0, 0, 0)
check('zerowe okno: bez bledu i bez ujemnych szerokosci', hud.chatWidth >= 0 and hud.blockWidth > 0)
hud = computeBottomHud(nil, nil, nil)
check('nil na wejsciu: bez bledu', hud.chatWidth >= 0)
hud = computeBottomHud(1920, 1500, 300)
check('odwrocone krawedzie: bez bledu', hud.blockWidth > 0 and hud.chatWidth >= 0)

-- przeglad: niezmienniki dla wielu okien i ukladow paneli
local sweepOk, sweepCount = true, 0
for rootWidth = 800, 2600, 20 do
	for leftPanels = 0, 3 do
		for rightPanels = 1, 3 do
			local leftEdge = leftPanels * 245
			local rightEdge = rootWidth - rightPanels * 245
			if rightEdge - leftEdge >= 200 then
				sweepCount = sweepCount + 1
				local h = computeBottomHud(rootWidth, leftEdge, rightEdge)
				local all = h.blockWidth + 2 * (ORB + GAP)
				local ok = h.buttons >= 6 and h.buttons <= 10
					and h.blockWidth == CHROME + h.buttons * BUTTON
					and h.blockLeft == h.healthOrbLeft + ORB + GAP
					and h.manaOrbLeft == h.blockLeft + h.blockWidth + GAP
					and h.chatWidth > 0 and h.chatLeft == 6
				if all <= rightEdge - leftEdge then
					-- miesci sie: caly blok miedzy panelami
					ok = ok and h.healthOrbLeft >= leftEdge and h.manaOrbLeft + ORB <= rightEdge
					-- i na srodku okna, o ile panele na to pozwalaja
					local centered = math.floor((rootWidth - all) / 2)
					if centered >= leftEdge and centered + all <= rightEdge then
						ok = ok and h.healthOrbLeft == centered
					end
				end
				if h.chatRaised then
					ok = ok and h.chatLeft + h.chatWidth <= rootWidth
				else
					ok = ok and h.chatWidth >= 260 and h.chatLeft + h.chatWidth + 10 <= h.healthOrbLeft
				end
				if not ok then
					sweepOk = false
					print(string.format('  przeglad: okno %d, panele %d/%d', rootWidth, leftPanels, rightPanels))
				end
			end
		end
	end
end
check('przeglad ' .. sweepCount .. ' ukladow: niezmienniki', sweepOk and sweepCount > 500)

-- ============================================================================
-- 2) game_interface: kotwice i marginesy
-- ============================================================================
gameRootPanel = widget('gameRootPanel', {width = 1920, height = 1000})
gameLeftPanels = widget('gameLeftPanels', {width = 245, height = 1000})
gameRightPanels = widget('gameRightPanels', {x = 1432, width = 488, height = 1000})
gameBottomActionPanel = widget('gameBottomActionPanel', {height = 40})
gameBottomPanel = widget('gameBottomPanel', {y = 850, height = 150})
gameMapPanel = widget('gameMapPanel', {y = -90, width = 1920, height = 1090})
bottomSplitter = widget('bottomSplitter', {height = 5})
bottomSplitter.margins.bottom = 150
gameChatBase = widget('gameChatBase', {height = 1})
gameBottomOverlayLine = widget('gameBottomOverlayLine', {height = 1})

check('przed pierwszym ukladem getBottomHud = nil', getBottomHud() == nil)

updateBottomLayout()
local info = getBottomHud()
check('rozszerzony: linia czatu od lewej krawedzi okna',
	gameChatBase.anchors.left == 'parent.left' and gameChatBase.anchors.right == 'parent.left'
	and gameChatBase.anchors.bottom == 'parent.bottom')
check('rozszerzony: szerokosc czatu w ujemnym prawym marginesie',
	gameChatBase.margins.left == 6 and gameChatBase.margins.right == -(6 + 517) and gameChatBase.margins.bottom == 0)
check('rozszerzony: nakladki nad paskami akcji',
	gameBottomOverlayLine.anchors.bottom == 'gameBottomActionPanel.top')
check('rozszerzony: paski akcji zwezone do bloku',
	245 + gameBottomActionPanel.margins.left == 747
	and 1432 - gameBottomActionPanel.margins.right == 747 + 426)
check('rozszerzony: paski akcji przy dole okna, nakladki nad paskiem doswiadczenia',
	gameBottomActionPanel.margins.bottom == 0 and gameBottomOverlayLine.margins.bottom == 32)
check('rozszerzony: lewa kolumna konczy sie nad czatem', gameLeftPanels.margins.bottom == 150 + 5 + 2)
check('rozszerzony: getBottomHud', info ~= nil and info.healthOrbX == 615 and info.manaOrbX == 1177
	and info.blockX == 747 and info.blockWidth == 426 and info.expHeight == 32
	and info.orbSize == 128 and info.orbMargin == 6 and info.chatRaised == false)

-- drugie wywolanie nie zapisuje niczego (wolane z onGeometryChange - inaczej petla)
writes = 0
updateBottomLayout()
check('ponowne wywolanie bez zadnego zapisu', writes == 0)

-- splitter przeciagniety: zmienia sie tylko uciecie lewej kolumny
writes = 0
bottomSplitter.margins.bottom = 220
updateBottomLayout()
check('wyzszy czat: kolumna ucieta wyzej, reszta bez zmian', writes == 1 and gameLeftPanels.margins.bottom == 227)

-- bez lewych paneli kolumny nie ma co ucinac
gameLeftPanels.width = 0
updateBottomLayout()
check('bez lewych paneli: brak uciecia', gameLeftPanels.margins.bottom == 0)
gameLeftPanels.width = 245
updateBottomLayout()

-- waskie okno: czat nad kula, podniesiony ponad nia
gameRootPanel.width, gameRightPanels.x = 1000, 800
gameLeftPanels.width = 200
updateBottomLayout()
check('waskie okno: czat podniesiony nad kule',
	getBottomHud().chatRaised == true and gameChatBase.margins.bottom == 128 + 6 + 10)
check('waskie okno: kolumna ucieta razem z podniesieniem',
	gameLeftPanels.margins.bottom == 144 + 220 + 5 + 2)
-- trzy paski akcji sa wyzsze niz kula - czat idzie nad blok
gameBottomActionPanel.height = 120
updateBottomLayout()
check('trzy paski: czat nad blokiem', gameChatBase.margins.bottom == 120 + 32 + 10)
gameBottomActionPanel.height = 40
gameRootPanel.width, gameRightPanels.x, gameLeftPanels.width = 1920, 1432, 245
updateBottomLayout()
check('powrot do szerokiego okna: czat znowu na dole', gameChatBase.margins.bottom == 0)

-- 3) linia nakladek: wysokosc srodkowego bloku
gameBottomOverlayLine.y = 1000 - 32 - 40
check('rozszerzony: nakladki podniesione o blok', getBottomOverlayOffset() == 72)

-- widok klasyczny: wszystko wraca na miejsce z .otui
settings.classicView = true
updateBottomLayout()
check('klasyczny: getBottomHud = nil', getBottomHud() == nil)
check('klasyczny: linia czatu miedzy panelami na paskach akcji',
	gameChatBase.anchors.left == 'gameLeftPanels.right' and gameChatBase.anchors.right == 'gameRightPanels.left'
	and gameChatBase.anchors.bottom == 'gameBottomActionPanel.top')
check('klasyczny: nakladki nad czatem', gameBottomOverlayLine.anchors.bottom == 'gameBottomPanel.top')
check('klasyczny: marginesy wyzerowane',
	gameChatBase.margins.left == 0 and gameChatBase.margins.right == 0 and gameChatBase.margins.bottom == 0
	and gameBottomActionPanel.margins.left == 0 and gameBottomActionPanel.margins.right == 0
	and gameBottomActionPanel.margins.bottom == 0 and gameBottomOverlayLine.margins.bottom == 0
	and gameLeftPanels.margins.bottom == 0)
writes = 0
updateBottomLayout()
check('klasyczny: ponowne wywolanie bez zapisu', writes == 0)
-- mapa konczy sie na gornej krawedzi czatu
gameMapPanel.y, gameMapPanel.height = 0, 810
gameBottomOverlayLine.y = 810
check('klasyczny: zero podniesienia', getBottomOverlayOffset() == 0)
gameBottomPanel.visible = false
gameBottomOverlayLine.y = 700
check('schowany czat poza blokiem nic nie zaslania', getBottomOverlayOffset() == 0)
gameBottomPanel.visible = true

-- mobile zachowuje sie jak klasyczny, nawet bez classicView
settings.classicView = false
mobile = true
writes = 0
updateBottomLayout()
check('mobile: stary uklad, bez zapisow', getBottomHud() == nil and writes == 0)
mobile = false

-- i z powrotem do rozszerzonego
gameMapPanel.y, gameMapPanel.height = -90, 1090
updateBottomLayout()
check('powrot do rozszerzonego', getBottomHud() ~= nil and gameChatBase.anchors.left == 'parent.left'
	and gameBottomOverlayLine.margins.bottom == 32)

-- przezroczysty czat: panel czatu i uchwyt nad nim przepuszczaja mysz
setChatMousePassThrough(true)
check('przezroczysty czat: panel i uchwyt nie lapia myszy',
	gameBottomPanel.phantom == true and bottomSplitter.phantom == true)
setChatMousePassThrough(nil)
check('powrot: panel i uchwyt znowu lapia mysz',
	gameBottomPanel.phantom == false and bottomSplitter.phantom == false)

-- brak widgetow (modul jeszcze nie wystartowal): cicho
local savedBase = gameChatBase
gameChatBase = nil
check('bez linii czatu: bez bledu', pcall(updateBottomLayout))
gameChatBase = savedBase

-- ============================================================================
-- 4) game_healthinfo: kule i pasek doswiadczenia
-- ============================================================================
local interfaceHud = getBottomHud()
local interface = {
	getBottomHud = function() return interfaceHud end,
	getBottomOverlayOffset = function() return 157 end,
	getBottomOverlayInsets = function() return 269, 512 end,
}
-- game_skills w osobnym srodowisku (jak sandbox klienta), bo ma wlasne onLevelChange itd.
local skillsEnv = setmetatable({}, {__index = _G})
assert(loadfile(CLIENT .. 'game_skills/skills.lua', 't', skillsEnv))()
modules = {game_interface = interface, game_skills = skillsEnv}
local hudPlayer = {experience = 5014, level = 8, percent = 37}
function hudPlayer:getExperience() return self.experience end
function hudPlayer:getLevel() return self.level end
function hudPlayer:getLevelPercent() return self.percent end
local hudOnline = true
g_game = {getLocalPlayer = function() return hudOnline and hudPlayer or nil end}
function comma_value(amount)
	local formatted, k = tostring(amount), 0
	repeat
		formatted, k = formatted:gsub('^(-?%d+)(%d%d%d)', '%1,%2')
	until k == 0
	return formatted
end
PlayerStates = setmetatable({}, {__index = function(_, key) return key end})
dofile(CLIENT .. 'game_healthinfo/healthinfo.lua')

overlay = widget('overlay', {x = 0, y = -90, width = 1920, height = 1090})
healthOrb, manaOrb = widget('healthOrb'), widget('manaOrb')
experienceBar = widget('experienceBar')
experienceHud = widget('experienceHud', {height = 0, visible = false})
-- Jak w kliencie po wylogowaniu: isVisible liczy tez ukrytych rodzicow (caly interfejs
-- gry jest wtedy ukryty) i zawsze daje false - pasek musi patrzec na wlasna flage.
experienceHud.isVisible = function() return false end
experienceHud.children.expBar = widget('expBar')
experienceHud.children.levelRing = widget('levelRing')
experienceHud.children.levelRing.children.levelText = widget('levelText')

updateOrbMargins()
check('kula hp przy lewym koncu bloku', healthOrb.margins.left == 615 and healthOrb.margins.bottom == 6)
check('kula many przy prawym koncu bloku', manaOrb.margins.right == 1920 - (1177 + 128) and manaOrb.margins.bottom == 6)
check('kula hp konczy sie przed blokiem, mana zaczyna za nim',
	healthOrb.margins.left + 128 <= 747 and 1920 - manaOrb.margins.right - 128 >= 1173)
check('pasek doswiadczenia widoczny z wysokoscia z game_interface',
	experienceHud.visible == true and experienceHud.height == 32)
writes = 0
updateOrbMargins()
check('kule: ponowne wywolanie bez zapisu', writes == 0)

-- mapa wezsza niz okno (marginesy mapy): kule dalej w tym samym miejscu ekranu
overlay.x, overlay.width = 100, 1720
updateOrbMargins()
check('wezsza mapa: kule licza sie od jej krawedzi',
	overlay.x + healthOrb.margins.left == 615
	and overlay.x + overlay.width - manaOrb.margins.right - 128 == 1177)
overlay.x, overlay.width = 0, 1920

onLevelChange(nil, 8, 37)
check('poziom w kolku', experienceHud.children.levelRing.children.levelText.text == '8')
check('procent na pasku', experienceHud.children.expBar.percent == 37 and experienceBar.percent == 37)
-- dymek: poziom 9 zaczyna sie od 6400 exp, gracz ma 5014
check('dymek: doswiadczenie brakujace do poziomu', experienceHud.tooltip == '1,386 experience left to level 9 (37% done)')
hudPlayer.experience = 5514
onExperienceChange(hudPlayer, 5514)
check('dymek odswieza sie przy zdobyciu doswiadczenia',
	experienceHud.tooltip == '886 experience left to level 9 (37% done)')
hudPlayer.expSpeed = 886 / 3600 * 2 -- 1772 na godzine: pol godziny do poziomu
onExperienceChange(hudPlayer, 5514)
check('dymek z tempem: na godzine i czas do poziomu', experienceHud.tooltip ==
	'886 experience left to level 9 (37% done)\n1,772 experience per hour\nNext level in 0 hours and 30 minutes')
hudPlayer.expSpeed = 0
hudPlayer.experience = 9000000
onExperienceChange(hudPlayer, 9000000)
check('doswiadczenie ponad prog: zero, nie liczba ujemna',
	experienceHud.tooltip == '0 experience left to level 9 (37% done)')
hudPlayer.experience = 5014
modules.game_skills = nil
onLevelChange(nil, 8, 37)
check('bez game_skills: stary dymek zamiast bledu', experienceHud.tooltip == 'You have 37% to advance to level 9.')
modules.game_skills = skillsEnv
hudOnline = false
check('bez gracza: bez bledu', pcall(onLevelChange, nil, 8, 37))
hudOnline = true

-- widok klasyczny: kule w rogach czatu jak dawniej, pasek doswiadczenia schowany
interfaceHud = nil
updateOrbMargins()
check('klasyczny: kule w rogach czatu',
	healthOrb.margins.left == 269 and manaOrb.margins.right == 512 and healthOrb.margins.bottom == 6 + 157)
check('klasyczny: pasek doswiadczenia schowany', experienceHud.visible == false)

-- stary game_interface bez getBottomHud (kolejnosc ladowania): bez bledu
interface.getBottomHud = nil
check('brak getBottomHud: bez bledu', pcall(updateOrbMargins))

-- ============================================================================
-- 5) game_skills
-- ============================================================================
-- wzor klienta = wzor silnika (Player::getExpForLevel), liczony tu na liczbach calkowitych
local formulaOk = true
for level = 1, 3000 do
	local server = (((level - 6) * level + 17) * level - 12) // 6 * 100
	if skillsEnv.expForLevel(level) ~= server then formulaOk = false end
end
check('expForLevel zgodne z silnikiem dla poziomow 1-3000', formulaOk)
check('poziom 8 to 4200, poziom 9 to 6400', skillsEnv.expForLevel(8) == 4200 and skillsEnv.expForLevel(9) == 6400)
check('expToAdvance', skillsEnv.expToAdvance(8, 5014) == 1386)

local skillsSource = assert(io.open(CLIENT .. 'game_skills/skills.lua')):read('a')
local hiddenList = skillsSource:match('local HIDDEN_WIDGETS = (%b{})') or ''
check('Experience i Level schowane w oknie Skills',
	hiddenList:find("'experience'", 1, true) ~= nil and hiddenList:find("'level'", 1, true) ~= nil)
check('Regeneration Time, Stamina i Fishing zostaja',
	not hiddenList:find('regenerationTime', 1, true) and not hiddenList:find('stamina', 1, true)
	and not (skillsSource:match('local HIDDEN_SKILLS = (%b{})') or '6'):find('6', 1, true))

-- wysokosc okna: tyle, ile zajmuja widoczne wiersze
local function row(height, visible)
	local r = widget('row', {height = height, visible = visible})
	r.margins.bottom = 2
	return r
end
local contents = widget('contentsPanel')
contents.margins.top, contents.margins.bottom = 22, 3
function contents:getPaddingTop() return 0 end
function contents:getPaddingBottom() return 0 end
local rows = {row(15, false), row(21, false), row(21, true), row(21, true), row(21, true), row(14, false)}
function contents:getChildren() return rows end
local skillsWindow = widget('skillWindow', {height = 148})
skillsWindow.children.contentsPanel = contents
function skillsWindow:setContentMinimumHeight(value) self.contentMin = value end
function skillsWindow:setContentMaximumHeight(value) self.contentMax = value end
function skillsWindow:setContentHeight(value) self.height = 25 + value end
skillsEnv.skillsWindow = skillsWindow

skillsEnv.fitWindowToRows()
check('okno Skills: limit = trzy widoczne wiersze', skillsWindow.contentMax == 69 and skillsWindow.contentMin == 44)
check('okno Skills: za wysokie okno zmniejszone do wierszy', skillsWindow.height == 25 + 69)
skillsWindow.height = 70
skillsEnv.fitWindowToRows()
check('okno Skills: zwezonego przez gracza nie rozciagamy', skillsWindow.height == 70)
rows[4].height = 15 -- gracz schowal pasek postepu w jednym wierszu
skillsWindow.height = 148
skillsEnv.fitWindowToRows()
check('okno Skills: nizszy wiersz = nizszy limit', skillsWindow.contentMax == 63 and skillsWindow.height == 25 + 63)
for _, r in ipairs(rows) do r.visible = false end
skillsWindow.contentMax = nil
skillsEnv.fitWindowToRows()
check('okno Skills: bez wierszy niczego nie ustawia', skillsWindow.contentMax == nil)

print(string.format('bottom_hud: %d ok, %d bledow', passed, failed))
os.exit(failed == 0 and 0 or 1)
