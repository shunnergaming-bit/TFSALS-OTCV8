-- Stable IDs: do not reuse IDs after assigning them to players.
PLAYER_TITLES = {
    opcode = 69,
    storage = 56090,
    definitions = {
        [1] = {name = "Admin", color = "#ff3030"},
        [2] = {name = "Hero", color = "#ffd966"},
        [3] = {name = "Champion", color = "#ad7bff"}
    }
}

function Player.getTitleId(self)
    local id = self:getStorageValue(PLAYER_TITLES.storage)
    return PLAYER_TITLES.definitions[id] and id or 0
end

function PLAYER_TITLES.send(viewer, target)
    if not viewer:isUsingOtClient() or not viewer:canSee(target:getPosition())
        or not viewer:canSeeCreature(target) then return end
    local title = PLAYER_TITLES.definitions[target:getTitleId()]
    viewer:sendExtendedOpcode(PLAYER_TITLES.opcode, json.encode({
        id = target:getId(), name = target:getName(),
        title = title and title.name or "", color = title and title.color or "#ffffff"
    }))
end

function Player.setTitleId(self, id)
    if id ~= 0 and not PLAYER_TITLES.definitions[id] then return false end
    self:setStorageValue(PLAYER_TITLES.storage, id)
    for _, viewer in ipairs(Game.getSpectators(self:getPosition(), true, true, 18, 18, 14, 14)) do
        PLAYER_TITLES.send(viewer, self)
    end
    return true
end

function PLAYER_TITLES.handleOpcode(viewer, buffer)
    if #buffer > 2048 then return end
    local ok, request = pcall(json.decode, buffer)
    if not ok or type(request) ~= "table" or type(request.ids) ~= "table" then return end
    for index, id in ipairs(request.ids) do
        if index > 64 then break end
        if type(id) == "number" and id > 0 and id <= 4294967295 and id % 1 == 0 then
            local target = Player(id)
            if target then PLAYER_TITLES.send(viewer, target) end
        end
    end
end
