-- Test okna sklepu od strony klienta: PRAWDZIWY modul client/otcv8-dev-master/modules/game_shop
-- (shop.lua, niezmieniany) na atrapie OTClienta rozmawia z PRAWDZIWYM serwerowym
-- data/lib/core/shop.lua. Uruchamianie z katalogu serwera:  lua5.4 tests/shop_client.lua
--
-- Sprawdza to, czego nie da sie zobaczyc bez wejscia do gry: czy z odpowiedzi serwera okno
-- zbuduje zakladki i oferty, czy klikniecie BUY wysyla to, co serwer przyjmuje, czy saldo
-- i komunikaty wracaja do okna, czy historia sie rysuje. Atrapy serwera: tests/shop_mocks.lua.

json = dofile("data/lib/compat/json.lua") or json

local CLIENT = "../client/otcv8-dev-master/modules/"
local M = dofile("tests/shop_mocks.lua")

dofile("data/lib/core/runeeffects.lua")
dofile("data/lib/core/pets.lua")
dofile("data/scripts/lib/znote_shop.lua")
dofile("data/lib/core/shop.lua")

local passed, failed = 0, 0
local function check(label, condition)
	if condition then
		passed = passed + 1
	else
		failed = failed + 1
		print("FAIL: " .. label)
	end
end

-- === atrapa OTClienta ===
-- string:split i table.equal bierzemy z prawdziwego corelib klienta.
dofile(CLIENT .. "corelib/string.lua")
dofile(CLIENT .. "corelib/table.lua")
ProtocolGame = {}
dofile(CLIENT .. "gamelib/protocolgame.lua")

