-- Test klienta: okno Spells pamieta stan (game_spelltree.getAssignableSpells), Assign Spell w pasku
-- akcji (game_actionbar.assignSpell) pokazuje tylko czary drzewka z punktami i wpisem w spells.xml,
-- tekst ze slowami czaru drzewka zamienia sie w czar, pasek cooldownow bierze ikone sztandaru.
-- Atrapa UI: kazdy widget przyjmuje kazde wywolanie (zapisuje teksty i obrazki).
--   cd ~/tfs1098/server && lua5.4 tests/assign_spell_client.lua

local checks, failures = 0, 0
local function check(cond, label)
	checks = checks + 1
	if not cond then
		failures = failures + 1
		print("FAIL: " .. label)
	end
end

local CLIENT = "../client/otcv8-dev-master/modules/"

-- Atrapa widgetu ----------------------------------------------------------------
local Widget = {}
local function newWidget(kind)
	local w = {kind = kind, children = {}, props = {}, destroyed = false}
	return setmetatable(w, Widget)
end
-- Nieznane pole = dziecko-widget, ktore da sie tez wywolac (widget:hide() itp. nic nie robi).
Widget.__call = function() return nil end
Widget.__index = function(self, key)
	local method = rawget(Widget, key)
	if method then return method end
	-- dziecko po id (window.spellList, item.image...)
	local child = newWidget(key)
	rawset(self, key, child)
	return child
end
function Widget:setText(t) self.props.text = t end
function Widget:getText() return self.props.text or "" end
function Widget:setImageSource(s) self.props.image = s end
function Widget:setImageClip(c) self.props.clip = c end
function Widget:setId(id) self.props.id = id end
function Widget:getId() return self.props.id or 1 end
function Widget:destroy() self.destroyed = true if self.onDestroy then self.onDestroy(self) end end
function Widget:isDestroyed() return self.destroyed end
function Widget:destroyChildren() self.children = {} end
function Widget:getChildren() return self.children end
function Widget:getParent() return newWidget("parent") end
function Widget:setVisible(v) self.props.visible = v end
function Widget:show() end
function Widget:raise() end
function Widget:focus() end
function Widget:setOn(v) self.props.on = v end
function Widget:isOn() return self.props.on == true end
-- pasek akcji: widoczny = wlaczony (setOn w show()); okna bez setOn - wedlug setVisible
function Widget:isVisible() if self.props.on ~= nil then return self.props.on end return self.props.visible ~= false end
function Widget:getX() return self.props.x or 0 end
function Widget:getWidth() return self.props.width or 0 end
function Widget:setEnabled() end
function Widget:ensureChildVisible() end
function Widget:getChildById(id)
	for _, child in ipairs(self.children) do
		if child.props.id == id then return child end
	end
	return self[id]
end

