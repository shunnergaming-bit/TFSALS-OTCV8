-- Test przezroczystego czatu (klient, opcja transparentChat w widoku rozszerzonym).
-- Uruchamianie z katalogu serwera:  lua5.4 tests/chat_fade.lua
--
-- Z game_console/console.lua bierze tylko blok miedzy znacznikami
-- ">>> transparent chat" i "<<< transparent chat" (caly modul wymagalby atrapy
-- polowy klienta) i sprawdza go na atrapie widgetow:
--  - kiedy czat znika, a kiedy nie (opcja, widok, mobile, wlaczony czat),
--  - co dokladnie znika i ze wraca w tym samym stanie,
--  - nowe linie i zakladki powstale w trakcie przezroczystosci,
--  - zaczepy w pozostalym kodzie (enableChat/disableChat/addTab/addTabText/Options).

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
local function read(path) return assert(io.open(CLIENT .. path)):read('a') end

-- === atrapa widgetow ===
local function widget(id, props)
	local w = {id = id, visible = true, phantom = false, enabled = true, children = {},
		image = '#ffffffff', background = '#00000000', border = '#00000000'}
	for key, value in pairs(props or {}) do w[key] = value end
	function w:getId() return self.id end
	function w:isDestroyed() return false end
	function w:isExplicitlyVisible() return self.visible end
	-- jak w kliencie: liczy tez ukrytych rodzicow; kod pod testem nie moze na tym polegac
	function w:isVisible() error('isVisible liczy ukrytych rodzicow - uzyj isExplicitlyVisible') end
	function w:show() self.visible = true end
	function w:hide() self.visible = false end
	function w:setPhantom(value) assert(type(value) == 'boolean'); self.phantom = value end
	function w:isPhantom() return self.phantom end
	function w:setEnabled(value) assert(type(value) == 'boolean'); self.enabled = value end
	function w:setImageColor(value) self.image = value end
	function w:getImageColor() return self.image end
	function w:setBackgroundColor(value) self.background = value end
	function w:getBackgroundColor() return self.background end
	function w:setBorderColor(value) self.border = value end
	function w:getBorderTopColor() return self.border end
	function w:getChildren() return self.children end
	function w:getChildById(childId)
		for _, child in ipairs(self.children) do
			if child.id == childId then return child end
		end
		return nil
	end
	function w:add(child) self.children[#self.children + 1] = child; return child end
	return w
end

local function makeTab(background, border, lines)
	local panel = widget('tabPanel')
	local buffer = panel:add(widget('consoleBuffer', {background = background, border = border}))
	for i = 1, lines do buffer:add(widget('consoleLabel' .. i)) end
	panel:add(widget('consoleScrollBar'))
	return {tabPanel = panel}
end

-- === okno czatu jak w layoucie Flash ===
consolePanel = widget('consolePanel', {image = 'white'})
local toggle = consolePanel:add(widget('toggleChat'))
local prevButton = consolePanel:add(widget('prevChannelButton'))
consoleTabBar = consolePanel:add(widget('consoleTabBar'))
local closeButton = consolePanel:add(widget('closeChannelButton', {visible = false})) -- schowany z innego powodu
consoleContentPanel = consolePanel:add(widget('consoleContentPanel', {phantom = true}))
local sayButton = consolePanel:add(widget('sayModeButton'))
consoleTextEdit = consolePanel:add(widget('consoleTextEdit'))

local tabLocal = makeTab('#15222bff', '#576263ff', 3)
local tabServer = makeTab('#15222bff', '#576263ff', 2)
consoleTabBar.tabs = {tabLocal, tabServer}

local mobile, online, passThrough, passCalls = false, true, false, 0
g_app = {isMobile = function() return mobile end}
g_game = {isOnline = function() return online end}
modules = {game_interface = {setChatMousePassThrough = function(value) passThrough = value; passCalls = passCalls + 1 end}}

-- wlaczanie/wylaczanie czatu tak, jak robi to console.lua: najpierw pole tekstowe,
-- na koncu updateChatFade
local disableCalls = 0
function disableChat()
	disableCalls = disableCalls + 1
	consoleTextEdit:hide()
	updateChatFade()
end
local function enableChat()
	consoleTextEdit:show()
	updateChatFade()
end

-- === blok spod testu ===
local source = read('game_console/console.lua')
local block = source:match('%-%- >>> transparent chat\n(.-)%-%- <<< transparent chat')
check('blok przezroczystego czatu jest w console.lua', block ~= nil)
assert(load(block, 'transparent chat'))()

local function chromeVisible()
	return toggle.visible and prevButton.visible and consoleTabBar.visible and sayButton.visible
end
local function tabFaded(tab)
	local buffer = tab.tabPanel:getChildById('consoleBuffer')
	local bar = tab.tabPanel:getChildById('consoleScrollBar')
	if buffer.background ~= '#00000000' or buffer.image ~= '#ffffff00' or buffer.border ~= '#00000000' then return false end
	if not buffer.phantom or not tab.tabPanel.phantom or tab.tabPanel.enabled or bar.visible then return false end
	for _, label in ipairs(buffer.children) do
		if not label.phantom then return false end
	end
	return true
end
local function tabNormal(tab, background, border)
	local buffer = tab.tabPanel:getChildById('consoleBuffer')
	local bar = tab.tabPanel:getChildById('consoleScrollBar')
	if buffer.background ~= background or buffer.image ~= '#ffffffff' or buffer.border ~= border then return false end
	if buffer.phantom or tab.tabPanel.phantom or not tab.tabPanel.enabled or not bar.visible then return false end
	for _, label in ipairs(buffer.children) do
		if label.phantom then return false end
	end
	return buffer.fadeSaved == nil
end

-- === 1) kiedy czat NIE znika ===
check('na starcie nic nie znika', isChatFaded() == false)
switchMode(true)
check('widok rozszerzony: polprzezroczyste tlo', consolePanel.image == '#ffffff88')
disableChat()
check('opcja wylaczona: wylaczony czat zostaje widoczny', isChatFaded() == false and chromeVisible())
enableChat()

