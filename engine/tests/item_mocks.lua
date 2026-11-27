-- Wspolne atrapy silnika dla testow przedmiotow (sockets.lua, corruption.lua).
-- Uzycie: local M = dofile('tests/item_mocks.lua')

-- === atrapy silnika ===
bit = {band = function(a, b) return a & b end}
WEAPON_NONE, WEAPON_SWORD, WEAPON_CLUB, WEAPON_AXE, WEAPON_SHIELD, WEAPON_DISTANCE, WEAPON_WAND, WEAPON_AMMO = 0, 1, 2, 3, 4, 5, 6, 7
SLOTP_HEAD, SLOTP_NECKLACE, SLOTP_BACKPACK, SLOTP_ARMOR, SLOTP_RIGHT, SLOTP_LEFT, SLOTP_LEGS, SLOTP_FEET, SLOTP_RING, SLOTP_AMMO =
	1, 2, 4, 8, 16, 32, 64, 128, 256, 512
SLOTP_TWO_HAND, SLOTP_BELT, SLOTP_POTION = 2048, 4096, 8192
CONST_SLOT_HEAD, CONST_SLOT_NECKLACE, CONST_SLOT_BACKPACK, CONST_SLOT_ARMOR, CONST_SLOT_RIGHT, CONST_SLOT_LEFT = 1, 2, 3, 4, 5, 6
CONST_SLOT_LEGS, CONST_SLOT_FEET, CONST_SLOT_RING, CONST_SLOT_AMMO = 7, 8, 9, 10
CONST_SLOT_BELT, CONST_SLOT_LAST = 15, 15
SKILL_ATTACKSPEED, SKILL_MELEE, SKILL_DISTANCE, SKILL_MAGLEVEL = 0, 1, 4, 7
STAT_MAGICPOINTS = 3
CONST_ME_MAGIC_GREEN, CONST_ME_MORTAREA = 13, 17
MESSAGE_INFO_DESCR = 22
RETURNVALUE_NOERROR = 0
json = {encode = function() return "{}" end}

local types = {
	[100] = {weapon = WEAPON_SWORD, slot = SLOTP_LEFT},                  -- miecz 1H
	[101] = {weapon = WEAPON_AXE, slot = SLOTP_LEFT + SLOTP_TWO_HAND},   -- topor 2H
	[102] = {weapon = WEAPON_NONE, slot = SLOTP_ARMOR},                  -- zbroja
	[103] = {weapon = WEAPON_NONE, slot = SLOTP_RING},                   -- pierscien
	[104] = {weapon = WEAPON_SHIELD, slot = SLOTP_LEFT},                 -- tarcza
	[105] = {weapon = WEAPON_NONE, slot = SLOTP_HEAD},                   -- helm
	[106] = {weapon = WEAPON_NONE, slot = SLOTP_BELT},                   -- pas
	[107] = {weapon = WEAPON_NONE, slot = 0, stackable = true},          -- zwykly stack
	[108] = {weapon = WEAPON_NONE, slot = SLOTP_ARMOR, rarity = 4},      -- staly unikat
	[109] = {weapon = WEAPON_NONE, slot = SLOTP_FEET},                   -- buty
}
local function gemType(id)
	return {weapon = WEAPON_NONE, slot = 0, stackable = true}
end

function ItemType(id)
	local data = types[id] or gemType(id)
	return {
		getId = function() return id end,
		getClientId = function() return id + 10000 end,
		getWeaponType = function() return data.weapon end,
		getSlotPosition = function() return data.slot end,
		isTwoHanded = function() return data.slot & SLOTP_TWO_HAND ~= 0 end,
		isStackable = function() return data.stackable == true end,
		getDuration = function() return 0 end,
		getCharges = function() return 0 end,
		hasShowDuration = function() return false end,
		hasShowCharges = function() return false end,
		getTransformEquipId = function() return 0 end,
		getTransformDeEquipId = function() return 0 end,
		getName = function() return "item " .. id end,
	}
end

local Item = {}
Item.__index = Item
Item.__eq = function(a, b) return rawequal(a, b) end
local created = {}

local function newItem(id, count, parent)
	local item = setmetatable({id = id, count = count or 1, attrs = {}, custom = {}, parent = parent, removed = false}, Item)
	return item
end
function Item:isItem() return true end
function Item:getId() return self.id end
function Item:getCount() return self.count end
function Item:getCharges() return 0 end
function Item:getName() return self.attrs.name or ("item " .. self.id) end
function Item:getAttribute(key) return self.attrs[key] end
function Item:setAttribute(key, value) self.attrs[key] = value end
function Item:removeAttribute(key) self.attrs[key] = nil end
function Item:getCustomAttribute(key) return self.custom[key] end
function Item:setCustomAttribute(key, value) self.custom[key] = value end
function Item:removeCustomAttribute(key) self.custom[key] = nil end
function Item:getRarity() return (types[self.id] and types[self.id].rarity) or tonumber(self.attrs.rarity) or 0 end
function Item:getParent() return self.parent end
function Item:getTopParent() return self.owner end
function Item:remove(n)
	n = n or self.count
	self.count = self.count - n
	if self.count <= 0 then self.removed = true end
	return true
end

function Game_createItem(id, count) local i = newItem(id, count); created[#created + 1] = i; return i end
Game = {createItem = Game_createItem}

local function fakePlayer()
	local p = {slots = {}, messages = {}, cancels = {}, added = {}}
	function p:getSlotItem(slot) return self.slots[slot] end
	function p:sendCancelMessage(text) self.cancels[#self.cancels + 1] = text end
	function p:sendTextMessage(_, text) self.messages[#self.messages + 1] = text end
	function p:getPosition() return {sendMagicEffect = function() end} end
	function p:addItemEx(item) self.added[#self.added + 1] = item; item.owner = self; return RETURNVALUE_NOERROR end
	function p:addItem(id, count) self.added[#self.added + 1] = newItem(id, count) return true end
	function p:sendExtendedOpcode() self.refreshed = (self.refreshed or 0) + 1 end
	return p
end

local function carried(player, id, count)
	local item = newItem(id, count)
	item.owner = player
	item.parent = {} -- plecak: nie ma getSlotItem
	return item
end

local function equip(player, item, slot)
	item.owner = player
	item.parent = player
	player.slots[slot] = item
end


return {newItem = newItem, fakePlayer = fakePlayer, carried = carried, equip = equip, types = types}
