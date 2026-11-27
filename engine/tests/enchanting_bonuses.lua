-- Zaklinanie broni gemem (actions/scripts/others/enchanting.lua), audyt 26.11.2026, znalezisko
-- 05-04: przedmiotu z bonusami rzadkosci, gemow albo korupcji nie da sie zaklac; zwykla sztuka
-- zaklina sie jak dotad.
-- Uruchomienie: cd server && lua5.4 tests/enchanting_bonuses.lua

local checks, failures = 0, 0
local function check(cond, label)
	checks = checks + 1
	if not cond then
		failures = failures + 1
		print("FAIL: " .. label)
	end
end
local function eq(a, b, label)
	check(a == b, string.format("%s (jest %s, ma byc %s)", label, tostring(a), tostring(b)))
end

-- ---------------------------------------------------------------- atrapy
COMBAT_NONE, COMBAT_FIREDAMAGE, COMBAT_ICEDAMAGE, COMBAT_EARTHDAMAGE, COMBAT_ENERGYDAMAGE = 0, 8, 512, 16, 2
COMBAT_HOLYDAMAGE, COMBAT_DEATHDAMAGE, COMBAT_PHYSICALDAMAGE = 1024, 2048, 1
CONST_ME_MAGIC_RED, CONST_ME_HOLYDAMAGE, CONST_ME_MAGIC_GREEN, CONST_ME_MAGIC_BLUE = 14, 40, 13, 12
CONST_ME_POFF, CONST_ME_ENERGYHIT, CONST_ME_FIREAREA, CONST_ME_ICEATTACK = 3, 12, 7, 43
CONST_SLOT_FEET, CONST_SLOT_NECKLACE, CONST_SLOT_HEAD = 8, 2, 1
ITEM_ATTRIBUTE_DURATION, ITEM_ATTRIBUTE_CHARGES = 1, 2
MESSAGE_EVENT_ADVANCE, TALKTYPE_MONSTER_SAY = 1, 2
RETURNVALUE_NOTPOSSIBLE, RETURNVALUE_NOTENOUGHMANA, RETURNVALUE_NOTENOUGHSOUL = 1, 2, 3
SKILL_MELEE, SKILL_DISTANCE, SKILL_MAGLEVEL = 1, 2, 3
setmetatable(_G, {__index = function(_, name)
	-- pozostale stale efektow uzyte w tabeli skryptu
	if type(name) == "string" and (name:find("^CONST_ME_") or name:find("^COMBAT_")) then
		return 0
	end
end})
table.contains = function(list, value)
	for _, v in ipairs(list) do
		if v == value then return true end
	end
	return false
end
function Player() return nil end

RARITY = {COMMON = 0}
function RARITY.of(item) return item.rarity or 0 end
function RARITY.affixesOf(item) return item.affixes or {} end

local function newItem(id, fields)
	local it = {id = id, attributes = {}, removed = 0, transformedTo = nil}
	for k, v in pairs(fields or {}) do it[k] = v end
	function it:isItem() return true end
	function it:getId() return self.id end
	function it:getAttribute(key) return self.attributes[key] or "" end
	function it:hasAttribute(key) return key == ITEM_ATTRIBUTE_CHARGES and self.transformedTo ~= nil end
	function it:setAttribute(key, value) self.attributes[key] = value end
	function it:transform(newId) self.transformedTo = newId; self.id = newId return true end
	function it:decay() end
	function it:remove(n) self.removed = self.removed + (n or 1) return true end
	function it:getParent() return nil end
	function it:getType() return {usesSlot = function() return false end} end
	return it
end
local function newPlayer()
	local p = {cancels = {}, effects = 0}
	function p:sendCancelMessage(text) self.cancels[#self.cancels + 1] = text end
	function p:sendTextMessage() end
	function p:say() end
	function p:getPosition() return {sendMagicEffect = function() p.effects = p.effects + 1 end} end
	return p
end

local env = setmetatable({}, {__index = _G})
assert(loadfile("data/actions/scripts/others/enchanting.lua", "t", env))()
local onUse = env.onUse
check(type(onUse) == "function", "skrypt definiuje onUse")

-- ---------------------------------------------------------------- 1. zwykla bron: bez zmian
local player = newPlayer()
local gem = newItem(7760) -- small enchanted ruby
local axe = newItem(2430) -- knight axe
check(onUse(player, gem, nil, axe, nil, false) == true, "zwykla bron: akcja obsluzona")
eq(axe.transformedTo, 7750, "zwykla bron: zamieniona w ognista")
eq(axe.attributes[ITEM_ATTRIBUTE_CHARGES], 1000, "zwykla bron: 1000 ladunkow")
eq(gem.removed, 1, "zwykla bron: gem zuzyty")
eq(#player.cancels, 0, "zwykla bron: bez komunikatu odmowy")

-- ---------------------------------------------------------------- 2. bron z rzadkoscia
local function refused(label, fields, attributes)
	local p = newPlayer()
	local g = newItem(7760)
	local target = newItem(2430, fields)
	for k, v in pairs(attributes or {}) do target.attributes[k] = v end
	check(onUse(p, g, nil, target, nil, false) == true, label .. ": akcja obsluzona")
	eq(target.transformedTo, nil, label .. ": przedmiot nie jest zamieniany")
	eq(g.removed, 0, label .. ": gem zostaje")
	eq(p.cancels[1], "You cannot enchant an item that has rarity, gem or corruption bonuses.", label .. ": komunikat")
	eq(p.effects, 0, label .. ": bez efektu udanego zaklecia")
end
refused("rzadka bron", {rarity = 2})
refused("bron z afiksami", {affixes = {{value = 5}}})
refused("bron z gemem albo korupcja (same mods)", nil, {mods = "maxhealth:40"})

-- ---------------------------------------------------------------- 3. bez biblioteki rzadkosci decyduje sam atrybut
RARITY = nil
refused("bez RARITY, z mods", nil, {mods = "attackmin:3"})
player = newPlayer()
gem, axe = newItem(7761), newItem(2430)
onUse(player, gem, nil, axe, nil, false)
eq(axe.transformedTo, 7860, "bez RARITY, zwykla bron: zaklecie dziala")

print(string.format("enchanting_bonuses: %d sprawdzen, %d bledow", checks, failures))
if failures > 0 then
	os.exit(1)
end
