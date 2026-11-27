-- Nazwa przeniesionego lootu jedzie zaraz po natywnym pakiecie ruchu itemu.
-- Klient dostaje stan konkretnych kratek, bez zgadywania tozsamosci po typie.
local OPCODE_LOOT_RARITY = 65
local MAX_ITEMS = 8
local MAX_BYTES = 6000

local function snapshot(tile)
	local pos = tile:getPosition()
	local items = {}
	for _, item in ipairs(tile:getItems() or {}) do
		local itemType = ItemType(item:getId())
		if itemType:isPickupable() and not itemType:isGroundTile() then
			-- Nie wysylamy niepelnego ukladu: klient nadal moze o niego zapytac.
			if #items >= MAX_ITEMS then
				return nil
			end
			RARITY.normalizeName(item)
			-- gemy i narzedzia socketow: wlasny styl etykiety ("gem") i kolor kamienia
			local socketColor = SOCKETS.colorOf(item) or CORRUPTION.colorOf(item)
			items[#items + 1] = {
				id = itemType:getClientId(),
				count = itemType:isStackable() and math.min(255, item:getCount()) or 1,
				tier = socketColor and "gem" or RARITY.tierData(RARITY.of(item)).key,
				name = item:getName(),
				color = DUNGEON.isMap(item) and DUNGEON.maps[item:getId()].color or socketColor
			}
		end
	end
	return {x = pos.x, y = pos.y, z = pos.z, items = items}
end

local event = Event()
event.onItemMoved = function(self, item, count, fromPosition, toPosition, fromThing, toThing)
	local tiles, seen = {}, {}
	local function addTile(tile)
		if not tile then return end
		local pos = tile:getPosition()
		local key = pos.x .. ',' .. pos.y .. ',' .. pos.z
		if seen[key] then return end
		seen[key] = true
		tiles[#tiles + 1] = tile
	end

	if fromPosition.x ~= CONTAINER_POSITION then
		addTile(Tile(fromPosition))
	end
	if toPosition.x ~= CONTAINER_POSITION then
		-- Schody/teleport moga skierowac rzecz na inna kratke niz cel kursora.
		addTile(item:getTile() or Tile(toPosition))
	end

	for _, tile in ipairs(tiles) do
		local entry = snapshot(tile)
		if entry then
			local encoded = json.encode({action = 'update', tiles = {entry}})
			if #encoded <= MAX_BYTES then
				local pos = tile:getPosition()
				for _, viewer in ipairs(Game.getSpectators(pos, false, true, 17, 17, 12, 12)) do
					if viewer:isUsingOtClient() and viewer:canSee(pos) then
						viewer:sendExtendedOpcode(OPCODE_LOOT_RARITY, encoded)
					end
				end
			end
		end
	end
end

event:register()
