-- Test lib/core/groundfx.lua i lib/core/banners.lua na atrapie silnika: celownik, postawienie
-- sztandaru, tick strefy (buff, leczenie, spowolnienie, oslona), wygasniecie i sprzatanie.
--   cd ~/tfs1098/server && lua5.4 tests/banners.lua
json = dofile("data/lib/compat/json.lua") or json

local clock = 1000000
os.mtime = function() return clock end
local events = {}
function addEvent(fn, delay, ...) events[#events + 1] = {at = clock + delay, fn = fn, args = {...}} end
local function advance(ms)
	clock = clock + ms
	local due = events
	events = {}
	for _, event in ipairs(due) do
		if event.at <= clock then event.fn(table.unpack(event.args)) else events[#events + 1] = event end
	end
end

CONDITION_ATTRIBUTES, CONDITION_PARALYZE, CONDITION_SPELLCOOLDOWN = 1, 2, 3
CONDITION_PARAM_SUBID, CONDITION_PARAM_TICKS, CONDITION_PARAM_SPEED = 10, 11, 12
CONDITION_PARAM_SPECIALSKILL_CRITICALHITCHANCE, CONDITION_PARAM_SPECIALSKILL_CRITICALHITAMOUNT = 13, 14
CONST_PROP_BLOCKSOLID, CONST_ME_POFF, RETURNVALUE_NOTENOUGHMANA = 1, 3, 99
function Condition(kind)
	return {kind = kind, params = {}, setParameter = function(self, key, v) self.params[key] = v end}
end

local positionMeta = {}
positionMeta.__index = positionMeta
function positionMeta:isSightClear() return true end
function positionMeta:sendMagicEffect() end
function Position(x, y, z) return setmetatable({x = x, y = y, z = z}, positionMeta) end

local creaturesAt, itemsAt, effects = {}, {}, {}
local pzAt = {} -- kratki strefy ochronnej
TILESTATE_PROTECTIONZONE = 1
local function key(p) return p.x .. "," .. p.y .. "," .. p.z end
function Tile(position)
	if position.x < 90 or position.x > 110 then return nil end -- poza "mapa"
	return {
		getGround = function() return true end,
		hasProperty = function() return false end,
		hasFlag = function(_, flag) return flag == TILESTATE_PROTECTIONZONE and pzAt[key(position)] == true end,
		getCreatures = function() return creaturesAt[key(position)] end,
		getItemById = function(_, id)
			if itemsAt[key(position)] == id then
				return {remove = function() itemsAt[key(position)] = nil end}
			end
		end,
	}
end

local sent = {}
local function newCreature(id, isPlayer, access)
	local c = {id = id, health = 50, maxHealth = 200, mana = 100, conditions = {}, party = nil}
	c.getId = function() return id end
	c.isPlayer = function() return isPlayer end
	c.isMonster = function() return not isPlayer end
	c.getMaster = function() return nil end
	c.getParty = function() return c.party end
	c.getGroup = function() return {getAccess = function() return access or false end} end
	c.getMana = function() return c.mana end
	c.addMana = function(_, v) c.mana = c.mana + v end
	c.getHealth = function() return c.health end
	c.getMaxHealth = function() return c.maxHealth end
	c.addHealth = function(_, v) c.health = math.min(c.maxHealth, c.health + v) end
	c.getBaseSpeed = function() return 200 end
	c.addCondition = function(_, condition) c.conditions[#c.conditions + 1] = condition end
	c.getPosition = function() return Position(100, 100, 7) end
	c.getTile = function() return Tile(c.getPosition()) end -- GROUND_FX.requestAim pyta o strefe rzucajacego
	c.sendCancelMessage = function(_, text) c.cancel = text end
	c.sendExtendedOpcode = function(_, opcode, text)
		assert(opcode == 73 and #text < 8192)
		sent[#sent + 1] = json.decode(text)
	end
	return c
end

local owner = newCreature(1, true)
local ally = newCreature(2, true)
local stranger = newCreature(3, true)
local monster = newCreature(4, false)
local party = {}
owner.party, ally.party = party, party
local online = {[1] = owner}
function Player(id) return online[id] end
Game = {
	getSpectators = function() return {owner} end,
	createItem = function(id, count, position)
		itemsAt[key(position)] = id
		return {decay = function() end}
	end,
}
SPELL_TREE = {
	treesFor = function() return {{nodes = {{name = "War Banner", id = 602}, {name = "Banner of Valor", id = 908},
		{name = "Dread Banner", id = 608}, {name = "Iron Banner", id = 605}}}} end,
	points = function(player, node) return player.points or 0 end,
}

dofile("data/lib/core/groundfx.lua")
dofile("data/lib/core/banners.lua")

local function count(action)
	local n = 0
	for _, message in ipairs(sent) do if message.a == action then n = n + 1 end end
	return n
end
local function castAndPlace(kindName, spell)
	sent = {}
	owner.mana = 100 -- kazdy sztandar kosztuje BANNERS.mana
	assert(BANNERS.cast(owner, kindName), kindName)
	assert(sent[1].a == "aim" and sent[1].s == spell and sent[1].size == BANNERS.aimSize)
	GROUND_FX.handleOpcode(owner, json.encode({a = "aim", s = spell, x = 103, y = 100, z = 7}))
end

-- bez punktow czaru nie da sie rzucic
assert(not BANNERS.cast(owner, "war") and owner.cancel)
owner.points = 10

-- zly klucz, anulowanie i pozycja za daleko nie stawiaja niczego
assert(BANNERS.cast(owner, "war"))
GROUND_FX.handleOpcode(owner, json.encode({a = "aim", s = "Other", x = 103, y = 100, z = 7}))
GROUND_FX.handleOpcode(owner, json.encode({a = "aim", s = "War Banner", x = 109, y = 100, z = 7}))
assert(next(BANNERS.active) == nil and owner.cancel == "That spot is too far away.")
GROUND_FX.handleOpcode(owner, json.encode({a = "aim", s = "War Banner", x = 103, y = 100, z = 7}))
assert(next(BANNERS.active) == nil, "druga odpowiedz na te sama prosbe nie moze nic postawic")

-- War Banner: sojusznicy w strefie dostaja warunek z krytykiem, obcy gracz nie
creaturesAt["103,100,7"] = {owner}
creaturesAt["104,101,7"] = {ally, stranger}
creaturesAt["101,100,7"] = {monster}
castAndPlace("war", "War Banner")
assert(itemsAt["103,100,7"] == 60234 and owner.mana == 60)
assert(#owner.conditions == 2, "cooldown + buff") -- cooldown czaru i warunek krytyka z pierwszego ticka
assert(#ally.conditions == 1 and #stranger.conditions == 0 and #monster.conditions == 0)
assert(ally.conditions[1].params[CONDITION_PARAM_SPECIALSKILL_CRITICALHITCHANCE] == 2000) -- 4 + 1.6 * 10 = 20%
assert(count("replace") == 2 and count("fx") == 3, "strefa + pod stopami; dwa blyski + nad sojusznikami")
local zone = sent[#sent - 3]
for _, message in ipairs(sent) do if message.a == "replace" and message.d == 1 then zone = message end end
assert(#zone.l == 37 * 2 and zone.lp == 1 and zone.e == BANNERS.effects.zone)

-- po 17 s znacznik gasnacy, po 20 s sprzatanie i znikniecie przedmiotu
for _ = 1, 17 do advance(1000) end
sent = {}
advance(1000)
local ending = nil
for _, message in ipairs(sent) do if message.a == "replace" and message.d == 1 then ending = message end end
assert(ending and ending.e == BANNERS.effects.zoneEnding and ending.lp == 0)
advance(1000)
sent = {}
advance(1000)
assert(next(BANNERS.active) == nil and itemsAt["103,100,7"] == nil and count("clear") >= 1)

-- Banner of Valor leczy, Dread Banner spowalnia potwory, Iron Banner daje oslone
castAndPlace("valor", "Banner of Valor")
assert(ally.health == 50 + math.floor(200 * (0.5 + 0.25 * 10) / 100) and stranger.health == 50)
castAndPlace("dread", "Dread Banner")
assert(monster.conditions[1].params[CONDITION_PARAM_SPEED] == -math.floor(200 * 40 / 100))
castAndPlace("iron", "Iron Banner")
assert(BANNERS.guardPercent(2) == 20 and BANNERS.guardPercent(3) == 0)
advance(3000)
assert(BANNERS.guardPercent(2) == 20, "strefa odswieza oslone co tick")

-- wlasciciel sie wylogowal: wszystkie jego sztandary znikaja przy najblizszym ticku
online[1] = nil
advance(1000)
assert(next(BANNERS.active) == nil and itemsAt["103,100,7"] == nil)
clock = clock + 5000
assert(BANNERS.guardPercent(2) == 0, "oslona wygasa sama")

-- kratki strefy ochronnej wypadaja ze strefy: bez znacznika i bez dzialania (prosba usera 24.11.2026)
online[1] = owner
pzAt["104,101,7"], pzAt["103,98,7"] = true, true
ally.conditions = {}
castAndPlace("war", "War Banner")
local pzZone
for _, message in ipairs(sent) do if message.a == "replace" and message.d == 1 then pzZone = message end end
assert(pzZone and #pzZone.l == 35 * 2, "strefa bez 2 kratek PZ")
assert(#ally.conditions == 0, "sojusznik na kratce PZ nie dostaje buffa")

print("banners ok")
