-- Test mikstur-flaszek (data/lib/core/potions.lua) na atrapach z tests/item_mocks.lua.
-- Uruchamianie z katalogu serwera:  lua5.4 tests/potions.lua
--
-- Sprawdza: pola na mikstury jako warunek uzycia, cooldown pola, leczenie w czasie,
-- afiksy mikstur (losowanie i dzialanie), dymek, odpowiedz "init" dla klienta.

local M = dofile('tests/item_mocks.lua')
local newItem, fakePlayer, carried, equip = M.newItem, M.fakePlayer, M.carried, M.equip

-- === atrapy, ktorych item_mocks nie ma ===
CONST_SLOT_EXTRA1, CONST_SLOT_EXTRA3 = 12, 14
CONDITION_POISON, CONDITION_FIRE, CONDITION_ENERGY, CONDITION_BLEEDING = 1, 2, 4, 8
CONDITION_HASTE, CONDITION_ATTRIBUTES, CONDITION_FREEZING, CONDITION_CURSED = 16, 32, 64, 128
CONDITION_PARAM_TICKS, CONDITION_PARAM_SUBID, CONDITION_PARAM_BUFF_SPELL = 2, 45, 44
CONDITION_PARAM_SKILL_MELEE, CONDITION_PARAM_SKILL_DISTANCE, CONDITION_PARAM_SKILL_SHIELD = 19, 24, 25
CONDITION_PARAM_STAT_MAGICPOINTS = 30
COMBAT_HEALING, COMBAT_MANADRAIN = 1, 2
CONST_ME_DRAWBLOOD, CONST_ME_MAGIC_RED, CONST_ME_MAGIC_BLUE = 1, 14, 13
TALKTYPE_MONSTER_SAY = 36

-- json.encode oddaje sama tabele, zeby test widzial, co poszlo do klienta
json = {encode = function(value) return value end, decode = function(value) return value end}