onTransparentChatOption(true, false)
check('opcja wczytana z ustawien nie wylacza czatu', disableCalls == 1 and consoleTextEdit.visible)
check('czat wlaczony (gracz pisze): nic nie znika', isChatFaded() == false and chromeVisible())

-- === 2) znikanie ===
disableChat()
check('czat wylaczony + opcja + widok rozszerzony: przezroczysty', isChatFaded() == true)
check('tlo okna czatu niewidoczne, okno nie lapie myszy',
	consolePanel.image == '#ffffff00' and consolePanel.phantom == true)
check('zakladki i przyciski schowane', not toggle.visible and not prevButton.visible
	and not consoleTabBar.visible and not sayButton.visible)
check('tresc czatu zostaje', consoleContentPanel.visible == true)
check('biezaca i pozostale zakladki: sam tekst, bez myszy', tabFaded(tabLocal) and tabFaded(tabServer))
check('panel czatu i uchwyt przepuszczaja mysz', passThrough == true)

-- ponowne wywolanie niczego nie rusza (i nie nadpisuje zapamietanych kolorow)
local calls = passCalls
updateChatFade()
check('ponowne updateChatFade bez skutku', passCalls == calls)

-- nowa linia i nowa zakladka w trakcie przezroczystosci
local buffer = tabLocal.tabPanel:getChildById('consoleBuffer')
local newLabel = buffer:add(widget('consoleLabel4'))
fadeNewLabel(newLabel)
check('nowa linia nie lapie myszy', newLabel.phantom == true)
local tabPrivate = makeTab('#221100ff', '#aa8800ff', 1)
consoleTabBar.tabs[#consoleTabBar.tabs + 1] = tabPrivate
fadeNewTab(tabPrivate)
check('nowa zakladka od razu przezroczysta', tabFaded(tabPrivate))
fadeNewTab(tabPrivate)
check('drugie przejscie nie gubi zapamietanych kolorow',
	tabPrivate.tabPanel:getChildById('consoleBuffer').fadeSaved.background == '#221100ff')

-- === 3) Enter: czat wraca dokladnie taki, jaki byl ===
enableChat()
check('Enter: czat znowu widoczny', isChatFaded() == false and chromeVisible())
check('tlo okna jak w widoku rozszerzonym, okno lapie mysz',
	consolePanel.image == '#ffffff88' and consolePanel.phantom == false)
check('pole tekstowe widoczne', consoleTextEdit.visible == true)
check('przycisk schowany przed zniknieciem zostaje schowany', closeButton.visible == false)
check('zakladki z wlasnymi kolorami layoutu', tabNormal(tabLocal, '#15222bff', '#576263ff')
	and tabNormal(tabServer, '#15222bff', '#576263ff') and tabNormal(tabPrivate, '#221100ff', '#aa8800ff'))
