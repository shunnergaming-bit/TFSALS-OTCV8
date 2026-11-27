-- Test blokady okna Spells poza strefa chroniona (klient) - tak samo jak Fate.
-- Uruchamianie z katalogu serwera:  lua5.4 tests/spells_pz.lua
--
-- Sprawdza na atrapie OTClienta:
--  1) game_spelltree: show()/toggle() nie otwiera okna poza PZ, zamkniecie dziala zawsze,
--  2) game_skillpoints: przycisk Spells szarzeje poza PZ, a wiersz dostaje dymek z powodem.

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
bit32 = {band = function(a, b) return a & b end} -- klient ma LuaJIT z bit32, lua5.4 nie
PlayerStates = {Pz = 16384, Swords = 128}
function tr(text, ...) return select('#', ...) > 0 and string.format(text, ...) or text end
json = {encode = function(value) return value end, decode = function(value) return value end}

local online, states, sent = true, 0, {}
local player = {getStates = function() return states end}
g_game = {
	isOnline = function() return online end,
	getLocalPlayer = function() return online and player or nil end,
	getProtocolGame = function()
		return online and {sendExtendedOpcode = function(_, opcode, data) sent[#sent + 1] = opcode end} or nil
	end,
}

local function widget(id)
	local w = {id = id, visible = true, enabled = true, children = {}, tooltip = nil}
	function w:show() self.visible = true end
	function w:hide() self.visible = false end
	function w:isVisible() return self.visible end
	function w:raise() end
	function w:focus() end
	function w:destroy() end
	function w:setEnabled(value) self.enabled = value end
	function w:setTooltip(value) self.tooltip = value end
	function w:getChildById(childId)
		self.children[childId] = self.children[childId] or widget(childId)
		return self.children[childId]
	end
	w.recursiveGetChildById = w.getChildById
	return w
end

-- ============================================================================
-- 1) game_spelltree
-- ============================================================================
rootWidget = widget('root')
local spellWindow = widget('spellTreeWindow')
g_ui = {importStyle = function() end, createWidget = function() return spellWindow end}
ProtocolGame = {registerExtendedOpcode = function() end, unregisterExtendedOpcode = function() end}
LocalPlayer = {}
function connect() end
function disconnect() end

dofile(CLIENT .. 'game_spelltree/spelltree.lua')
init()
check('po starcie okno schowane', spellWindow.visible == false)

states = 0
toggle()
check('poza PZ toggle nie otwiera okna', spellWindow.visible == false and #sent == 0)
show()
check('poza PZ show nie otwiera okna', spellWindow.visible == false and #sent == 0)

states = PlayerStates.Swords
show()
check('inny stan niz PZ nie wystarcza', spellWindow.visible == false)

states = PlayerStates.Pz + PlayerStates.Swords
toggle()
check('w PZ okno sie otwiera i prosi o stan', spellWindow.visible == true and #sent == 1)

-- wyjscie z PZ nie zamyka otwartego okna (tak samo zachowuje sie Fate), ale zamknac je mozna
states = 0
check('otwarte okno zostaje po wyjsciu z PZ', spellWindow.visible == true)
toggle()
check('poza PZ okno daje sie zamknac', spellWindow.visible == false)
toggle()
check('i nie da sie go otworzyc ponownie', spellWindow.visible == false)

states = PlayerStates.Pz
online = false
show()
check('offline nic sie nie otwiera', spellWindow.visible == false)
online = true
terminate()

-- ============================================================================
-- 2) game_skillpoints: przycisk Spells
-- ============================================================================
-- Z calego modulu potrzebna jest jedna funkcja - wycinamy ja ze zrodla, zeby nie
-- stawiac atrapy calego okna postaci.
local source = assert(io.open(CLIENT .. 'game_skillpoints/skillpoints.lua')):read('a')
local body = source:match('\n(function updateSpellsButton%(%).-\nend)\n')
check('updateSpellsButton jest w skillpoints.lua', body ~= nil)
check('onStatesChange dochodzi do przycisku Spells',
	source:match('function updateResetButton%(%)\n  updateFateButton%(%)\n  updateSpellsButton%(%)') ~= nil)

skillPointsWindow = widget('skillPointsWindow')
assert(load(body))()
local button = skillPointsWindow:getChildById('spellsTab')
local row = skillPointsWindow:getChildById('spellsRow')

states = 0
updateSpellsButton()
check('poza PZ przycisk wylaczony', button.enabled == false)
check('poza PZ dymek z powodem po angielsku',
	row.tooltip == 'You can only open Spells inside a protection zone.')

states = PlayerStates.Pz
updateSpellsButton()
check('w PZ przycisk wlaczony, dymek pusty', button.enabled == true and row.tooltip == '')

online = false
updateSpellsButton()
check('bez gracza przycisk wylaczony', button.enabled == false)
online = true

skillPointsWindow = nil
check('bez okna postaci: bez bledu', pcall(updateSpellsButton))

-- przycisk startuje wylaczony w stylu, jak przycisk Fate
local otui = assert(io.open(CLIENT .. 'game_skillpoints/skillpoints.otui')):read('a')
check('spellsTab ma enabled: false w .otui', otui:match('id: spellsTab\n%s+enabled: false') ~= nil)

print(string.format('spells_pz: %d ok, %d bledow', passed, failed))
os.exit(failed == 0 and 0 or 1)
