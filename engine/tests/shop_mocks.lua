-- Wspolne atrapy silnika dla testow sklepu (tests/shop.lua, tests/shop_client.lua):
-- przedmioty z prawdziwego items.xml i custom-items.json, mounty z mounts.xml, baza
-- (accounts.premium_points + shop_history) i gracz. Uzycie z katalogu serwera:
--   json = dofile("data/lib/compat/json.lua") or json
--   local M = dofile("tests/shop_mocks.lua")
--
-- Atrapa bazy rozpoznaje zapytania po DOKLADNYM tekscie. Te same zapytania przeszly probe
-- na prawdziwym MariaDB (tabele tymczasowe, notes/26-sklep.md) - po zmianie SQL w shop.lua
-- trzeba powtorzyc probe i poprawic wzorce tutaj.

local M = {}

-- === stale silnika ===
RETURNVALUE_NOERROR, RETURNVALUE_NOTENOUGHROOM = 0, 1
INDEX_WHEREEVER, FLAG_NOLIMIT = -1, 1
MESSAGE_INFO_DESCR, MESSAGE_STATUS_WARNING = 22, 18

-- wirtualny zegar: limity czasowe sklepu licza sie w sekundach os.time()
local realTime = os.time
local clock = 1795300000
os.time = function(arg) if arg then return realTime(arg) end return clock end
function M.now() return clock end
function M.advance(seconds) clock = clock + seconds end

-- === przedmioty z prawdziwego items.xml i custom-items.json ===
local itemNames, clientIds, stackable = {}, {}, {}
do
	local file = assert(io.open("data/items/items.xml"), "brak data/items/items.xml - uruchom z katalogu server")
	for line in file:lines() do
		local id = line:match('<item id="(%d+)"')
		if id then
			itemNames[tonumber(id)] = line:match('name="([^"]*)"') or ""
		else
			local from, to = line:match('<item fromid="(%d+)" toid="(%d+)"')
			if from then
				for rangeId = tonumber(from), tonumber(to) do
					itemNames[rangeId] = line:match('name="([^"]*)"') or ""
				end
			end
		end
	end
	file:close()

	local custom = assert(io.open("../client/custom-items.json"))
	for _, entry in ipairs(json.decode(custom:read("a")).items) do
		clientIds[entry.server] = entry.client
		stackable[entry.server] = entry.kind == "stackable-use"
	end
	custom:close()
end

function ItemType(id)
	local known = itemNames[id] ~= nil
	return {
		getId = function() return known and id or 0 end,
		getClientId = function() return clientIds[id] or id end,
		getName = function() return itemNames[id] or "" end,
		isStackable = function() return stackable[id] == true end,
		hasSubType = function() return false end,
	}
end

