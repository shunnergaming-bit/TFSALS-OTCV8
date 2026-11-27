-- Test modulu klienta game_potions (client/otcv8-dev-master/modules/game_potions) na
-- atrapie OTClienta. Uruchamianie z katalogu serwera:  lua5.4 tests/potions_client.lua
--
-- Sprawdza: uzycie mikstury bez celownika dopiero po liscie z serwera, zegar cooldownu
-- na polu, sprzatanie przy wylogowaniu i wyladowaniu modulu.

local passed, failed = 0, 0
local function check(label, condition)
	if condition then
		passed = passed + 1
	else
		failed = failed + 1
		print('BLAD: ' .. label)
	end
end

-- === atrapa klienta ===
local clock, events, sequence = 0, {}, 0
g_clock = {millis = function() return clock end}
function scheduleEvent(fn, delay)
	sequence = sequence + 1
	local event = {at = clock + delay, fn = fn, seq = sequence}
	events[#events + 1] = event
	return event
end
function removeEvent(event)
	if not event then return end
	for i, other in ipairs(events) do
		if other == event then table.remove(events, i) return end
	end
end
local function advance(ms)
	local target = clock + ms
	while true do
		local best, bestIndex
		for i, event in ipairs(events) do
			if event.at <= target and (not best or event.at < best.at
				or (event.at == best.at and event.seq < best.seq)) then
				best, bestIndex = event, i
			end
		end
		if not best then break end
		table.remove(events, bestIndex)
		clock = best.at
		best.fn()
	end
	clock = target
end

json = {encode = function(value) return value end, decode = function(value)
	if type(value) ~= 'table' then error('bad json') end
	return value
end}

local online, sent, used, handlers, registered = false, {}, {}, {}, {}
local localPlayer = {name = 'ja'}
local protocol = {sendExtendedOpcode = function(_, opcode, data) sent[#sent + 1] = {opcode = opcode, data = data} end}
g_game = {
	isOnline = function() return online end,
	getProtocolGame = function() return online and protocol or nil end,
	use = function() error('mikstura nie moze isc zwyklym use - serwer je odrzuca') end,
	useWith = function(thing, target) used[#used + 1] = thing; used.target = target end,
	getLocalPlayer = function() return online and localPlayer or nil end,
}
function connect(_, map) for name, fn in pairs(map) do handlers[name] = fn end end
function disconnect(_, map) for name in pairs(map) do handlers[name] = nil end end
ProtocolGame = {
	registerExtendedOpcode = function(opcode, fn)
		if registered[opcode] then error('opcode already registered') end
		registered[opcode] = fn
	end,
	unregisterExtendedOpcode = function(opcode)
		if not registered[opcode] then error('Opcode is not registered.') end
		registered[opcode] = nil
	end,
}

local function widget(id)
	local w = {id = id, children = {}}
	function w:getChildById(childId)
		for _, child in ipairs(self.children) do
			if child.id == childId and not child.destroyed then return child end
		end
		return nil
	end
	function w:setPercent(value) self.percent = value end
	function w:destroy()
		self.destroyed = true
		if self.parent then
			for i, child in ipairs(self.parent.children) do
				if child == self then table.remove(self.parent.children, i) break end
			end
		end
	end
	return w
end
local created, styles = 0, {}
g_ui = {
	importStyle = function(name) styles[#styles + 1] = name end,
	createWidget = function(style, parent)
		created = created + 1
		local w = widget('potionCooldown')
		w.style, w.parent = style, parent
		parent.children[#parent.children + 1] = w
		return w
	end,
}
local panel = widget('inventoryPanel')
local slot12, slot14 = widget('slot12'), widget('slot14')
panel.children = {slot12, slot14}
modules = {game_inventory = {inventoryPanel = panel}}

local function item(id) return {isItem = function() return true end, getId = function() return id end} end
local creature = {isItem = function() return false end, getId = function() return 7876 end}

-- modul jest sandboxowany: jego funkcje globalne laduja w tym samym srodowisku testu
dofile('../client/otcv8-dev-master/modules/game_potions/potions.lua')

local function receive(data) registered[74](protocol, 74, data) end
local function login()
	online = true
	handlers.onGameStart()
end

-- === start modulu ===
init()
check('styl zaimportowany', styles[1] == 'potions')
check('opcode 74 zarejestrowany', registered[74] ~= nil)
check('przed logowaniem nic nie jest mikstura', isPotion(item(7876)) == false and useDirectly(item(7876)) == false)
check('nil nie jest mikstura', isPotion(nil) == false)

login()
check('prosba nie idzie od razu', #sent == 0)
advance(300)
check('init po 300 ms', #sent == 1 and sent[1].opcode == 74 and sent[1].data.action == 'init')
advance(3000)
check('jedna powtorka bez odpowiedzi', #sent == 2)
advance(20000)
check('potem juz cisza', #sent == 2)
check('bez listy z serwera zostaje celownik', useDirectly(item(7876)) == false and #used == 0)

receive({action = 'init', ids = {7876, 268, 'x'}, slots = {12, 14}, cooldowns = {{slot = 14, ms = 1000, total = 3000}}})
check('lista mikstur z serwera', isPotion(item(7876)) and isPotion(item(268)) and not isPotion(item(3031)))
check('stwor o tym samym id to nie mikstura', not isPotion(creature))
local potion = item(7876)
check('mikstura idzie jako use with na sobie', useDirectly(potion) == true and used[1] == potion
	and used.target == localPlayer)
check('zwykly przedmiot nie', useDirectly(item(3031)) == false and #used == 1)

-- trwajacy cooldown z init: 1000 z 3000 ms zostalo, czyli zegar w 2/3
local overlay = slot14:getChildById('potionCooldown')
check('zegar z init na polu 14', overlay ~= nil and overlay.style == 'PotionCooldown'
	and math.abs(overlay.percent - 66.666) < 0.1)
check('pole 12 bez zegara', slot12:getChildById('potionCooldown') == nil)
advance(1000)
check('zegar znika po czasie', slot14:getChildById('potionCooldown') == nil and overlay.destroyed)

-- === cooldown po lyku ===
receive({action = 'cooldown', slot = 12, ms = 3000, total = 3000})
overlay = slot12:getChildById('potionCooldown')
check('zegar startuje od zera', overlay ~= nil and overlay.percent == 0)
advance(1500)
check('polowa po 1,5 s', math.abs(overlay.percent - 50) < 2)
check('jeden widget na pole, nie nowy co tick', slot12.children[1] == overlay and #slot12.children == 1)
receive({action = 'cooldown', slot = 12, ms = 2400, total = 2400})
local second = slot12:getChildById('potionCooldown')
check('nowy cooldown zastepuje stary', overlay.destroyed and second ~= nil and second.percent == 0 and #slot12.children == 1)
advance(2399)
check('tuz przed koncem zegar jest', slot12:getChildById('potionCooldown') ~= nil)
advance(51)
check('po czasie znika', slot12:getChildById('potionCooldown') == nil)
check('kolejka pusta po cooldownie', #events == 0)

-- zle dane z serwera nie wywracaja modulu
receive({action = 'cooldown', slot = 5, ms = 3000})
receive({action = 'cooldown', slot = 'x', ms = 3000})
receive({action = 'cooldown', slot = 12})
receive({action = 'cooldown', slot = 12, ms = 0})
receive('smieci')
receive({action = 'init'})
check('smieci bez skutku', #events == 0 and #slot12.children == 0)
check('init bez listy czysci mikstury', not isPotion(item(7876)))

-- okno ekwipunku jeszcze nie istnieje: zegar pojawia sie, gdy powstanie
receive({action = 'init', ids = {7876}, slots = {12, 14}})
modules.game_inventory.inventoryPanel = nil
receive({action = 'cooldown', slot = 12, ms = 3000, total = 3000})
advance(500)
check('bez okna brak bledu', #slot12.children == 0)
modules.game_inventory.inventoryPanel = panel
advance(50)
check('zegar dogania czas po pojawieniu sie okna', slot12:getChildById('potionCooldown') ~= nil
	and math.abs(slot12:getChildById('potionCooldown').percent - 18.3) < 1)

-- === skroty klawiszowe pol (useSlot) ===
do
	advance(5000) -- zegary z poprzednich testow dobiegaja
	local equipped = {}
	localPlayer.getInventoryItem = function(_, slot) return equipped[slot] end
	local function slotItem(id, multiUse)
		local it = item(id)
		it.isMultiUse = function() return multiUse end
		return it
	end
	local health, berserk = slotItem(7876, true), slotItem(7439, false)
	local plainUsed = {}
	g_game.use = function(thing) plainUsed[#plainUsed + 1] = thing end

	check('puste pole: nic', useSlot(12) == false and #used == 1)
	equipped[12], equipped[14] = health, berserk
	check('pole 12: use with na sobie', useSlot(12) == true and used[#used] == health and used.target == localPlayer)
	check('pole 14 bez flagi useable: zwykle use', useSlot(14) == true and plainUsed[1] == berserk)

	local usedBefore = #used
	receive({action = 'cooldown', slot = 12, ms = 3000, total = 3000})
	check('w cooldownie nic nie idzie do serwera', useSlot(12) == false and #used == usedBefore)
	check('drugie pole niezalezne', useSlot(14) == true and #plainUsed == 2)
	advance(3000)
	check('po cooldownie znowu dziala', useSlot(12) == true and #used == usedBefore + 1)

	online = false
	check('offline: nic', useSlot(12) == false and #used == usedBefore + 1)
	online = true
	g_game.use = function() error('mikstura nie moze isc zwyklym use - serwer je odrzuca') end
end

-- === wylogowanie w trakcie cooldownu ===
receive({action = 'cooldown', slot = 14, ms = 3000, total = 3000})
online = false
handlers.onGameEnd()
check('wylogowanie zdejmuje zegary', #slot12.children == 0 and #slot14.children == 0)
check('wylogowanie odwoluje zdarzenia', #events == 0)
check('wylogowanie czysci liste', not isPotion(item(7876)))
advance(10000)
check('nic nie wraca po wylogowaniu', #slot12.children == 0 and #slot14.children == 0)

-- wylogowanie przed wyslaniem prosby
login()
online = false
handlers.onGameEnd()
local before = #sent
advance(5000)
check('odwolana prosba nie idzie', #sent == before and #events == 0)

-- ponowne logowanie: nowa prosba, odpowiedz konczy powtorki
login()
advance(300)
check('nowe logowanie = nowa prosba', #sent == before + 1)
receive({action = 'init', ids = {7876}, slots = {12, 14}, cooldowns = {}})
advance(5000)
check('po odpowiedzi nie ma powtorki', #sent == before + 1)

-- === wyladowanie modulu ===
receive({action = 'cooldown', slot = 12, ms = 3000, total = 3000})
terminate()
check('terminate wyrejestrowuje opcode', registered[74] == nil)
check('terminate sprzata zegary i zdarzenia', #slot12.children == 0 and #events == 0)
check('terminate odpina zdarzenia gry', handlers.onGameStart == nil and handlers.onGameEnd == nil)
init()
check('ponowny init bez bledu "already registered"', registered[74] ~= nil)
terminate()

print(string.format('potions_client: %d ok, %d bledow', passed, failed))
os.exit(failed == 0 and 0 or 1)
