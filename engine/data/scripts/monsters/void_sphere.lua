-- Void sphere: chance is in basis points (100 = 1%).
local config = {
    itemId = 59124,
    chance = 7, -- 0.07% per eligible kill (7 out of 10000)
    magicChance = 75, -- remaining 25%: Elite
    radius = 3,
    magic = {count = 6, name = "Magic", health = 2, speed = 1.1, skull = SKULL_BLUE},
    elite = {count = 4, name = "Elite", health = 4, speed = 1.2, skull = SKULL_RED},
}
local generated = {}
local monsterAttribute = "voidSphereMonster"

local function safeTile(position)
    local tile = Tile(position)
    return tile and tile:getGround() and not tile:getHouse()
        and not tile:hasFlag(TILESTATE_PROTECTIONZONE)
        and not tile:hasFlag(TILESTATE_FLOORCHANGE)
        and not tile:getItemByType(ITEM_TYPE_TELEPORT)
        and tile:isWalkable() and tile
end

local function playerOwner(creature)
    if not creature then return nil end
    if creature:isPlayer() then return creature end
    local master = creature:getMaster()
    return master and master:isPlayer() and master or nil
end

local death = CreatureEvent("VoidSphereDeath")
function death.onDeath(monster, corpse, killer, mostDamageKiller)
    local id = monster:getId()
    if generated[id] then
        generated[id] = nil
        return true
    end
    if monster:getMaster() or not (playerOwner(killer) or playerOwner(mostDamageKiller)) then
        return true
    end
    if math.random(10000) > config.chance then return true end
    local position = monster:getPosition()
    local tile = safeTile(position)
    if not tile or tile:getItemById(config.itemId) then return true end
    local sphere = Game.createItem(config.itemId, 1, position)
    if sphere then
        sphere:setCustomAttribute(monsterAttribute, monster:getType():name())
        sphere:decay()
        position:sendMagicEffect(CONST_ME_TELEPORT)
    end
    return true
end
death:register()

local spawn = Event()
function spawn.onSpawn(monster, position, startup, artificial)
    monster:registerEvent("VoidSphereDeath")
    return true
end
spawn:register()

local movement = MoveEvent()
function movement.onStepIn(creature, item, position, fromPosition)
    if not creature:isPlayer() then return true end
    local name = item:getCustomAttribute(monsterAttribute)
    if type(name) ~= "string" or not MonsterType(name) or not safeTile(position) then
        return true
    end
    local roll = math.random(100)
    local variant
    if roll <= config.magicChance then
        variant = config.magic
    else
        variant = config.elite
    end
    local summoned = {}
    -- No forced placement: walls, creatures and forbidden tiles remain respected.
    for radius = 1, config.radius do
        for dx = -radius, radius do
            for dy = -radius, radius do
                if #summoned < variant.count and (math.abs(dx) == radius or math.abs(dy) == radius) then
                    local destination = Position(position.x + dx, position.y + dy, position.z)
                    local tile = safeTile(destination)
                    if tile and not tile:getTopCreature() and position:isSightClear(destination) then
                        local monster = Game.createMonster(name, destination, false, false)
                        if monster then
                            generated[monster:getId()] = true
                            summoned[#summoned + 1] = monster
                        end
                    end
                end
            end
        end
    end
    if #summoned ~= variant.count then
        for _, monster in ipairs(summoned) do
            generated[monster:getId()] = nil
            monster:remove()
        end
        creature:sendCancelMessage("Void sphere needs more free space. Step in again to try.")
        return true
    end
    item:remove(1)
    for _, monster in ipairs(summoned) do
        monster:rename(variant.name .. " " .. name, "a " .. variant.name:lower() .. " " .. name:lower())
        monster:setMaxHealth(math.floor(monster:getMaxHealth() * variant.health))
        monster:addHealth(monster:getMaxHealth())
        monster:changeSpeed(math.floor(monster:getSpeed() * (variant.speed - 1)))
        monster:setSkull(variant.skull)
        monster:setTarget(creature)
        monster:getPosition():sendMagicEffect(CONST_ME_TELEPORT)
    end
    creature:sendTextMessage(MESSAGE_EVENT_ADVANCE,
        string.format("Void sphere unleashed %d %s!", variant.count,
            variant.name .. " " .. name))
    return true
end
movement:type("stepin")
movement:id(config.itemId)
movement:register()

-- Despawned monsters do not run onDeath. Remove their recursion guards as well.
local cleanup = GlobalEvent("VoidSphereCleanup")
function cleanup.onThink(interval)
    for id in pairs(generated) do
        if not Monster(id) then generated[id] = nil end
    end
    return true
end
cleanup:interval(60000)
cleanup:register()
