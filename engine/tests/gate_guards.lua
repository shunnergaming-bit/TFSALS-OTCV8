-- Test straznikow przejsc bez misji (lib/core/gate_guards.lua + scripts/quests/gate_guards.lua).
--   cd ~/tfs1098/server && lua5.4 tests/gate_guards.lua
dofile("data/lib/core/storages.lua")
dofile("data/lib/core/gate_guards.lua")
local failed = 0
local function check(name, ok) if not ok then failed = failed + 1; print("BLAD " .. name) end end
local function newPlayer(access)
	local p = {storage = {}}
	function p:getStorageValue(key) return self.storage[key] or -1 end
	function p:setStorageValue(key, value) self.storage[key] = value end
	function p:getGroup() return {getAccess = function() return access == true end} end
	function p:getPlayer() return self end
	function p:teleportTo(position) self.teleported = position end
	function p:sendCancelMessage(text) self.cancel = text end
	return p
end
local gates, positions = {}, {}
function MoveEvent()
	local e = {}
	function e:type() end
	function e:position(p) positions[#positions + 1] = p end
	function e:register() gates[#gates + 1] = self end
	return e
end
function Position(x, y, z) return {x = x, y = y, z = z} end
dofile("data/scripts/quests/gate_guards.lua")

local guard = GATE_GUARDS.list["Guard Hadwin"]
check("trzy kratki Hadwina - caly przekroj mostu", #gates == 1 and #positions == 3 and positions[1].x == 4102 and positions[1].y == 3265 and positions[1].z == 5)
local rows = {}
for _, position in ipairs(positions) do rows[position.y] = position.x == 4102 and position.z == 5 end
check("pilnowane rzedy 3264, 3265 i 3266", rows[3264] and rows[3265] and rows[3266])
local player, from = newPlayer(), Position(4102, 3264, 5)
check("bez zgody gracz jest cofany", gates[1].onStepIn(player, nil, positions[1], from) == false and player.teleported == from and player.cancel == guard.blockedMessage)
check("konto z dostepem przechodzi", gates[1].onStepIn(newPlayer(true), nil, positions[1], from) == true)
check("potwor nie jest cofany", gates[1].onStepIn({getPlayer = function() return nil end}, nil, positions[1], from) == true)
check("otwarcie przejscia", GATE_GUARDS.open(player, "Guard Hadwin") and GATE_GUARDS.mayPass(player, guard))
player.teleported = nil
check("po otwarciu przechodzi", gates[1].onStepIn(player, nil, positions[1], from) == true and player.teleported == nil)
check("nieznany straznik", GATE_GUARDS.open(player, "Nobody") == false)
print(string.format("gate_guards: %d bledow", failed))
os.exit(failed == 0 and 0 or 1)