-- wirtualny zegar i kolejka addEvent
local clock, events, sequence = 1000000, {}, 0
os.mtime = function() return clock end
function addEvent(fn, delay, ...)
	sequence = sequence + 1
	events[#events + 1] = {at = clock + delay, fn = fn, args = {...}, seq = sequence}
	return sequence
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
		best.fn(table.unpack(best.args))
	end
	clock = target
end

local creatures = {}
function Creature(id) return creatures[id] end

function doTargetCombat(_, creature, combat, amount)
	if combat == COMBAT_HEALING then
		creature.health = math.min(creature.maxHealth, creature.health + amount)
		creature.healed = creature.healed + amount
	else
		creature.mana = math.min(creature.maxMana, creature.mana + amount)
		creature.manaGained = creature.manaGained + amount
	end
end

local particles = 0
PARTICLES = {playOnCreature = function() particles = particles + 1 end}

local conditionsMade = 0
function Condition(kind)
	conditionsMade = conditionsMade + 1
	local condition = {kind = kind, params = {}}
	function condition:setParameter(key, value) self.params[key] = value end
	function condition:setFormula(a, b, c, d) self.formula = {a, b, c, d} end
	return condition
end

-- przedmioty: mikstury z pola slotType="potion", jak w items.xml
for _, id in ipairs({6558, 7439, 7440, 7443, 7588, 7589, 7590, 7591, 7618, 7620, 8472, 8473, 8474, 8704, 26029, 26030, 26031}) do
	M.types[id] = {weapon = WEAPON_NONE, slot = SLOTP_POTION}
end
local itemMeta = getmetatable(newItem(1)).__index
function itemMeta:getPosition() return {sendMagicEffect = function() end} end
function itemMeta:transform(id) self.id = id; return true end

dofile('data/lib/core/rarity_affixes.lua')
dofile('data/lib/core/rarity.lua')
dofile('data/lib/core/potions.lua')
dofile('data/lib/core/sockets.lua')
dofile('data/lib/core/corruption.lua')

local passed, failed = 0, 0
local function check(label, condition)
	if condition then
		passed = passed + 1
	else
		failed = failed + 1
		print('BLAD: ' .. label)
	end
end

local nextId = 100
local function drinker(health, maxHealth, mana, maxMana)
	local p = fakePlayer()
	nextId = nextId + 1
	p.id, p.guid = nextId, nextId
	p.health, p.maxHealth = health or 100, maxHealth or 1000
	p.mana, p.maxMana = mana or 100, maxMana or 1000
	p.healed, p.manaGained, p.level, p.access = 0, 0, 500, false
	p.said, p.conditions, p.added, p.sent = {}, {}, {}, {}
	function p:getId() return self.id end
	function p:getGuid() return self.guid end
	function p:isRemoved() return self.removed == true end
	function p:getHealth() return self.health end
	function p:getMaxHealth() return self.maxHealth end
	function p:getMana() return self.mana end
	function p:getMaxMana() return self.maxMana end
	function p:getLevel() return self.level end
	function p:getGroup() return {getAccess = function() return p.access end} end
	function p:say(text) self.said[#self.said + 1] = text end
	function p:addAchievementProgress() end
	function p:hasCondition(kind) return self.conditions[kind] == true end
	function p:removeCondition(kind) self.conditions[kind] = nil end
	function p:addCondition(condition)
		-- kopia, jak creature:addCondition w silniku (condition->clone())
		local copy = {kind = condition.kind, params = {}, formula = condition.formula}
		for key, value in pairs(condition.params) do copy.params[key] = value end
		self.added[#self.added + 1] = copy
		return true
	end
	function p:sendExtendedOpcode(opcode, data) self.sent[#self.sent + 1] = {opcode = opcode, data = data} end
	creatures[p.id] = p
	return p
end

local function inSlot(player, id, slot)
	local item = newItem(id)
	equip(player, item, slot or 12)
	return item
end

-- losowanie leczenia zawsze daje gorny koniec przedzialu - testy licza co do punktu
local realRandom = math.random
local function maxRolls() math.random = function(a, b) return b or a end end
local function realRolls() math.random = realRandom end
local function affix(key) return assert(RARITY.affixByKey(key), 'brak afiksu ' .. key) end
local function withAffixes(item, list)
	local entries = {}
	for _, pair in ipairs(list) do entries[#entries + 1] = {affix = affix(pair[1]), value = pair[2]} end
	RARITY.apply(item, RARITY.RARE, 50, entries)
	return item
end
local function lastCooldown(player)
	for i = #player.sent, 1, -1 do
		if player.sent[i].data.action == 'cooldown' then return player.sent[i].data end
	end
end

-- === dane afiksow ===
local keys = {}
for _, entry in ipairs(RARITY_AFFIXES) do
	check('unikalny klucz ' .. entry.key, not keys[entry.key])
	keys[entry.key] = true
	check(entry.key .. ': ma mod albo flask', (entry.mod ~= nil) ~= (entry.flask ~= nil))
	check(entry.key .. ': etykieta sie formatuje', pcall(string.format, entry.label, 1, 2))
	for i, tier in ipairs(entry.tiers) do
		check(entry.key .. ': min <= max', tier.min <= tier.max)
		if i > 1 then check(entry.key .. ': progi rosna', tier.ilvl > entry.tiers[i - 1].ilvl) end
	end
	if entry.flask == 'cure' then
		check(entry.key .. ': stan istnieje', _G['CONDITION_' .. entry.cure] ~= nil)
	elseif entry.flask == 'buff' then
		check(entry.key .. ': buff istnieje', POTIONS.buffs[entry.buff] ~= nil)
	end
end
check('etykieta panicked podaje prog z POTIONS.lowLifePercent',
	affix('panicked').label:find('below ' .. POTIONS.lowLifePercent .. '%%%%') ~= nil)

-- === rozpoznanie i losowanie ===
local tags = RARITY.tagsOf(ItemType(7618))
check('health potion: flask + lifeflask', tags and tags.flask and tags.lifeflask and not tags.manaflask)
tags = RARITY.tagsOf(ItemType(7620))
check('mana potion: flask + manaflask', tags and tags.flask and tags.manaflask and not tags.lifeflask)
tags = RARITY.tagsOf(ItemType(8472))
check('spirit potion: oba tagi', tags and tags.lifeflask and tags.manaflask)
check('berserk potion bez rzadkosci', RARITY.tagsOf(ItemType(7439)) == nil and not RARITY.canRoll(newItem(7439)))
check('antidote bez rzadkosci', not RARITY.canRoll(newItem(8474)))
check('mikstura moze miec rzadkosc', RARITY.canRoll(newItem(7618)))
check('mikstura nie ma socketow', not SOCKETS.canSocket(newItem(7618))
	and SOCKETS.rollSockets(newItem(7618), RARITY.RARE) == 0)
check('zbroja dalej bez tagu flask', not RARITY.tagsOf(ItemType(102)).flask)

math.randomseed(20261121)
local sawPrefix, sawSuffix = false, false
for _ = 1, 400 do
	local potionId = ({7618, 7620, 8472})[realRandom(3)]
	local item = newItem(potionId)
	local tier = RARITY.roll(item, realRandom(1, 60), realRandom(1, 3))
	local entries = RARITY.affixesOf(item)
	check('mikstura dostaje afiksy', tier ~= RARITY.COMMON and #entries >= 1)
	local cures = 0
	for _, entry in ipairs(entries) do
		check('na miksturze tylko afiksy mikstur (' .. entry.affix.key .. ')', entry.affix.flask ~= nil)
		if entry.affix.flask == 'cure' then cures = cures + 1 end
		if entry.affix.key == 'panicked' then check('panicked tylko z odnowieniem zycia', potionId ~= 7620) end
		if entry.affix.kind == 'prefix' then sawPrefix = true else sawSuffix = true end
	end
	check('najwyzej jeden afiks leczacy stan', cures <= 1)
	check('afiksy mikstury nie ida do "mods"', item:getAttribute('mods') == nil)
	check('nazwa z czlonem afiksu', item:getAttribute('name') ~= nil)
end
check('losuja sie prefiksy i sufiksy', sawPrefix and sawSuffix)
for _ = 1, 200 do
	local armor = newItem(102)
	RARITY.roll(armor, 50, RARITY.RARE)
	for _, entry in ipairs(RARITY.affixesOf(armor)) do
		check('zbroja nie dostaje afiksu mikstury', entry.affix.flask == nil)
	end
end

-- === mikstura dziala tylko z pola na mikstury ===
maxRolls()
do
	local p = drinker()
	local potion = carried(p, 7618)
	check('z plecaka: obsluzone', POTIONS.use(p, potion) == true)
	advance(4000)
	check('z plecaka: komunikat', p.cancels[1] == POTIONS.messages.notEquipped)
	check('z plecaka: bez leczenia i cooldownu', p.healed == 0 and #p.sent == 0)

	local other = newItem(7618)
	equip(p, other, 5) -- reka, nie pole na mikstury
	POTIONS.use(p, other)
	check('z innego slotu: komunikat', p.cancels[2] == POTIONS.messages.notEquipped and p.healed == 0)
end

-- === zwykly lyk: leczenie w czasie i cooldown pola ===
do
	local p = drinker(100, 1000)
	local potion = inSlot(p, 7618, 12)
	particles = 0
	check('lyk z pola 12', POTIONS.use(p, potion) == true)
	check('nic nie wchodzi od razu', p.healed == 0)
	local cooldown = lastCooldown(p)
	check('cooldown wyslany do klienta', cooldown and cooldown.slot == 12 and cooldown.ms == 3000 and cooldown.total == 3000)
	check('opcode 74', p.sent[#p.sent].opcode == POTIONS.opcode and POTIONS.opcode == 74)
	advance(500)
	check('pierwsza porcja po ticku', p.healed == 29)
	advance(2500)
	check('suma rowna wylosowanej wartosci', p.healed == 175)
	check('czastki co sekunde', particles == 3)
	check('mikstura zostaje', not potion.removed and p:getSlotItem(12) == potion)
	advance(5000)
	check('nic wiecej nie leci', p.healed == 175)

	-- cooldown
	local q = drinker(100, 5000)
	local flask = inSlot(q, 7618, 12)
	POTIONS.use(q, flask)
	advance(1000)
	POTIONS.use(q, flask)
	check('drugi lyk w cooldownie odrzucony', q.cancels[1] and q.cancels[1]:find('not ready yet') ~= nil)
	check('komunikat podaje czas', q.cancels[1]:find('2.0 s', 1, true) ~= nil)
	advance(1999)
	POTIONS.use(q, flask)
	check('tuz przed koncem dalej cooldown', #q.cancels == 2)
	advance(1)
	POTIONS.use(q, flask)
	check('po 3 s znowu dziala', #q.cancels == 2)
	advance(3000)
	check('dwa lyki = dwie pule', q.healed == 350)
end

-- === cooldown nalezy do pola, nie do sztuki ===
do
	local p = drinker(100, 9000, 100, 9000)
	local left = inSlot(p, 7618, 12)
	local right = inSlot(p, 7620, 14)
	POTIONS.use(p, left)
	check('drugie pole ma wlasny cooldown', POTIONS.use(p, right) and #p.cancels == 0)
	advance(3000)
	check('oba pola zadzialaly', p.healed == 175 and p.manaGained == 125)

	POTIONS.use(p, left)
	local swapped = inSlot(p, 8704, 12) -- inna mikstura w to samo pole
	POTIONS.use(p, swapped)
	check('podmiana mikstury nie zeruje cooldownu pola', #p.cancels == 1)
	advance(3000)
	check('podmieniona mikstura nie leczyla', p.healed == 350)
end

-- === dwie mikstury zdrowia nie lecza podwojnie ===
do
	local p = drinker(100, 9000)
	local a, b = inSlot(p, 7618, 12), inSlot(p, 7618, 14)
	POTIONS.use(p, a)
	advance(1500)
	check('polowa pierwszej puli', p.healed == 87)
	POTIONS.use(p, b)
	advance(6000)
	check('drugi lyk dolewa pule zamiast sie sumowac', p.healed == 87 + 175)
end

-- === pelny pasek ===
do
	local p = drinker(1000, 1000, 50, 1000)
	local health = inSlot(p, 7618, 12)
	POTIONS.use(p, health)
	check('pelne zycie blokuje', p.cancels[1] == POTIONS.messages.fullHealth and #p.sent == 0)
	local spirit = inSlot(p, 8472, 14)
	POTIONS.use(p, spirit)
	advance(3000)
	check('duchowa dolewa tylko brakujacej many', p.healed == 0 and p.manaGained == 200)
	p.mana = p.maxMana
	advance(3000)
	POTIONS.use(p, spirit)
	check('duchowa przy obu pelnych', p.cancels[2] == POTIONS.messages.fullBoth)
	local mana = inSlot(p, 7620, 12)
	advance(3000)
	POTIONS.use(p, mana)
	check('pelna mana blokuje', p.cancels[3] == POTIONS.messages.fullMana)
end

-- === brak wymogu poziomu (usuniety 22.11.2026) ===
do
	local p = drinker(100, 1000)
	p.level = 1
	local strong = inSlot(p, 7588, 12)
	POTIONS.use(p, strong)
	advance(3000)
	check('poziom 1 pije strong health potion: leczenie i cooldown, bez odmowy',
		p.healed == 350 and #p.sent > 0 and #p.cancels == 0
		and #p.said == 1 and p.said[1] == 'Aaaah...')

	-- zadna mikstura nie ma juz pola level, a najmocniejsza tez dziala na 1. poziomie
	local anyLevel = false
	for _, potion in pairs(POTIONS.types) do
		if potion.level ~= nil then anyLevel = true end
	end
	check('zadna mikstura nie ma wymogu poziomu', anyLevel == false)

	local low = drinker(100, 2000)
	low.level = 1
	POTIONS.use(low, inSlot(low, 26031, 14))
	advance(3000)
	check('poziom 1 pije supreme health potion', low.healed > 0 and low.said[1] == 'Aaaah...')
end

-- opisy w items.xml nie mowia juz o poziomie
do
	local xml = assert(io.open('data/items/items.xml')):read('a')
	check('items.xml: brak "of level N or higher"', not xml:find('of level %d+ or higher'))
	check('items.xml: brak "players of level"', not xml:find('players of level', 1, true))
	for _, id in ipairs({7588, 7589, 7590, 7591, 8472, 8473, 26029, 26030, 26031}) do
		local entry = xml:match('<item id="' .. id .. '"[^>]*>(.-)</item>')
		check('items.xml: mikstura ' .. id .. ' istnieje i nie ma opisu o poziomie',
			entry ~= nil and not entry:find('level', 1, true) and entry:find('key="weight"', 1, true) ~= nil)
	end
end

-- === afiksy ===
do
	local item = withAffixes(newItem(7618), {{'saturated', 50}})
	local stats = POTIONS.statsOf(item)
	check('saturated skaluje przedzial', stats.health[1] == 187 and stats.health[2] == 262)

	stats = POTIONS.statsOf(withAffixes(newItem(7618), {{'catalysed', 50}}))
	check('catalysed skraca dzialanie', stats.ticks == 4 and stats.duration == 2000)
	stats = POTIONS.statsOf(withAffixes(newItem(7618), {{'catalysed', 90}}))
	check('catalysed 90%', stats.ticks == 3 and stats.duration == 1500)

	stats = POTIONS.statsOf(withAffixes(newItem(7618), {{'alchemists', 20}}))
	check('alchemists skraca cooldown', stats.cooldown == 2400)
	local saved = affix('alchemists').tiers
	stats = POTIONS.statsOf(withAffixes(newItem(7618), {{'alchemists', 95}}))
	check('cooldown ma podloge', stats.cooldown == POTIONS.minCooldown and saved ~= nil)

	stats = POTIONS.statsOf(newItem(7618))
	check('mikstura bez afiksow: baza', stats.health[1] == 125 and stats.health[2] == 175
		and stats.ticks == 6 and stats.duration == 3000 and stats.cooldown == 3000 and stats.instant == 0)

	-- bubbling: polowa od razu, reszta w czasie
	local p = drinker(100, 1000)
	local bubbling = withAffixes(newItem(7618), {{'bubbling', 50}})
	equip(p, bubbling, 12)
	POTIONS.use(p, bubbling)
	check('bubbling: czesc natychmiast', p.healed == 87)
	advance(3000)
	check('bubbling: suma bez zmian', p.healed == 175)

	-- catalysed w praktyce + krotszy cooldown
	p = drinker(100, 1000)
	local fast = withAffixes(newItem(7618), {{'catalysed', 50}, {'alchemists', 20}})
	equip(p, fast, 12)
	POTIONS.use(p, fast)
	advance(2000)
	check('catalysed: cala pula w 2 s', p.healed == 175)
	check('alchemists: krotszy cooldown u klienta', lastCooldown(p).ms == 2400)
	advance(399)
	POTIONS.use(p, fast)
	check('2,399 s: jeszcze cooldown', #p.cancels == 1)
	advance(1)
	p.health = 100
	POTIONS.use(p, fast)
	check('2,4 s: gotowe', #p.cancels == 1)
	advance(3000)

	-- panicked
	p = drinker(300, 1000) -- 30% zycia
	local panic = withAffixes(newItem(7618), {{'panicked', 40}})
	equip(p, panic, 12)
	POTIONS.use(p, panic)
	advance(3000)
	check('panicked ponizej progu', p.healed == 245)
	p.healed, p.health = 0, 400 -- 40% zycia
	POTIONS.use(p, panic)
	advance(3000)
	check('panicked powyzej progu nie dziala', p.healed == 175)

	-- cure
	p = drinker(100, 1000)
	local curing = withAffixes(newItem(7618), {{'curing', 1}, {'adrenaline', 20}})
	equip(p, curing, 12)
	p.conditions[CONDITION_POISON], p.conditions[CONDITION_FIRE] = true, true
	POTIONS.use(p, curing)
	check('curing zdejmuje trucizne, ognia nie', not p:hasCondition(CONDITION_POISON) and p:hasCondition(CONDITION_FIRE))
	check('buff przy leczeniu', #p.added == 1 and p.added[1].kind == CONDITION_HASTE
		and p.added[1].params[CONDITION_PARAM_TICKS] == 3000
		and p.added[1].params[CONDITION_PARAM_SUBID] == POTIONS.buffs.speed.subId
		and math.abs(p.added[1].formula[1] - 0.2) < 1e-9 and p.added[1].formula[2] == 0)
	advance(3000)

	p.health = p.maxHealth
	p.conditions[CONDITION_POISON] = true
	local before = #p.added
	POTIONS.use(p, curing)
	advance(3000)
	check('pelne zycie + trucizna: lyk tylko leczy stan', not p:hasCondition(CONDITION_POISON)
		and p.healed == 175 and #p.cancels == 0)
	check('bez leczenia nie ma buffa', #p.added == before)
	check('samo zdjecie stanu tez blokuje pole', lastCooldown(p).slot == 12 and #p.sent == 2)
	POTIONS.use(p, curing)
	check('pelne zycie bez stanu: odmowa', p.cancels[#p.cancels] ~= nil)

	-- buffy na atrybutach: czas = czas dzialania mikstury
	p = drinker(100, 1000)
	local buffed = withAffixes(newItem(7618), {{'catalysed', 50}, {'bulwark', 12}, {'sorcery', 3}})
	equip(p, buffed, 12)
	local madeBefore = conditionsMade
	POTIONS.use(p, buffed)
	check('dwa buffy', #p.added == 2)
	local byParam = {}
	for _, condition in ipairs(p.added) do
		check('buff trwa tyle co mikstura', condition.params[CONDITION_PARAM_TICKS] == 2000)
		check('buff jest atrybutem', condition.kind == CONDITION_ATTRIBUTES)
		byParam[condition.params[CONDITION_PARAM_SUBID]] = condition
	end
	check('shielding +12', byParam[POTIONS.buffs.shield.subId].params[CONDITION_PARAM_SKILL_SHIELD] == 12)
	check('magic level +3', byParam[POTIONS.buffs.magic.subId].params[CONDITION_PARAM_STAT_MAGICPOINTS] == 3)
	advance(3000)
	p.health = 100
	POTIONS.use(p, buffed)
	check('obiekty Condition sa wspoldzielone, nie tworzone co lyk', conditionsMade - madeBefore == 2)
	advance(3000)
end

-- === mikstury z buffem, antidote, krew demona ===
do
	local p = drinker(1000, 1000, 1000, 1000)
	local berserk = inSlot(p, 7439, 12)
	POTIONS.use(p, berserk)
	check('berserk: buff 10 min mimo pelnych paskow', #p.added == 1
		and p.added[1].params[CONDITION_PARAM_TICKS] == 600000
		and p.added[1].params[CONDITION_PARAM_SKILL_MELEE] == 5
		and p.added[1].params[CONDITION_PARAM_SKILL_SHIELD] == -10)
	check('berserk: cooldown pola', lastCooldown(p).ms == 3000)
	POTIONS.use(p, berserk)
	check('berserk: cooldown trzyma', #p.added == 1 and #p.cancels == 1)
	check('berserk z plecaka nie dziala', POTIONS.use(p, carried(p, 7439)) and #p.added == 1
		and p.cancels[2] == POTIONS.messages.notEquipped)

	local antidote = inSlot(p, 8474, 14)
	p.conditions[CONDITION_POISON] = true
	POTIONS.use(p, antidote)
	check('antidote zdejmuje trucizne', not p:hasCondition(CONDITION_POISON))

	local blood = carried(p, 6558)
	check('krew demona dziala z plecaka', POTIONS.use(p, blood) == true
		and (blood:getId() == 7588 or blood:getId() == 7589))
	check('nieznany przedmiot', POTIONS.use(p, newItem(100)) == false)
	check('tooltip krwi', POTIONS.tooltip(newItem(6558)) == nil and POTIONS.tooltip(newItem(100)) == nil)
end

-- === smierc gasi przebieg ===
do
	local p = drinker(100, 1000)
	local potion = inSlot(p, 7618, 12)
	POTIONS.use(p, potion)
	advance(1000)
	local healed = p.healed
	p.health = 0
	advance(5000)
	check('po smierci nic nie leczy', p.healed == healed)
	p.health = 100
	POTIONS.use(p, potion)
	advance(3000)
	check('po odrodzeniu pelna pula od nowa', p.healed == healed + 175)
end

-- === dymek ===
do
	local tip = POTIONS.tooltip(newItem(8472))
	check('dymek duchowej: 4 wiersze', #tip.rows == 4
		and tip.rows[1].label == 'Recovers Health' and tip.rows[1].value == '250 - 350'
		and tip.rows[2].label == 'Recovers Mana' and tip.rows[2].value == '100 - 200'
		and tip.rows[3].label == 'Recovery Time' and tip.rows[3].value == '3.0 s'
		and tip.rows[4].label == 'Cooldown' and tip.rows[4].value == '3.0 s')
	check('dymek: dopisek o polu', tip.note == 'Works only in a potion slot.')
	tip = POTIONS.tooltip(withAffixes(newItem(7618), {{'saturated', 50}, {'catalysed', 50}, {'alchemists', 20}}))
	check('dymek pokazuje wartosci z afiksami', tip.rows[1].value == '187 - 262'
		and tip.rows[2].value == '2.0 s' and tip.rows[3].value == '2.4 s')
	tip = POTIONS.tooltip(newItem(7439))
	check('dymek berserka: sam cooldown', #tip.rows == 1 and tip.rows[1].label == 'Cooldown')

	local described = RARITY.describe(withAffixes(newItem(7618), {{'bubbling', 30}, {'curing', 1}, {'adrenaline', 12}}))
	check('linie afiksow', described.lines[1] == '30% of Recovery is applied Instantly'
		and described.lines[2] == 'Removes Poison on use'
		and described.lines[3] == '+12% Movement Speed during Potion effect')
	check('linia panicked', string.format(affix('panicked').label, 40) == '40% more Recovery if used below 35% Health')
end

-- === korupcja mikstury ===
do
	local item = withAffixes(newItem(7618), {{'saturated', 40}, {'curing', 1}})
	check('mikstura da sie skorumpowac', CORRUPTION.canCorrupt(item))
	check('empower wzmacnia afiksy', CORRUPTION.corrupt(item, 'empower') == 'empower'
		and POTIONS.statsOf(item).health[2] > 245 and #POTIONS.statsOf(item).cures == 1)
	local plain = newItem(7620)
	check('implicit bez puli = bez zmian', CORRUPTION.corrupt(plain, 'implicit') == 'untouched')
	check('sockets na miksturze = bez zmian', CORRUPTION.corrupt(newItem(7620), 'sockets') == 'untouched')
end

-- === klient: init ===
do
	local p = drinker(100, 1000)
	local potion = inSlot(p, 7618, 14)
	POTIONS.use(p, potion)
	advance(1200)
	POTIONS.handleOpcode(p, {action = 'init'})
	local reply = p.sent[#p.sent].data
	check('init: lista client id', reply.action == 'init' and #reply.ids == 17 and reply.ids[1] == 16558)
	local sorted = true
	for i = 2, #reply.ids do sorted = sorted and reply.ids[i - 1] < reply.ids[i] end
	check('init: ids posortowane', sorted)
	check('init: pola', reply.slots[1] == 12 and reply.slots[2] == 14)
	check('init: trwajacy cooldown', #reply.cooldowns == 1 and reply.cooldowns[1].slot == 14
		and reply.cooldowns[1].ms == 1800 and reply.cooldowns[1].total == 3000)
	local count = #p.sent
	POTIONS.handleOpcode(p, {action = 'init'})
	check('init: nie czesciej niz co sekunde', #p.sent == count)
	advance(1000)
	POTIONS.handleOpcode(p, {action = 'init'})
	check('init: po sekundzie znowu', #p.sent == count + 1)
	POTIONS.handleOpcode(p, {action = 'whatever'})
	POTIONS.handleOpcode(p, 'smieci')
	check('nieznana akcja bez odpowiedzi', #p.sent == count + 1)
	advance(3000)
end
realRolls()

-- po wszystkim nie zostaja wiszace przebiegi ani zdarzenia
advance(10000)
check('kolejka zdarzen pusta', #events == 0)
check('brak wiszacych przebiegow', next(POTIONS_STATE.running) == nil)

print(string.format('potions: %d ok, %d bledow', passed, failed))
os.exit(failed == 0 and 0 or 1)
