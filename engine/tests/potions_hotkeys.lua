-- Test skrotow klawiszowych pol na mikstury (client/.../modules/game_hotkeys) na atrapie
-- OTClienta. Uruchamianie z katalogu serwera:  lua5.4 tests/potions_hotkeys.lua
--
-- Najwazniejsze: domyslne skroty 1 i 2 dokladaja sie do zapisanej konfiguracji gracza
-- RAZ, nie nadpisuja zajetego klawisza i nie wracaja po usunieciu.

local passed, failed = 0, 0
local function check(label, condition)
	if condition then
		passed = passed + 1
	else
		failed = failed + 1
		print('BLAD: ' .. label)
	end
end

local function copy(value)
	if type(value) ~= 'table' then return value end
	local result = {}
	for k, v in pairs(value) do result[k] = copy(v) end
	return result
end

-- === atrapa klienta ===
local online, chatEnabled, character = false, false, 'Tester'
local potionCalls, bindings, settings = {}, {}, {}

tr = function(text, ...) return select('#', ...) > 0 and string.format(text, ...) or text end
toboolean = function(v) return v == true or v == 'true' or v == 1 end
table.empty = function(t) return t == nil or next(t) == nil end
table.clear = function(t) for k in pairs(t) do t[k] = nil end end
InventorySlotExtra1, InventorySlotExtra3 = 12, 14
g_clock = {millis = function() return 0 end}
function scheduleEvent(fn) fn() end
g_game = {
	isOnline = function() return online end,
	getCharacterName = function() return online and character or '' end,
	getClientVersion = function() return 1098 end,
	attack = function() end,
}
g_settings = {
	getNode = function(key) return copy(settings[key]) end,
	setNode = function(key, value) settings[key] = copy(value) end,
	getNumber = function() return 0 end,
	save = function() end,
}
g_keyboard = {
	bindKeyPress = function(combo, callback) bindings[combo] = callback end,
	unbindKeyPress = function(combo) bindings[combo] = nil end,
}
modules = {
	game_interface = {getRootPanel = function() return {} end},
	game_console = {isChatEnabled = function() return chatEnabled end},
	game_walking = {checkTurn = function() end},
	game_potions = {useSlot = function(slot) potionCalls[#potionCalls + 1] = slot return true end},
}
g_ui = {createWidget = function()
	local label = {}
	function label:setId(id) self.id = id end
	function label:getId() return self.id end
	function label:setText(text) self.text = text end
	function label:setColor() end
	return label
end}

local function listWidget()
	local list = {children = {}}
	function list:getChildren() local c = {} for i, w in ipairs(self.children) do c[i] = w end return c end
	function list:getChildById(id) for _, w in ipairs(self.children) do if w.id == id then return w end end end
	function list:getChildCount() return #self.children end
	function list:insertChild(index, widget) table.insert(self.children, index, widget) end
	function list:destroyChildren() self.children = {} end
	function list:removeById(id)
		for i, w in ipairs(self.children) do if w.id == id then table.remove(self.children, i) return true end end
	end
	return list
end
local function config(hotkeys)
	local c = {nodes = {hotkeys = hotkeys}, values = {}, saves = 0}
	function c:getNode(key) return copy(self.nodes[key]) end
	function c:setNode(key, value) self.nodes[key] = copy(value) end
	function c:exists(key) return self.values[key] ~= nil end
	function c:setValue(key, value) self.values[key] = value end
	function c:save() self.saves = self.saves + 1 end
	return c
end

-- modul jest sandboxowany: oba skrypty dziela jedno srodowisko, jak w kliencie
local env = setmetatable({}, {__index = _G})
for _, name in ipairs({'hotkeys_extra', 'hotkeys_manager'}) do
	assert(loadfile('../client/otcv8-dev-master/modules/game_hotkeys/' .. name .. '.lua', 't', env))()
end
local options = {}
env.setupExtraHotkeys({addOption = function(_, text) options[#options + 1] = text end})
env.configSelector = {setCurrentIndex = function() end}
env.currentHotkeys = listWidget()
env.updateHotkeyForm = function() env.configValueChanged = true end -- formularz okna: poza testem

local function setup(...)
	env.hotkeyConfigs = {...}
	env.currentHotkeys.children = {}
	settings, bindings, potionCalls = {}, {}, {}
	env.boundCombosCallback, env.hotkeyList = {}, {}
end
local function press(combo, ticks)
	if bindings[combo] then bindings[combo](nil, nil, ticks or 0) end
end
local function relog() env.unload() env.load() end
local function ids()
	local set = {}
	for _, w in ipairs(env.currentHotkeys.children) do set[w.id] = w end
	return set
end

-- === akcje w oknie Hotkeys ===
local function has(text) for _, o in ipairs(options) do if o == text then return true end end return false end
check('akcje w liscie "Extra action"', has('Use left potion slot') and has('Use right potion slot'))
check('stare akcje zostaly', has('Stop attacking') and has('None') and #options == 7)
check('akcja ma indeks w comboboxie', env.translateActionToActionComboboxIndex('usepotionleft') > 1
	and env.translateActionComboboxIndexToAction(env.translateActionToActionComboboxIndex('usepotionright')) == 'usepotionright')
check('opis akcji', env.getActionDescription('usePotionLeft') == 'Use left potion slot')
env.executeExtraHotkey('usepotionleft', false)
env.executeExtraHotkey('usePotionRight', false)
check('akcje wolaja useSlot 12 i 14', potionCalls[1] == 12 and potionCalls[2] == 14)
env.executeExtraHotkey('usepotionleft', true)
check('trzymanie klawisza nie powtarza', #potionCalls == 2)
local saved = modules.game_potions
modules.game_potions = nil
check('bez modulu mikstur brak bledu', pcall(env.executeExtraHotkey, 'usepotionleft', false))
modules.game_potions = saved

-- === przed logowaniem nic nie dokladamy ===
local fresh = config(nil)
setup(fresh)
online = false
env.load()
check('offline: bez skrotow mikstur i bez zapisu', not ids()['1'] and fresh.saves == 0 and not fresh:exists('potionSlotHotkeysAdded'))

-- === pierwsze logowanie, pusta konfiguracja ===
online = true
relog()
local list = ids()
check('domyslne F1 zostaja', list['F1'] ~= nil and list['Shift+F4'] ~= nil)
check('1 i 2 dolozone', list['1'] and list['1'].action == 'usepotionleft' and list['2'] and list['2'].action == 'usepotionright')
check('opis na liscie', list['1'].text == '1: (Action: Use left potion slot)')
check('zapisane w konfiguracji', fresh.saves == 1 and fresh.nodes.hotkeys['1'].action == 'usepotionleft'
	and fresh.nodes.hotkeys['2'].action == 'usepotionright' and fresh:exists('potionSlotHotkeysAdded'))
press('1')
press('2')
check('klawisze pija z pol 12 i 14', #potionCalls == 2 and potionCalls[1] == 12 and potionCalls[2] == 14)
press('1', 30)
check('auto-powtarzanie klawisza nie pije', #potionCalls == 2)
chatEnabled = true
press('1')
check('przy wlaczonym czacie cyfra tylko pisze', #potionCalls == 2)
chatEnabled = false

-- === kolejne logowanie: nic sie nie dubluje ===
relog()
list = ids()
local count = #env.currentHotkeys.children
check('po relogu dalej 1 i 2', list['1'].action == 'usepotionleft' and list['2'].action == 'usepotionright')
check('bez ponownego zapisu', fresh.saves == 1)
relog()
check('liczba skrotow stala', #env.currentHotkeys.children == count)
press('2')
check('po relogu klawisz dziala', potionCalls[#potionCalls] == 14)

-- === gracz usuwa skrot: nie wraca ===
env.currentHotkeys:removeById('1')
env.configValueChanged = true
env.save()
relog()
check('usuniety skrot nie wraca', ids()['1'] == nil and ids()['2'] ~= nil)
local before = #potionCalls
press('1')
check('usuniety klawisz nic nie robi', #potionCalls == before)

-- === zajety klawisz zostaje przy graczu ===
local taken = config({['1'] = {value = 'exura', autoSend = true}, ['F1'] = {value = 'hi'}})
setup(taken)
env.load()
list = ids()
check('zajete 1 nietkniete', list['1'].action == nil and list['1'].value == 'exura')
check('wolne 2 dolozone', list['2'] and list['2'].action == 'usepotionright')
check('tekst gracza w pliku nietkniety', taken.nodes.hotkeys['1'].value == 'exura' and taken.nodes.hotkeys['1'].action == nil
	and taken.nodes.hotkeys['F1'].value == 'hi' and taken:exists('potionSlotHotkeysAdded'))

-- === akcja juz przypisana gdzie indziej ===
local custom = config({['F5'] = {action = 'usepotionleft'}})
setup(custom)
env.load()
list = ids()
check('akcja na F5: 1 nie jest dokladane', list['1'] == nil and list['F5'].action == 'usepotionleft')
check('druga akcja dostaje 2', list['2'] and list['2'].action == 'usepotionright')
press('F5')
check('F5 pije z lewego pola', potionCalls[#potionCalls] == 12)

-- === druga konfiguracja dostaje wlasne skroty ===
local first, second = config(nil), config(nil)
setup(first, second)
settings.hotkeys = {[character .. '_1098'] = 2}
env.load()
check('konfiguracja 2 dostaje skroty', second:exists('potionSlotHotkeysAdded') and second.nodes.hotkeys['1'] ~= nil)
check('konfiguracja 1 nietknieta', not first:exists('potionSlotHotkeysAdded') and first.saves == 0)

-- === Reset All przywraca skroty razem z domyslnymi ===
local reset = config({['1'] = {value = 'moje'}})
setup(reset)
env.load()
local savesBefore = reset.saves
env.reset()
list = ids()
check('reset: 1 i 2 to znowu mikstury', list['1'].action == 'usepotionleft' and list['2'].action == 'usepotionright')
check('reset: F1 domyslne', list['F1'] ~= nil)
check('reset nie zapisuje sam (dopiero OK)', reset.saves == savesBefore)
press('1')
check('reset: klawisz dziala od razu', potionCalls[#potionCalls] == 12)

print(string.format('potions_hotkeys: %d ok, %d bledow', passed, failed))
os.exit(failed == 0 and 0 or 1)