-- Widzet: dzieci na liscie (createWidget), nazwane pola tworzone przy pierwszym odczycie
-- (offer.title, shop.infoPanel.points), set*/get* zapisuja i oddaja wartosc.
local Widget = {}
local function newWidget(style, parent)
	-- focused i destroyed musza istniec od poczatku: odczyt nieznanego pola tworzy widzet
	local widget = setmetatable({style = style, children = {}, props = {}, connected = {}, visible = true, parent = parent,
		focused = false, destroyed = false}, Widget)
	if parent then
		parent.children[#parent.children + 1] = widget
	end
	return widget
end
local methods = {}
function methods:getId() return self.props.Id end
function methods:getChildCount() return #self.children end
function methods:getLastChild() return self.children[#self.children] end
function methods:getChildByIndex(index) return self.children[index] end
function methods:getChildren() return self.children end
function methods:destroyChildren() self.children = {} self.focused = false end
function methods:getFocusedChild() return self.focused or nil end
function methods:focusChild(child)
	self.focused = child or false
	if self.connected.onChildFocusChange then self.connected.onChildFocusChange(self, child) end
end
function methods:focus() if self.parent then self.parent:focusChild(self) end end
function methods:show() self.visible = true end
function methods:hide() self.visible = false end
function methods:isVisible() return self.visible end
function methods:raise() end
function methods:destroy()
	self.destroyed = true
	local onDestroy = rawget(self, "onDestroy")
	if onDestroy then onDestroy(self) end
end
Widget.__index = function(self, key)
	if methods[key] then return methods[key] end
	local name = type(key) == "string" and key:match("^set(%u%w*)$")
	if name then return function(widget, value) widget.props[name] = value end end
	name = type(key) == "string" and key:match("^get(%u%w*)$")
	if name then return function(widget) return widget.props[name] end end
	local child = newWidget(key)
	rawset(self, key, child)
	return child
end

local windows = {}
g_ui = {
	displayUI = function(name) windows[name] = newWidget(name) return windows[name] end,
	createWidget = function(style, parent) return newWidget(style, parent) end,
}
local topButton
modules = {client_topmenu = {addRightGameToggleButton = function(id, description, _, callback)
	topButton = newWidget(id)
	topButton.description, topButton.callback = description, callback
	return topButton
end}}

local gameHandlers = {}
function connect(object, map)
	for name, fn in pairs(map) do
		if object == g_game then gameHandlers[name] = fn else object.connected[name] = fn end
	end
end
function disconnect(object, map)
	for name in pairs(map) do
		if object == g_game then gameHandlers[name] = nil else object.connected[name] = nil end
	end
end

function tr(text) return text end
local infoBoxes, confirmBoxes, scheduled, clientErrors = {}, {}, {}, {}
function displayInfoBox(title, message)
	local box = newWidget("infoBox")
	box.title, box.message = title, message
	infoBoxes[#infoBoxes + 1] = box
	return box
end
function displayGeneralBox(title, message)
	local box = newWidget("generalBox")
	box.title, box.message = title, message
	confirmBoxes[#confirmBoxes + 1] = box
	return box
end
function scheduleEvent(fn) scheduled[#scheduled + 1] = fn end
local function runScheduled()
	local queue = scheduled
	scheduled = {}
	for _, fn in ipairs(queue) do fn() end
end
g_logger = {
	error = function(text) clientErrors[#clientErrors + 1] = text end,
	warning = function(text) clientErrors[#clientErrors + 1] = text end,
}
HTTP = {downloadImage = function(url) clientErrors[#clientErrors + 1] = "klient probuje pobrac obrazek z sieci: " .. tostring(url) end}
g_platform = {openUrl = function() end}
AnchorHorizontalCenter = 1
GameExtendedOpcode, GameIngameStore, GameTibia12Protocol = 1, 2, 3

-- Klient 10.98 ma wlaczony GameIngameStore, wiec okno wola tez klasyczne pakiety store.
-- Serwer ich nie zna i po cichu pomija (Player:onNetworkMessage) - tu tylko liczymy wywolania.
local classic = {openStore = 0, requestStoreOffers = 0, openTransactionHistory = 0, buyStoreOffer = 0}
local alice = M.newPlayer({account = 1, name = "Alice"})
M.accounts[1] = {premium_points = 500}

local protocol = setmetatable({}, {__index = ProtocolGame})
function protocol:sendExtendedOpcode(opcode, buffer)
	-- to, co robi dispatcher w creaturescripts/scripts/extended_opcode.lua
	if GAME_SHOP and opcode == GAME_SHOP.opcode then
		GAME_SHOP.handleOpcode(alice, buffer)
	end
end
M.onSend = function(_, opcode, buffer)
	ProtocolGame.onExtendedOpcode(protocol, opcode, buffer)
end

g_game = {
	isOnline = function() return true end,
	getProtocolGame = function() return protocol end,
	getFeature = function(feature) return feature == GameExtendedOpcode or feature == GameIngameStore end,
	openStore = function() classic.openStore = classic.openStore + 1 end,
	requestStoreOffers = function() classic.requestStoreOffers = classic.requestStoreOffers + 1 end,
	openTransactionHistory = function() classic.openTransactionHistory = classic.openTransactionHistory + 1 end,
	buyStoreOffer = function() classic.buyStoreOffer = classic.buyStoreOffer + 1 end,
	transferCoins = function() end,
}

-- Modul klienta wczytany do wlasnego srodowiska (w kliencie jest sandboxed).
local shopModule = setmetatable({}, {__index = _G})
assert(loadfile(CLIENT .. "game_shop/shop.lua", "t", shopModule))()

-- === 1. wejscie do gry: klient prosi o sklep, serwer odpowiada ===
shopModule.init()
local window = shopModule.shop
check("okno sklepu istnieje i jest schowane", window ~= nil and window.visible == false)
check("przycisk Shop w gornym menu", topButton ~= nil and topButton.description == "Shop")
check("piec zakladek", window.categories:getChildCount() == 5)
do
	local names = {}
	for _, category in ipairs(window.categories:getChildren()) do
		names[#names + 1] = category.name:getText()
	end
	check("nazwy zakladek", table.concat(names, ",") == "Crafting,Gems,Mounts,Pets,Account")
end
local crafting = window.categories:getChildByIndex(1)
check("zakladka Crafting: ikona przedmiotu", crafting.style == "ShopCategoryItem" and crafting.item:getItemId() == 55141)
check("zakladka Pets: stwor", window.categories:getChildByIndex(4).style == "ShopCategoryCreature"
	and window.categories:getChildByIndex(4).creature:getOutfit().type == 10643)
check("zakladka Mounts: stwor", window.categories:getChildByIndex(3).style == "ShopCategoryCreature"
	and window.categories:getChildByIndex(3).creature:getOutfit().type == 368)
check("pierwsza zakladka wybrana, 5 ofert", window.categories:getFocusedChild() == crafting and window.offers:getChildCount() == 5)
local firstOffer = window.offers:getChildByIndex(1)
check("oferta: nazwa z cena", firstOffer.title:getText() == "Socket Chisel (40 points)")
check("oferta: opis", firstOffer.description:getText() == "Adds one socket to a piece of equipment, up to the limit of its type.")
check("oferta: obrazek przedmiotu", firstOffer.style == "ShopOfferItem" and firstOffer.item:getItemId() == 55141
	and firstOffer.item:getItemCount() == 1)
check("oferta: przycisk BUY dziala", type(rawget(firstOffer.buyButton, "onClick")) == "function")
check("saldo w oknie", window.infoPanel.points:getText() == "Points: 500")
check("bez przycisku Buy points", window.infoPanel.buy.visible == false)

-- === 2. gracz otwiera okno przyciskiem ===
M.advance(30)
topButton.callback()
check("okno widoczne", window.visible == true)
check("ponowne otwarcie nie mnozy zakladek", window.categories:getChildCount() == 5 and window.offers:getChildCount() == 5)

-- === 3. przelaczanie zakladek ===
window.categories:getChildByIndex(4):focus()
check("Pets: 20 ofert", window.offers:getChildCount() == 20)
check("Pets: oferta ze stworem", window.offers:getChildByIndex(1).style == "ShopOfferCreature"
	and window.offers:getChildByIndex(1).creature:getOutfit().type == 10643
	and window.offers:getChildByIndex(1).title:getText() == "Little Star (150 points)")
window.categories:getChildByIndex(3):focus()
check("Mounts: 6 ofert ze stworem", window.offers:getChildCount() == 6
	and window.offers:getChildByIndex(1).style == "ShopOfferCreature"
	and window.offers:getChildByIndex(1).creature:getOutfit().type == 368
	and window.offers:getChildByIndex(1).creature:getAutoRotating() == true)
window.categories:getChildByIndex(2):focus()
check("Gems: 12 ofert", window.offers:getChildCount() == 12)
window.categories:getChildByIndex(5):focus()
check("Account: premium", window.offers:getChildCount() == 1
	and window.offers:getChildByIndex(1).title:getText() == "Premium Account (30 days) (150 points)")
check("klasyczny store nie pyta o oferty", classic.requestStoreOffers == 0)

-- === 4. zakup przyciskiem BUY ===
window.categories:getChildByIndex(1):focus()
local chisels = window.offers:getChildByIndex(2)
check("druga oferta to 5 dlut", chisels.title:getText() == "5x Socket Chisel (180 points)" and chisels:getId() == "offer_1_2")
M.advance(30)
rawget(chisels.buyButton, "onClick")()
runScheduled()
check("pytanie o potwierdzenie", #confirmBoxes == 1
	and confirmBoxes[1].message == "Do you want to buy 5x Socket Chisel for 180 premium points?")
check("przed potwierdzeniem nic nie kupiono", M.accounts[1].premium_points == 500 and #alice.backpack == 0)
shopModule.buyConfirmed()
check("po potwierdzeniu: 5 dlut w plecaku", #alice.backpack == 1 and alice.backpack[1].id == 60150 and alice.backpack[1].count == 5)
check("po potwierdzeniu: punkty pobrane", M.accounts[1].premium_points == 320)
check("okno pokazuje komunikat serwera", #infoBoxes == 1 and infoBoxes[1].title == "Purchase complete"
	and infoBoxes[1].message == "You bought 5x Socket Chisel for 180 points.")
check("okno pokazuje nowe saldo", window.infoPanel.points:getText() == "Points: 320")
check("zakup nie poszedl klasycznym pakietem store", classic.buyStoreOffer == 0)

-- === 5. podwojne klikniecie i rezygnacja ===
M.advance(30)
local flame = window.offers:getChildByIndex(4)
rawget(flame, "onDoubleClick")(flame)
runScheduled()
check("podwojne klikniecie tez pyta", #confirmBoxes == 2 and confirmBoxes[2].message:find("Corrupted Flame for 50", 1, true) ~= nil)
shopModule.buyCanceled()
check("rezygnacja: nic nie kupiono", M.accounts[1].premium_points == 320 and #alice.backpack == 1)

-- === 6. pet i odmowa przy drugim zakupie (do 25.11.2026: efekt runiczny) ===
window.categories:getChildByIndex(4):focus()
M.advance(30)
rawget(window.offers:getChildByIndex(3).buyButton, "onClick")()
runScheduled()
shopModule.buyConfirmed()
check("pet Dusk Bat odblokowany", alice.storage[PETS.storageUnlockBase + 3] == 1 and M.accounts[1].premium_points == 170)
M.advance(30)
rawget(window.offers:getChildByIndex(3).buyButton, "onClick")()
runScheduled()
shopModule.buyConfirmed()
check("drugi raz: komunikat odmowy w oknie", infoBoxes[#infoBoxes].message == "You already own this pet."
	and M.accounts[1].premium_points == 170)

-- === 7. za malo punktow ===
M.accounts[1].premium_points = 20
window.categories:getChildByIndex(3):focus()
M.advance(30)
rawget(window.offers:getChildByIndex(1).buyButton, "onClick")()
runScheduled()
shopModule.buyConfirmed()
check("mount bez premium: komunikat w oknie", infoBoxes[#infoBoxes].message:find("Premium Account", 1, true) ~= nil)
window.categories:getChildByIndex(1):focus()
M.advance(30)
rawget(window.offers:getChildByIndex(1).buyButton, "onClick")()
runScheduled()
shopModule.buyConfirmed()
check("za malo punktow: komunikat i saldo w oknie", infoBoxes[#infoBoxes].message == "You need 20 more points to buy Socket Chisel."
	and window.infoPanel.points:getText() == "Points: 20")

-- === 8. historia ===
M.advance(30)
shopModule.showHistory()
check("historia: dwa zakupy, najnowszy pierwszy", window.offers:getChildCount() == 2
	and window.offers:getChildByIndex(1).title:getText() == "Dusk Bat (150 points)"
	and window.offers:getChildByIndex(2).title:getText() == "5x Socket Chisel (180 points)")
check("historia: data zakupu w opisie", window.offers:getChildByIndex(1).description:getText():find("^Bought on %d%d%d%d") ~= nil)
check("historia: bez przycisku BUY", window.offers:getChildByIndex(1).buyButton.visible == false
	and rawget(window.offers:getChildByIndex(1), "onDoubleClick") == nil)
check("historia: zadna zakladka nie jest wybrana", window.categories:getFocusedChild() == nil)
window.categories:getChildByIndex(2):focus()
check("po historii zakladki dzialaja dalej", window.offers:getChildCount() == 12)

-- === 9. oferta zmieniona na serwerze, gdy okno jest otwarte ===
do
	local staleOffer = window.offers:getChildByIndex(1) -- Polished Ruby za 30
	GAME_SHOP.loadOffers() -- swiezy plik i wyczyszczony katalog...
	GAME_SHOP_OFFERS[2].offers[1].cost = 35 -- ...a potem zmiana ceny, jak po edycji pliku i reloadzie
	M.accounts[1].premium_points = 500
	M.advance(30)
	rawget(staleOffer.buyButton, "onClick")()
	runScheduled()
	shopModule.buyConfirmed()
	check("stara cena w oknie: zakup odrzucony", M.accounts[1].premium_points == 500
		and infoBoxes[#infoBoxes].message:find("offer has changed", 1, true) ~= nil)
	-- odswiezone okno wraca na pierwsza zakladke; nowa cena jest w Gems
	check("okno odswiezone: pierwsza zakladka", window.categories:getChildCount() == 5
		and window.offers:getChildByIndex(1).title:getText() == "Socket Chisel (40 points)")
	window.categories:getChildByIndex(2):focus()
	check("okno dostalo nowa cene", window.offers:getChildByIndex(1).title:getText() == "Polished Ruby (35 points)")
	GAME_SHOP.loadOffers()
end

-- === 10. wyladowanie i ponowne wczytanie modulu ===
check("klient nie zglosil bledow", #clientErrors == 0)
for _, text in ipairs(clientErrors) do print("  blad klienta: " .. text) end
check("okno wolalo klasyczny store tylko przy otwarciu", classic.openStore == 1 and classic.buyStoreOffer == 0
	and classic.requestStoreOffers == 0)
shopModule.terminate()
check("terminate: okno zniszczone", shopModule.shop == nil and window.destroyed == true)
M.advance(30)
local reloaded = pcall(shopModule.init)
check("ponowny init rejestruje opcode bez bledu", reloaded and shopModule.shop ~= nil
	and shopModule.shop.categories:getChildCount() == 5)

print(string.format("shop_client: %d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