check('nowa linia znowu klikalna', newLabel.phantom == false)
check('mysz wraca na czat', passThrough == false)
check('nic nie zostaje oznaczone jako schowane',
	toggle.fadeHidden == nil and consoleTabBar.fadeHidden == nil and sayButton.fadeHidden == nil)

-- Enter/Escape po raz drugi: znowu znika, pole tekstowe nie wraca przy kolejnym pokazaniu
disableChat()
check('po wyslaniu wiadomosci czat znowu znika', isChatFaded() == true and consoleTextEdit.visible == false)
check('pole tekstowe nie jest oznaczone jako schowane przez nas', consoleTextEdit.fadeHidden == nil)

-- === 4) widok klasyczny, mobile, opcja ===
switchMode(false)
check('widok klasyczny: czat widoczny z pelnym tlem',
	isChatFaded() == false and consolePanel.image == 'white' and chromeVisible())
check('widok klasyczny: pole tekstowe dalej schowane (czat wylaczony)', consoleTextEdit.visible == false)
switchMode(true)
check('powrot do rozszerzonego: znowu przezroczysty', isChatFaded() == true and consolePanel.image == '#ffffff00')

mobile = true
updateChatFade()
check('mobile: nigdy', isChatFaded() == false)
mobile = false
updateChatFade()

onTransparentChatOption(false, true)
check('odznaczenie opcji przywraca czat', isChatFaded() == false and chromeVisible()
	and consolePanel.image == '#ffffff88')

-- zaznaczenie opcji przez gracza przy wlaczonym czacie przelacza na tryb Enter
enableChat()
local before = disableCalls
onTransparentChatOption(true, true)
check('zaznaczenie opcji wylacza czat i od razu go chowa', disableCalls == before + 1 and isChatFaded() == true)
-- ale nie offline i nie w widoku klasycznym
onTransparentChatOption(false, true)
enableChat()
online = false
before = disableCalls
onTransparentChatOption(true, true)
check('offline: opcja nie rusza trybu czatu', disableCalls == before and isChatFaded() == false)
online = true
onTransparentChatOption(false, true)
switchMode(false)
onTransparentChatOption(true, true)
check('widok klasyczny: opcja nie rusza trybu czatu', disableCalls == before and isChatFaded() == false)

-- brak widgetow (modul jeszcze nie wystartowal)
local savedPanel = consolePanel
consolePanel = nil
check('bez okna czatu: bez bledu', pcall(updateChatFade))
consolePanel = savedPanel

-- === 5) zaczepy w reszcie kodu ===
local rest = source:gsub('%-%- >>> transparent chat\n.-%-%- <<< transparent chat', '')
check('switchMode jest tylko w bloku', not rest:find('function switchMode', 1, true)
	and select(2, block:gsub('function switchMode', '')) == 1)
check('enableChat konczy sie updateChatFade',
	source:find('setTooltip(tr("Disable chat mode, allow to walk using ASDW"))\n  updateChatFade()\nend', 1, true) ~= nil)
check('disableChat konczy sie updateChatFade',
	source:find('setTooltip(tr("Enable chat mode"))\n  updateChatFade()\nend', 1, true) ~= nil)
check('addTab przepuszcza nowa zakladke przez fadeNewTab',
	source:find('processChannelTabMenu)\n    fadeNewTab(tab)', 1, true) ~= nil)
check('addTabText przepuszcza nowa linie przez fadeNewLabel',
	source:find("createWidget('ConsoleLabel', consoleBuffer)\n    fadeNewLabel(label)", 1, true) ~= nil)
check('init wczytuje stan opcji',
	source:find("onTransparentChatOption(modules.client_options.getOption('transparentChat') == true, false)", 1, true) ~= nil)

local options = read('client_options/options.lua')
check('opcja domyslnie wylaczona', options:find('\n  transparentChat = false,\n', 1, true) ~= nil)
check('setOption przekazuje zmiane do czatu',
	options:find('modules.game_console.onTransparentChatOption(value, not force)', 1, true) ~= nil)
local otui = read('client_options/interface.otui')
check('pole wyboru w Options -> Interface, tekst po angielsku',
	otui:find("id: transparentChat\n    !text: tr('Transparent chat, press Enter to type (non-classic view)')", 1, true) ~= nil)

print(string.format('chat_fade: %d ok, %d bledow', passed, failed))
os.exit(failed == 0 and 0 or 1)
