-- Blysk rzadkosci na zwlokach (data/lib/core/loot_beam.lua) - komenda GM do podgladu.
--
--   /lootbeam <0-5>            blysk w kolorze rzadkosci przedmiotu (0 Common .. 5 Mythic Unique)
--   /lootbeam corrupted        kolor korupcji
--   /lootbeam <motyw mapy>     np. /lootbeam aquatic
--   /lootbeam <0-5>, <motyw>   oba naraz, na zmiane (jak przy zrzucie przedmiotu i mapy)
-- Efekt pojawia sie na kratce przed graczem i trwa LOOT_BEAM.duration (30 s).

local OFFSET = {
	[DIRECTION_NORTH] = {0, -1},
	[DIRECTION_EAST] = {1, 0},
	[DIRECTION_SOUTH] = {0, 1},
	[DIRECTION_WEST] = {-1, 0},
}

local function isGod(player)
	return player:getGroup():getAccess() and player:getAccountType() >= ACCOUNT_TYPE_GOD
end

-- Efekt dla slowa z komendy: stopien rzadkosci, "corrupted" albo nazwa motywu mapy.
-- Zwraca (efekt, czyMapa) albo nil.
local function resolve(word)
	word = word:lower()
	local tier = tonumber(word)
	if tier then
		return RARITY_EFFECTS.item[tier], false
	end
	if word == "corrupted" then
		return RARITY_EFFECTS.corrupted, false
	end
	for mapId, effect in pairs(RARITY_EFFECTS.map) do
		local map = DUNGEON and DUNGEON.maps[mapId]
		if map and map.name:lower() == word then
			return effect, true
		end
	end
	return nil
end

local talk = TalkAction("/lootbeam")

function talk.onSay(player, words, param)
	if not isGod(player) then
		return true
	end
	if not LOOT_BEAM or not RARITY_EFFECTS then
		player:sendCancelMessage("Loot beams are not loaded on this server.")
		return false
	end

	local itemEffect, mapEffect = 0, 0
	for _, word in ipairs(param:splitTrimmed(",")) do
		local effect, isMap = resolve(word)
		if not effect then
			player:sendCancelMessage("Usage: /lootbeam <0-5 | corrupted | map theme>[, <second>]")
			return false
		end
		if isMap then
			mapEffect = effect
		else
			itemEffect = effect
		end
	end
	if itemEffect == 0 and mapEffect == 0 then
		player:sendCancelMessage("Usage: /lootbeam <0-5 | corrupted | map theme>[, <second>]")
		return false
	end

	local position = player:getPosition()
	local offset = OFFSET[player:getDirection()] or {0, 1}
	LOOT_BEAM.startEffects(Position(position.x + offset[1], position.y + offset[2], position.z), itemEffect, mapEffect)
	player:sendTextMessage(MESSAGE_STATUS_CONSOLE_BLUE, string.format("Loot beam started for %d seconds.", LOOT_BEAM.duration / 1000))
	return false
end

talk:separator(" ")
talk:register()
