-- Test teleportu 4116, 3200, 6 (scripts/movements/exp_teleport.lua): gracz trafia do swiatyni swojego miasta.
--   cd ~/tfs1098/server && lua5.4 tests/exp_teleport.lua
local failed = 0
local function check(name, ok) if not ok then failed = failed + 1; print("BLAD " .. name) end end
CONST_ME_TELEPORT = 11
local effects, created, events, registered = {}, {}, {}, nil
local meta = {}
meta.__index = meta
function meta:sendMagicEffect(effect) effects[#effects + 1] = {self, effect} end
function Position(x, y, z) return setmetatable({x = x, y = y, z = z}, meta) end
function MoveEvent()
	local e = {}
	function e:type(kind) self.kind = kind end
	function e:position(p) registered = p end
	function e:register() events.move = self end
	return e
end
function GlobalEvent(name) local e = {}; function e:register() events.startup = self end; return e end
local hasPortal = false
function Tile() return {getItemById = function() return hasPortal and {} or nil end} end
Game = {createItem = function(id, count, position) created[#created + 1] = {id, position} end}
dofile("data/scripts/movements/exp_teleport.lua")

check("kratka teleportu", registered.x == 4116 and registered.y == 3200 and registered.z == 6 and events.move.kind == "stepin")
local temple = Position(4133, 2946, 6)
local player = {getTown = function() return {getTemplePosition = function() return temple end} end}
player.getPlayer = function() return player end
player.teleportTo = function(_, position) player.at = position end
check("gracz trafia do swiatyni", events.move.onStepIn(player, nil, registered, Position(4116, 3199, 6)) == true and player.at == temple)
check("efekt na wejsciu i wyjsciu", #effects == 2 and effects[1][1] == registered and effects[2][1] == temple)
local monsterMoved = false
check("potwor nie jest przenoszony", events.move.onStepIn({getPlayer = function() return nil end, teleportTo = function() monsterMoved = true end}, nil, registered, registered) == true and not monsterMoved)
events.startup.onStartup()
check("start stawia wyglad portalu", #created == 1 and created[1][1] == 1387 and created[1][2].x == 4116)
hasPortal = true
events.startup.onStartup()
check("istniejacego portalu nie dubluje", #created == 1)
print(string.format("exp_teleport: %d bledow", failed))
os.exit(failed == 0 and 0 or 1)
