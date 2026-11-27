-- Podglad efektow i pociskow po numerze - komendy GM do testow (notes/23-efekty-honey.md).
-- Od 21.11.2026 efekty i pociski ida w protokole jako U16, wiec dzialaja tez numery > 255
-- (paczka z HoneyClient: efekty 350-3096, pociski 83-336).
--
--   /effect id            efekt na kratce przed graczem
--   /effect od, do        kolejne efekty od..do (max 40), co 0,8 s, z numerem w konsoli
--   /missile id           pocisk od gracza do kratki 4 pola przed nim

local MAX_SERIES = 40
local SERIES_DELAY = 800
local MAX_ID = 65535

local DIRECTION_OFFSET = {
	[DIRECTION_NORTH] = {0, -1},
	[DIRECTION_EAST] = {1, 0},
	[DIRECTION_SOUTH] = {0, 1},
	[DIRECTION_WEST] = {-1, 0},
}

local function isGod(player)
	return player:getGroup():getAccess() and player:getAccountType() >= ACCOUNT_TYPE_GOD
end

local function frontPosition(player, distance)
	local position = player:getPosition()
	local offset = DIRECTION_OFFSET[player:getDirection()] or {0, 1}
	return Position(position.x + offset[1] * distance, position.y + offset[2] * distance, position.z)
end

local function validId(value)
	local id = tonumber(value)
	if id and id >= 1 and id <= MAX_ID and id == math.floor(id) then
		return id
	end
	return nil
end

-- addEvent dostaje same liczby (gracz po id), nie userdata - pulapka z notes/10-pulapki.md
local function showEffect(playerId, x, y, z, effectId)
	local player = Player(playerId)
	if not player then
		return
	end
	Position(x, y, z):sendMagicEffect(effectId)
	player:sendTextMessage(MESSAGE_STATUS_CONSOLE_BLUE, "Effect " .. effectId)
end

local effect = TalkAction("/effect")

function effect.onSay(player, words, param)
	if not isGod(player) then
		return true
	end
	local split = param:splitTrimmed(",")
	local first, last = validId(split[1]), validId(split[2] or split[1])
	if not first or not last or last < first then
		player:sendCancelMessage("Usage: /effect <id>  or  /effect <from>, <to>")
		return false
	end
	if last - first + 1 > MAX_SERIES then
		last = first + MAX_SERIES - 1
	end
	local position = frontPosition(player, 1)
	for id = first, last do
		addEvent(showEffect, (id - first) * SERIES_DELAY, player:getId(), position.x, position.y, position.z, id)
	end
	return false
end

effect:separator(" ")
effect:register()

local missile = TalkAction("/missile")

function missile.onSay(player, words, param)
	if not isGod(player) then
		return true
	end
	local id = validId(param)
	if not id then
		player:sendCancelMessage("Usage: /missile <id>")
		return false
	end
	player:getPosition():sendDistanceEffect(frontPosition(player, 4), id)
	player:sendTextMessage(MESSAGE_STATUS_CONSOLE_BLUE, "Missile " .. id)
	return false
end

missile:separator(" ")
missile:register()