local created = {}
Game = {
	createItem = function(id, count)
		local item = {id = id, count = count, removed = false}
		function item:remove() self.removed = true return true end
		created[#created + 1] = item
		return item
	end,
	getMounts = function()
		local mounts = {}
		local file = assert(io.open("data/XML/mounts.xml"))
		for line in file:lines() do
			local id, clientId, name = line:match('<mount id="(%d+)" clientid="(%d+)" name="([^"]*)"')
			if id then
				mounts[#mounts + 1] = {id = tonumber(id), clientId = tonumber(clientId), name = name, premium = true}
			end
		end
		file:close()
		return mounts
	end,
}

-- === atrapa bazy: accounts.premium_points i shop_history ===
local accounts, history, nextOrderId = {}, {}, 1
local lastInsertId = 0
local fail = {} -- wstrzykiwane awarie: insert, points, orderReads (liczba), finish; afterInsert = funkcja
local queries = {}

-- Dopisuje wiersz historii z pominieciem sklepu (np. zakup wycofanej oferty).
function M.addOrder(row)
	row.id = nextOrderId
	nextOrderId = nextOrderId + 1
	history[#history + 1] = row
	return row
end

local function findOrder(id)
	for _, row in ipairs(history) do
		if row.id == id then return row end
	end
end

db = {
	escapeString = function(text) return "'" .. tostring(text):gsub("'", "''") .. "'" end,
	lastInsertId = function() return lastInsertId end,
}

function db.query(sql)
	queries[#queries + 1] = sql

	local account, guid, offer, title, cost, orderState, time = sql:match(
		"^INSERT INTO `shop_history` %(`account_id`, `player_id`, `offer`, `title`, `cost`, `state`, `time`%) VALUES %((%d+), (%d+), '(.-)', '(.-)', (%d+), (%d+), (%d+)%)$")
	if account then
		if fail.insert then return false end
		local row = {id = nextOrderId, account_id = tonumber(account), player_id = tonumber(guid), offer = offer, title = title,
			cost = tonumber(cost), state = tonumber(orderState), time = tonumber(time)}
		nextOrderId = nextOrderId + 1
		history[#history + 1] = row
		lastInsertId = row.id
		if fail.afterInsert then fail.afterInsert(row) end
		return true
	end

	local newState, id, oldState = sql:match(
		"^UPDATE `accounts` AS `a` INNER JOIN `shop_history` AS `h` ON `h`%.`account_id` = `a`%.`id` SET `a`%.`premium_points` = `a`%.`premium_points` %- `h`%.`cost`, `h`%.`state` = (%d+) WHERE `h`%.`id` = (%d+) AND `h`%.`state` = (%d+) AND `h`%.`cost` > 0 AND `a`%.`premium_points` >= `h`%.`cost`$")
	if newState then
		local row = findOrder(tonumber(id))
		local owner = row and accounts[row.account_id]
		if row and owner and row.state == tonumber(oldState) and row.cost > 0 and owner.premium_points >= row.cost then
			owner.premium_points = owner.premium_points - row.cost
			row.state = tonumber(newState)
		end
		return true
	end

	newState, id, oldState = sql:match(
		"^UPDATE `accounts` AS `a` INNER JOIN `shop_history` AS `h` ON `h`%.`account_id` = `a`%.`id` SET `a`%.`premium_points` = `a`%.`premium_points` %+ `h`%.`cost`, `h`%.`state` = (%d+) WHERE `h`%.`id` = (%d+) AND `h`%.`state` = (%d+)$")
	if newState then
		if fail.refund then return false end
		local row = findOrder(tonumber(id))
		local owner = row and accounts[row.account_id]
		if row and owner and row.state == tonumber(oldState) then
			owner.premium_points = owner.premium_points + row.cost
			row.state = tonumber(newState)
		end
		return true
	end

	id, oldState = sql:match("^DELETE FROM `shop_history` WHERE `id` = (%d+) AND `state` = (%d+)$")
	if id then
		for index, row in ipairs(history) do
			if row.id == tonumber(id) and row.state == tonumber(oldState) then
				table.remove(history, index)
				break
			end
		end
		return true
	end

	newState, id, oldState = sql:match("^UPDATE `shop_history` SET `state` = (%d+) WHERE `id` = (%d+) AND `state` = (%d+)$")
	if newState then
		if fail.finish then return false end
		local row = findOrder(tonumber(id))
		if row and row.state == tonumber(oldState) then
			row.state = tonumber(newState)
		end
		return true
	end

	error("atrapa bazy nie zna zapytania: " .. sql)
end

function db.storeQuery(sql)
	queries[#queries + 1] = sql
	local rows

	local id = sql:match("^SELECT `premium_points` FROM `accounts` WHERE `id` = (%d+)$")
	if id then
		if fail.points then return false end
		local account = accounts[tonumber(id)]
		rows = account and {{premium_points = account.premium_points}} or {}
	end

	id = sql:match("^SELECT `account_id`, `offer`, `cost`, `state` FROM `shop_history` WHERE `id` = (%d+)$")
	if id then
		if fail.orderReads and fail.orderReads > 0 then
			fail.orderReads = fail.orderReads - 1
			return false
		end
		local row = findOrder(tonumber(id))
		rows = row and {{account_id = row.account_id, offer = row.offer, cost = row.cost, state = row.state}} or {}
	end

	local account, wanted, limit = sql:match(
		"^SELECT `offer`, `title`, `cost`, `time` FROM `shop_history` WHERE `account_id` = (%d+) AND `state` = (%d+) ORDER BY `id` DESC LIMIT (%d+)$")
	if account then
		rows = {}
		for index = #history, 1, -1 do
			local row = history[index]
			if row.account_id == tonumber(account) and row.state == tonumber(wanted) and #rows < tonumber(limit) then
				rows[#rows + 1] = {offer = row.offer, title = row.title, cost = row.cost, time = row.time}
			end
		end
	end

	if not rows then
		error("atrapa bazy nie zna zapytania: " .. sql)
	end
	if #rows == 0 then
		return false -- jak w TFS: brak wierszy to false
	end
	return {rows = rows, at = 1}
end

result = {
	getNumber = function(res, column) return res.rows[res.at][column] end,
	getString = function(res, column) return tostring(res.rows[res.at][column]) end,
	next = function(res) res.at = res.at + 1 return res.rows[res.at] ~= nil end,
	free = function() end,
}

-- === atrapa gracza ===
local lastGuid = 100
function M.newPlayer(options)
	options = options or {}
	lastGuid = lastGuid + 1
	local p = {
		guid = lastGuid, account = options.account or 1, name = options.name or ("Tester" .. lastGuid),
		access = options.access or false, premiumEndsAt = options.premium and (clock + 86400 * 10) or 0,
		storage = {}, backpack = {}, inboxItems = {}, mounts = {}, texts = {}, shop = {}, partial = nil,
		backpackFull = false, inboxClosed = false, saves = 0,
	}
	function p:getId() return self.guid + 1000 end
	function p:getGuid() return self.guid end
	function p:getAccountId() return self.account end
	function p:getName() return self.name end
	function p:getGroup() return {getAccess = function() return self.access end} end
	function p:getStorageValue(key) return self.storage[key] or -1 end
	function p:setStorageValue(key, value) self.storage[key] = value end
	function p:sendTextMessage(_, text) self.texts[#self.texts + 1] = text end
	function p:save() self.saves = self.saves + 1 return true end
	function p:isPremium() return self.premiumEndsAt > clock end
	function p:getPremiumEndsAt() return self.premiumEndsAt end
	function p:setPremiumEndsAt(value) self.premiumEndsAt = value return true end
	-- jak Player::hasMount i Player::tameMount w silniku
	function p:hasMount(id)
		if self.access then return true end
		if not self:isPremium() then return false end
		return self.mounts[id] == true
	end
	function p:addMount(id)
		if self:hasMount(id) then return false end
		self.mounts[id] = true
		return true
	end
	function p:addItemEx(item, canDropOnMap)
		assert(canDropOnMap == false, "zakup nie moze miec zgody na upuszczenie na mape")
		if self.backpackFull then return RETURNVALUE_NOTENOUGHROOM end
		self.backpack[#self.backpack + 1] = item
		return RETURNVALUE_NOERROR
	end
	function p:getInbox()
		local owner = self
		return {addItemEx = function(_, item)
			if owner.inboxClosed then return RETURNVALUE_NOTENOUGHROOM end
			owner.inboxItems[#owner.inboxItems + 1] = item
			return RETURNVALUE_NOERROR
		end}
	end
	-- Test podpina M.onSend i sam decyduje, co "klient" robi z wiadomoscia.
	function p:sendExtendedOpcode(opcode, buffer)
		assert(#buffer <= 8192, "wiadomosc ponad limit 8192 B: " .. #buffer)
		if M.onSend then M.onSend(self, opcode, buffer) end
	end
	return p
end

M.accounts, M.history, M.fail, M.queries, M.created, M.clientIds = accounts, history, fail, queries, created, clientIds
return M