g_ui = {}
function g_ui.createWidget(kind, parent)
	local w = newWidget(kind)
	if parent then parent.children[#parent.children + 1] = w end
	return w
end
function g_ui.loadUI() return newWidget("window") end
function g_ui.getRootWidget() return newWidget("root") end
function g_ui.importStyle() end

UIRadioGroup = {}
function UIRadioGroup.create()
	local radio = {widgets = {}}
	function radio:addWidget(w) self.widgets[#self.widgets + 1] = w end
	function radio:selectWidget(w) self.selected = w if self.onSelectionChange then self.onSelectionChange(self, w) end end
	function radio:getSelectedWidget() return self.selected end
	function radio:destroy() self.widgets = {} end
	return radio
end

-- Atrapa reszty klienta ---------------------------------------------------------
local files = {["/images/game/spelltree/101.png"] = true, ["/images/game/spelltree/602.png"] = true}
g_resources = {fileExists = function(path) return files[path] == true end}
g_logger = {error = function(m) print("LOG " .. m) end}
local sent = {}
local protocol = {sendExtendedOpcode = function(_, op, data) sent[#sent + 1] = {op, data} end}
g_game = {getProtocolGame = function() return protocol end, isOnline = function() return true end,
	getLocalPlayer = function() return nil end}
local handlers = {}
ProtocolGame = {registerExtendedOpcode = function(op, fn) handlers[op] = fn end, unregisterExtendedOpcode = function() end}
LocalPlayer = {}
function connect() end
function disconnect() end
function scheduleEvent(fn) return {cancel = function() end} end
function removeEvent() end
function addEvent(fn) fn() end
function tr(s) return s end
rootWidget = newWidget("root")
json = {}
function json.encode() return "{}" end
local nextState
function json.decode() return nextState end
string.trim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
bit32 = {band = function() return 0 end}
MouseLeftButton, MouseRightButton = 1, 2

modules = {}

-- Okno Spells ---------------------------------------------------------------------
local env = setmetatable({}, {__index = _G})
assert(loadfile(CLIENT .. "game_spelltree/spell_descriptions.lua", "t", env))()
check(type(env.SPELL_DESCRIPTIONS) == "table", "opisy czarow wczytane (jak scripts w spelltree.otmod)")
local count = 0
for _ in pairs(env.SPELL_DESCRIPTIONS) do count = count + 1 end
check(count == 324, "opis dla kazdego z 324 czarow (jest " .. count .. ")")
local chunk = assert(loadfile(CLIENT .. "game_spelltree/spelltree.lua", "t", env))
chunk()
env.init()
modules.game_spelltree = env
check(type(handlers[71]) == "function", "okno Spells slucha opcode 71")

local function node(id, name, points, cast)
	return {id = id, name = name, row = 0, col = 0, requires = {}, points = points, canAdd = true, cast = cast}
end
nextState = {action = "state", level = 50, available = 49, spent = 3, maxPoints = 10, rowLevels = {1}, chosen = "juggernaut",
	trees = {{key = "juggernaut", name = "Juggernaut", info = "", nodes = {
		node(101, "Crushing Blow", 2, {sid = 10101, words = "crushing blow", mana = 10, cd = 2000, group = 1}),
		node(102, "Iron Skin", 0, {sid = 10102, words = "iron skin", mana = 0, cd = 3000, group = 3}),
		node(105, "Stone Hide", 1, nil),
		node(602, "War Banner", 1, {sid = 210, words = "war banner", mana = 0, cd = 1000, group = 3}),
	}}}}
local heard = 0
local stop = env.addStateListener(function() heard = heard + 1 end)
handlers[71](protocol, 71, "x")
check(heard == 1, "sluchacz dostal nowy stan")
stop()
handlers[71](protocol, 71, "x")
check(heard == 1, "wypisany sluchacz nic nie dostaje")

local entry, lines = env.describeSpell(101, 0, 10)
check(entry.kind == "Attack" and entry.cost == "Mana 10, cooldown 2 s", "Crushing Blow: typ i koszt")
local joined = table.concat(lines, " ")
check(joined:find("for 125%% weapon damage") and joined:find("5%% of your armour") and joined:find("25%% chance"),
	"0 pkt: wartosci dla 1 punktu (" .. joined .. ")")
_, lines = env.describeSpell(101, 10, 10)
joined = table.concat(lines, " ")
check(joined:find("170%% weapon") and joined:find("70%% chance"), "10 pkt: wartosci maksymalne")
_, lines = env.describeSpell(103, 4, 10)
check(table.concat(lines, " "):find("daze it for 1.4 s"), "4 pkt: wartosc posrednia z ulamkiem")
for _, line in ipairs(lines) do check(#line <= 58, "zawijanie do 58 znakow") end
check(env.describeSpell(99999) == nil, "brak opisu = nil")
local tooLong, unresolved = 0, 0
for id in pairs(env.SPELL_DESCRIPTIONS) do
	local _, ls = env.describeSpell(id, 5, 10)
	for _, line in ipairs(ls) do
		if #line > 70 then tooLong = tooLong + 1 end
		if line:find("{%d}") or line:find("?", 1, true) and line:find(" %?") then unresolved = unresolved + 1 end
	end
end
check(tooLong == 0 and unresolved == 0, "wszystkie opisy: zawiniete i bez pustych miejsc")

local list = env.getAssignableSpells()
check(#list == 2, "do przypisania: czary z punktem i wpisem (jest " .. #list .. ")")
check(list[1].name == "Crushing Blow" and list[1].id == 10101 and list[1].icon == "/images/game/spelltree/101", "Crushing Blow z ikona")
check(list[2].name == "War Banner" and list[2].id == 210, "sztandar ze starym id")
check(env.treeIdForSpellId(210) == 602, "sztandar: id w drzewku po spellid")

-- Pasek akcji ---------------------------------------------------------------------
SpellInfo = {Default = {["Light Healing"] = {words = "exura", id = 1, group = {[2] = 1000}, exhaustion = 1000, mana = 20, icon = "x"}}}
local abEnv = setmetatable({}, {__index = _G})
local abChunk = assert(loadfile(CLIENT .. "game_actionbar/actionbar.lua", "t", abEnv))
abChunk()
check(type(abEnv.assignSpell) == "function", "actionbar wczytany")
-- settings i TYPE to lokalne w actionbar.lua - wyciagamy je z domkniecia assignSpell/assignText
local function upvalue(fn, name)
	for i = 1, 60 do
		local n, v = debug.getupvalue(fn, i)
		if not n then break end
		if n == name then return v end
	end
end
abEnv.settings = upvalue(abEnv.assignSpell, "settings")
abEnv.TYPE = upvalue(abEnv.assignSpell, "TYPE") or upvalue(abEnv.assignText, "TYPE")
check(abEnv.settings ~= nil and abEnv.TYPE ~= nil, "settings i TYPE z actionbar.lua")
local setupCalls = 0
abEnv.setupButton = function() setupCalls = setupCalls + 1 end
abEnv.destroyAssignWindows = function() end

local button = newWidget("button")
button.props.id = 7
button.type, button.autoSay = 0, false
local okWindow
local realLoad = g_ui.loadUI
g_ui.loadUI = function(...) okWindow = realLoad(...) return okWindow end
abEnv.assignSpell(button)
local items = okWindow.spellList.children
check(#items == 2, "Assign Spell: 2 czary drzewka, bez czarow Tibii (jest " .. #items .. ")")
check(items[1].props.text == "Crushing Blow\ncrushing blow", "tekst pozycji: nazwa i slowa")
check(items[1].image.props.image == "/images/game/spelltree/101", "ikona z okna Spells")
check(okWindow.checkPanel.props.visible == false, "filtr wokacji schowany")
okWindow.buttonOk.onClick()
local saved = abEnv.settings[7]
check(saved and saved.type == abEnv.TYPE.SPELL and saved.spellData.words == "crushing blow" and saved.spellData.id == 10101,
	"zapisany czar na przycisku")
check(saved.spellData.cd == 2 and saved.spellData.mana == 10 and saved.spellData.group[1] == 1, "cooldown, mana, grupa")

-- tekst ze slowami czaru drzewka -> czar; slowa Tibii -> zwykly tekst
abEnv.assignText(button)
okWindow.text.props.text = "crushing blow"
okWindow.checkPanel.tick = okWindow.checkPanel.tick or newWidget("tick")
okWindow.checkPanel.tick.isChecked = function() return false end
okWindow.buttonOk.onClick()
check(abEnv.settings[7].type == abEnv.TYPE.SPELL and abEnv.settings[7].spellData.id == 10101, "wpisane slowa czaru drzewka = czar")
abEnv.assignText(button)
okWindow.text.props.text = "exura"
okWindow.checkPanel.tick = newWidget("tick")
okWindow.checkPanel.tick.isChecked = function() return false end
okWindow.buttonOk.onClick()
check(abEnv.settings[7].type == abEnv.TYPE.TEXT, "slowa starego czaru Tibii zostaja tekstem")

-- pusta lista
nextState = {action = "state", level = 1, available = 0, spent = 0, maxPoints = 10, rowLevels = {1}, chosen = "", trees = {}}
handlers[71](protocol, 71, "x")
abEnv.assignSpell(button)
check(#okWindow.spellList.children == 0 and okWindow.preview.props.text:find("Spells window"), "pusta lista: podpowiedz o oknie Spells")

-- Czar drzewka sam wchodzi na pasek i z niego schodzi ---------------------------------
local written = 0
g_resources.writeFileContents = function() written = written + 1 end
g_settings = {getBoolean = function(key) return key == "actionbar1" end}
g_keyboard = {bindKeyPress = function() end, unbindKeyPress = function() end}
modules.client_profiles = {getSettingsFilePath = function(f) return "/settings/profile_1/" .. f end}
modules.game_interface = {}
for _, f in ipairs({"getBottomActionPanel", "getLeftActionPanel", "getRightActionPanel", "getRootPanel"}) do
	modules.game_interface[f] = function() return newWidget(f) end
end
abEnv.online()
local bars = upvalue(abEnv.createActionBars, "actionBars")
-- w kliencie puste pole widgetu to nil; w atrapie kazde nieznane pole jest widgetem
for _, bar in ipairs(bars) do rawset(bar, "locked", false) end
local tabBar = bars[1].tabBar
check(#tabBar.children == 50 and #bars[2].tabBar.children == 0, "pasek 1 wlaczony (50 przyciskow), 2 wylaczony")
-- widac 12 przyciskow (36 px + 1 px odstepu)
tabBar.props.x, tabBar.props.width = 0, 12 * 37
for i, child in ipairs(tabBar.children) do child.props.x, child.props.width = (i - 1) * 37, 36 end
local function live() return upvalue(abEnv.assignSpell, "settings") end
local function spellsOnBar()
	local found = {}
	for id, config in pairs(live()) do
		if type(config) == "table" and config.type == abEnv.TYPE.SPELL then found[id] = config.spellData.id end
	end
	return found
end
local function countOf(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
local function treeState(points)
	return {action = "state", level = 50, available = 40, spent = 3, maxPoints = 10, rowLevels = {1}, chosen = "juggernaut",
		trees = {{key = "juggernaut", name = "Juggernaut", info = "", nodes = {
			node(101, "Crushing Blow", points[101] or 0, {sid = 10101, words = "crushing blow", mana = 10, cd = 2000, group = 1}),
			node(102, "Iron Skin", points[102] or 0, {sid = 10102, words = "iron skin", mana = 0, cd = 3000, group = 3}),
			node(103, "Shield Bash", points[103] or 0, {sid = 10103, words = "shield bash", mana = 15, cd = 4000, group = 1}),
			node(105, "Stone Hide", points[105] or 0, nil),
			node(602, "War Banner", points[602] or 0, {sid = 210, words = "war banner", mana = 0, cd = 1000, group = 3}),
		}}}}
end
local function push(points) nextState = treeState(points) handlers[71](protocol, 71, "x") end

push({[101] = 2, [602] = 1})
check(countOf(spellsOnBar()) == 0, "pierwszy stan po wejsciu tylko zapamietany (pasek wspolny dla profilu)")
live()["1.1"] = {type = abEnv.TYPE.TEXT, sayText = "hi"}
live()["1.2"] = {hotkey = "F2"}
live()["1.5"] = {type = abEnv.TYPE.SPELL, spellData = {id = 10101, words = "crushing blow"}}
written = 0
push({[101] = 2, [602] = 1, [102] = 1, [105] = 1})
local on = spellsOnBar()
check(on["1.2"] == 10102 and live()["1.2"].hotkey == "F2", "nowy czar na pierwszym wolnym przycisku, hotkey zostaje")
check(live()["1.2"].spellData.words == "iron skin" and live()["1.2"].spellData.source == env.iconFor(102),
	"dane czaru jak z Assign Spell")
check(countOf(on) == 2 and written == 1, "pasyw nie trafia na pasek, zapis ustawien")
push({[101] = 3, [602] = 1, [102] = 2, [105] = 1})
check(countOf(spellsOnBar()) == 2, "kolejny punkt w tym samym czarze nie dubluje przycisku")
for i = 3, 12 do if i ~= 5 then live()["1." .. i] = {type = abEnv.TYPE.TEXT, sayText = "x"} end end
push({[101] = 3, [602] = 1, [102] = 2, [105] = 1, [103] = 1})
check(spellsOnBar()["1.13"] == 10103, "widoczne przyciski zajete - czar na pierwszy wolny dalej")
written = 0
push({})
on = spellsOnBar()
check(countOf(on) == 0, "Reset zdejmuje z paska wszystkie zresetowane czary (zostalo " .. countOf(on) .. ")")
check(live()["1.2"] and live()["1.2"].hotkey == "F2" and live()["1.2"].type == nil, "po zdjeciu hotkey przycisku zostaje")
check(live()["1.5"] == nil and live()["1.13"] == nil, "przycisk bez hotkeya wraca do pustego")
check(live()["1.1"].type == abEnv.TYPE.TEXT and written == 1, "inne akcje nietkniete, zapis ustawien")
push({[102] = 1})
check(spellsOnBar()["1.2"] == 10102, "po resecie nowy punkt znowu dodaje czar")

-- Menu paska: Assign All Spells i Clear All Slots ------------------------------------
local told = {}
modules.game_textmessage = {
	displayStatusMessage = function(t) told[#told + 1] = "ok:" .. t end,
	displayFailureMessage = function(t) told[#told + 1] = "fail:" .. t end,
}
tr = function(s, ...) return string.format(s, ...) end
push({[101] = 1, [102] = 1, [103] = 1, [105] = 2, [602] = 1})
check(countOf(spellsOnBar()) == 4, "nowe punkty: czary same weszly na pasek")
-- gracz zdjal dwa czary recznie (Clear Action) - Assign All Spells ma je przywrocic
for id, sid in pairs(spellsOnBar()) do
	if sid == 10101 or sid == 210 then live()[id] = nil end
end
local before = countOf(spellsOnBar())
abEnv.assignAllSpells(bars[1])
on = spellsOnBar()
local ids = {}
for _, sid in pairs(on) do ids[sid] = (ids[sid] or 0) + 1 end
check(ids[10101] == 1 and ids[10102] == 1 and ids[10103] == 1 and ids[210] == 1 and countOf(on) == 4,
	"Assign All Spells: wszystkie czary z punktami, kazdy raz (bylo " .. before .. ", jest " .. countOf(on) .. ")")
check(told[#told] == "ok:Added " .. (4 - before) .. " spells to the action bar.", "komunikat o dodaniu (" .. tostring(told[#told]) .. ")")
abEnv.assignAllSpells(bars[1])
check(told[#told] == "ok:All your spells are already on the action bar.", "drugi raz: nic nowego")
rawset(bars[1], "locked", true)
local n = #told
abEnv.assignAllSpells(bars[1])
check(#told == n, "zablokowany pasek: nic sie nie dzieje")
rawset(bars[1], "locked", false)

local boxes = {}
displayGeneralBox = function(title, message, buttons, onEnter, onEscape)
	local box = newWidget("box")
	box.title, box.buttons, box.onEnter, box.onEscape = title, buttons, onEnter, onEscape
	boxes[#boxes + 1] = box
	return box
end
live()["1.40"] = {type = abEnv.TYPE.ITEM, itemId = 3031, hotkey = "F9"}
abEnv.confirmClearAllSlots(bars[1])
local box = boxes[#boxes]
check(box and box.title == "Clear All Slots" and box.buttons[1].text == "Yes", "Clear All Slots pyta o potwierdzenie")
box.onEnter()
check(countOf(spellsOnBar()) == 4 and box.destroyed, "Enter tylko zamyka okno, nic nie czysci")
abEnv.confirmClearAllSlots(bars[1])
written = 0
boxes[#boxes].buttons[1].callback()
local left = 0
for id, config in pairs(live()) do
	if type(config) == "table" and config.type and config.type ~= abEnv.TYPE.BLANK and id:match("^1%.") then left = left + 1 end
end
check(left == 0 and written == 1, "Yes: pasek 1 pusty (czary, teksty, przedmioty), zapis ustawien")
check(live()["1.2"].hotkey == "F2" and live()["1.40"].hotkey == "F9", "hotkeye zostaja")
abEnv.assignAllSpells(bars[1])
check(countOf(spellsOnBar()) == 4 and spellsOnBar()["1.1"] == 10101, "po wyczyszczeniu Assign All Spells od pierwszego przycisku")
push({})
abEnv.assignAllSpells(bars[1])
check(told[#told]:find("^fail:You have no spells yet"), "bez czarow: podpowiedz o oknie Spells")

print(string.format("assign_spell_client: %d sprawdzen, %d bledow", checks, failures))
os.exit(failures == 0 and 0 or 1)
