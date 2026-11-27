-- Test socketow i gemow (data/lib/core/sockets.lua + RARITY.rebuildMods) na atrapach.
-- Uruchamianie z katalogu serwera:  lua5.4 tests/sockets.lua

local M = dofile('tests/item_mocks.lua')
local newItem, fakePlayer, carried, equip = M.newItem, M.fakePlayer, M.carried, M.equip

dofile('data/lib/core/rarity_affixes.lua')
dofile('data/lib/core/rarity.lua')
dofile('data/lib/core/sockets.lua')

local passed, failed = 0, 0
local function check(label, condition)
	if condition then
		passed = passed + 1
	else
		failed = failed + 1
		print('BLAD: ' .. label)
	end
end

local RUBY, SAPPHIRE, AMETHYST = SOCKETS.gemByKey("ruby"), SOCKETS.gemByKey("sapphire"), SOCKETS.gemByKey("amethyst")

-- === dane ===
local ids = {}
for _, id in ipairs(SOCKETS.itemIds()) do
	check('unikalne id ' .. id, not ids[id])
	ids[id] = true
	check('id w zakresie 60132-60151', id >= 60132 and id <= 60151)
end
check('20 przedmiotow systemu', #SOCKETS.itemIds() == 20)
for _, gem in ipairs(SOCKETS.gems) do
	check(gem.key .. ': 3 stopnie', #gem.ids == 3)
	for _, category in ipairs(SOCKETS.categoryOrder) do
		local bonus = gem[category]
		check(gem.key .. '/' .. category .. ': 3 wartosci rosnaco', bonus and #bonus.values == 3
			and bonus.values[1] < bonus.values[2] and bonus.values[2] < bonus.values[3])
	end
end
for tier, chances in pairs(SOCKETS.dropSockets) do
	check('szanse socketow sumuja sie do 100 (' .. tier .. ')', chances[1] + chances[2] + chances[3] + chances[4] == 100)
end

-- === limity i kategorie ===
check('miecz 1H: 2', SOCKETS.maxSockets(ItemType(100)) == 2)
check('topor 2H: 3', SOCKETS.maxSockets(ItemType(101)) == 3)
check('zbroja: 3', SOCKETS.maxSockets(ItemType(102)) == 3)
check('pierscien: 1', SOCKETS.maxSockets(ItemType(103)) == 1)
check('tarcza: 2', SOCKETS.maxSockets(ItemType(104)) == 2)
check('helm: 2', SOCKETS.maxSockets(ItemType(105)) == 2)
check('pas: 1', SOCKETS.maxSockets(ItemType(106)) == 1)
check('kategoria miecza', SOCKETS.categoryOf(ItemType(100)) == "weapon")
check('kategoria zbroi', SOCKETS.categoryOf(ItemType(102)) == "armor")
check('kategoria pasa', SOCKETS.categoryOf(ItemType(106)) == "armor")
check('kategoria tarczy', SOCKETS.categoryOf(ItemType(104)) == "jewel")
check('kategoria pierscienia', SOCKETS.categoryOf(ItemType(103)) == "jewel")
check('stack nie ma socketow', not SOCKETS.canSocket(newItem(107, 5)))
check('staly unikat nie ma socketow', not SOCKETS.canSocket(newItem(108)))
check('gem nie ma socketow', not SOCKETS.canSocket(newItem(RUBY.ids[1], 3)))

-- === zapis i mods ===
local armor = newItem(102)
SOCKETS.write(armor, {{empty = true}, {key = "ruby", tier = 2, gem = RUBY}, {empty = true}})
check('zapis socketow', armor.custom.sockets == "-|ruby:2|-")
check('mods z gema', armor.attrs.mods == "stat0:35")
-- afiksy i gemy razem; ponowne losowanie rzadkosci nie gubi gemow
local sturdy = RARITY.affixByKey("sturdy")
RARITY.apply(armor, RARITY.RARE, 30, {{affix = sturdy, value = 100}})
check('afiks + gem w mods', armor.attrs.mods == "armor:100;stat0:35")
RARITY.clear(armor)
check('clear zostawia gem', armor.attrs.mods == "stat0:35" and armor.custom.sockets == "-|ruby:2|-")
SOCKETS.write(armor, {})
check('brak socketow = brak atrybutow', armor.custom.sockets == nil and armor.attrs.mods == nil)
-- nieznany gem nie znika z zapisu i nie daje bonusu
local legacy = newItem(102)
legacy.custom.sockets = "opal:1|-"
local entries = SOCKETS.read(legacy)
check('nieznany gem na liscie', #entries == 2 and entries[1].key == "opal" and entries[1].gem == nil)
SOCKETS.write(legacy, entries)
check('nieznany gem zachowany', legacy.custom.sockets == "opal:1|-" and legacy.attrs.mods == nil)

-- === wkladanie ===
local player = fakePlayer()
local sword = carried(player, 100)
sword.custom.sockets = "-|-"
local gem = carried(player, AMETHYST.ids[3], 2)
check('wlozenie', SOCKETS.insert(player, gem, sword))
check('gem w pierwszym sockecie', sword.custom.sockets == "amethyst:3|-")
check('bron: amethyst = Strength', sword.attrs.mods == "skill1:4")
check('gem zuzyty', gem.count == 1)
check('odswiezenie podpowiedzi', player.refreshed == 1)
check('drugie wlozenie', SOCKETS.insert(player, gem, sword))
check('brak wolnego socketu', not SOCKETS.insert(player, carried(player, RUBY.ids[1], 1), sword))
check('komunikat o braku miejsca', player.cancels[#player.cancels] == "This item has no free socket.")

-- zalozony przedmiot: nie wolno ruszac gemow, wolno dodac pusty socket
local helmet = newItem(105)
equip(player, helmet, CONST_SLOT_HEAD)
helmet.custom.sockets = "-"
check('zalozony: wlozenie odrzucone', not SOCKETS.insert(player, carried(player, RUBY.ids[1], 1), helmet))
check('zalozony: komunikat', player.cancels[#player.cancels] == "Take the item off first.")
local chisel = carried(player, SOCKETS.chiselId, 2)
check('zalozony: dluto dziala', SOCKETS.addSocket(player, chisel, helmet))
check('helm ma 2 sockety', helmet.custom.sockets == "-|-" and helmet.attrs.mods == nil)
check('limit helmu', not SOCKETS.addSocket(player, chisel, helmet))
check('dluto zuzyte raz', chisel.count == 1)

-- cudzy przedmiot (nie u gracza)
local foreign = newItem(102)
foreign.custom.sockets = "-"
check('cudzy przedmiot odrzucony', not SOCKETS.insert(player, carried(player, RUBY.ids[1], 1), foreign))

-- === bonusy zalozonego ekwipunku ===
local ring = newItem(103)
ring.custom.sockets = "sapphire:2"
equip(player, ring, CONST_SLOT_RING)
local axe = newItem(101)
axe.custom.sockets = "amethyst:1|amethyst:2|sapphire:3"
equip(player, axe, CONST_SLOT_LEFT)
check('Strength z gemow', SOCKETS.statBonus(player, {name = "Strength", skill = SKILL_MELEE}) == 3)
check('Intelligence z gemow', SOCKETS.statBonus(player, {name = "Intelligence", skill = SKILL_MAGLEVEL}) == 3)
check('Vitality bez gemow', SOCKETS.statBonus(player, {name = "Vitality", storage = 1}) == 0)
local bonuses = SOCKETS.equippedBonuses(player)
local found = {}
for _, b in ipairs(bonuses) do found[b.label] = b.value end
check('pierscien: sapphire = Ice Resistance', found["+%s%% Ice Resistance"] == 6)
check('suma Strength w Bonuses', found["+%s Strength"] == 3)

-- === wyjmowanie ===
local remover = carried(player, SOCKETS.removerId, 1)
player.added = {}
check('remover', SOCKETS.extract(player, remover, sword))
check('sockety puste', sword.custom.sockets == "-|-" and sword.attrs.mods == nil)
check('gemy wrocily', #player.added == 2 and player.added[1].id == AMETHYST.ids[3])
check('remover zuzyty', remover.count == 0)
check('pusty przedmiot: remover odrzucony', not SOCKETS.extract(player, carried(player, SOCKETS.removerId, 1), sword))

-- === laczenie 3 -> 1 ===
local stack = carried(player, RUBY.ids[1], 4)
player.added = {}
check('laczenie na sobie', SOCKETS.combine(player, stack, stack))
check('zostal 1 chipped', stack.count == 1)
check('powstal polished', player.added[1] and player.added[1].id == RUBY.ids[2])
local a, b = carried(player, RUBY.ids[2], 1), carried(player, RUBY.ids[2], 2)
check('laczenie dwoch stosow (insert przekierowuje)', SOCKETS.insert(player, a, b))
check('stosy zuzyte', a.count == 0 and b.count == 0)
check('flawless nie laczy sie dalej', not SOCKETS.combine(player, carried(player, RUBY.ids[3], 5), carried(player, RUBY.ids[3], 5)))
check('rozne gemy sie nie lacza', not SOCKETS.combine(player, carried(player, RUBY.ids[1], 3), carried(player, SAPPHIRE.ids[1], 3)))
check('za malo gemow', not SOCKETS.combine(player, carried(player, RUBY.ids[1], 1), carried(player, RUBY.ids[1], 1)))

-- === drop ===
math.randomseed(7)
local counts = {[0] = 0, 0, 0, 0}
for _ = 1, 2000 do
	local item = newItem(102)
	local n = SOCKETS.rollSockets(item, RARITY.LEGENDARY)
	counts[n] = counts[n] + 1
	check('zapis zgodny z wynikiem', SOCKETS.count(item) == n)
end
check('legendary: czasem 3 sockety', counts[3] > 0)
for _ = 1, 500 do
	local ringItem = newItem(103)
	check('pierscien max 1', SOCKETS.rollSockets(ringItem, RARITY.LEGENDARY) <= 1)
end
local withSockets = newItem(102)
withSockets.custom.sockets = "-"
check('drop nie nadpisuje socketow', SOCKETS.rollSockets(withSockets, RARITY.LEGENDARY) == 0 and withSockets.custom.sockets == "-")
for _ = 1, 200 do
	check('niski ilvl = chipped', SOCKETS.rollGemTier(1) == 1)
end

-- === opis ===
local described = SOCKETS.describe(axe)
check('opis 3 socketow', #described == 3 and described[1].text == "+1 Strength" and described[3].text == "+3 Intelligence")
check('opis: nazwa i kolor', described[2].name == "Polished Amethyst" and described[2].color == AMETHYST.color)
check('brak socketow = brak sekcji', SOCKETS.describe(newItem(102)) == nil)
local lines = SOCKETS.gemLines(RUBY.ids[2])
check('opis gema: 3 kategorie', #lines == 3 and lines[1] == "Weapons: 8% increased Physical Damage")
check('kolor narzedzia', SOCKETS.colorOf(newItem(SOCKETS.chiselId)) == SOCKETS.toolColor)
check('zwykly przedmiot bez koloru', SOCKETS.colorOf(newItem(100)) == nil)

print(string.format('sockets: %d ok, %d bledow', passed, failed))
os.exit(failed == 0 and 0 or 1)
