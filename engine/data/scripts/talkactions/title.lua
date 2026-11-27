local talk = TalkAction("/title")

function talk.onSay(player, words, param)
    if not player:getGroup():getAccess() then return true end
    if player:getAccountType() < ACCOUNT_TYPE_GOD then return false end
    local name, key = param:match("^%s*(.-)%s*,%s*(.-)%s*$")
    if not name or key == "" then
        player:sendCancelMessage("Usage: /title Player, Admin (or title ID; none removes it)")
        return false
    end
    local id = tonumber(key)
    if key:lower() == "none" then id = 0 end
    if not id then
        for titleId, title in pairs(PLAYER_TITLES.definitions) do
            if title.name:lower() == key:lower() then id = titleId; break end
        end
    end
    if not id or (id ~= 0 and not PLAYER_TITLES.definitions[id]) then
        player:sendCancelMessage("Unknown title. Configure titles in data/lib/core/titles.lua.")
        return false
    end
    local target = Player(name)
    if not target then
        player:sendCancelMessage("That player is not online.")
        return false
    end
    target:setTitleId(id)
    player:sendTextMessage(MESSAGE_INFO_DESCR, "Title updated for " .. target:getName() .. ".")
    return false
end

talk:separator(" ")
talk:register()
