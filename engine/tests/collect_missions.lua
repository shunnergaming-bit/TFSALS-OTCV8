-- Test misji zbierania (lib/core/collect_missions.lua): przyjecie, oddawanie partiami, ukonczenie.
--   cd ~/tfs1098/server && lua5.4 tests/collect_missions.lua
dofile("data/lib/core/storages.lua")
dofile("data/lib/core/collect_missions.lua")
local failed = 0
local function check(name, ok) if not ok then failed = failed + 1; print("BLAD " .. name) end end
local player = {storage = {}, items = {}}
function player:getStorageValue(key) return self.storage[key] or -1 end
function player:setStorageValue(key, value) self.storage[key] = value end
function player:getItemCount(id) return self.items[id] or 0 end
function player:removeItem(id, count)
	if (self.items[id] or 0) < count then return false end
	self.items[id] = self.items[id] - count
	return true
end
local missions = COLLECT_MISSIONS.list["Herbalist Selene"]
local mission = missions[1]
check("Selene ma dwie misje", #missions == 2 and COLLECT_MISSIONS.current(player, "Herbalist Selene") == mission)
check("misja: 120 moon flower", mission.itemId == 2741 and mission.required == 120)
for _, field in ipairs({"offer", "accepted", "declined", "progress", "handedIn", "completed", "done", "keyword"}) do
	check("tekst " .. field, type(mission[field]) == "string" and mission[field] ~= "")
end
player.items[2741] = 50
local amount, total, finished = COLLECT_MISSIONS.handIn(player, mission)
check("przed przyjeciem nic nie zabiera", amount == 0 and player.items[2741] == 50 and not finished)
check("przyjecie", COLLECT_MISSIONS.start(player, mission) and not COLLECT_MISSIONS.start(player, mission))
amount, total, finished = COLLECT_MISSIONS.handIn(player, mission)
check("pierwsza partia 50", amount == 50 and total == 50 and not finished and player.items[2741] == 0)
amount, total, finished = COLLECT_MISSIONS.handIn(player, mission)
check("bez kwiatow nic sie nie zmienia", amount == 0 and total == 50 and not finished)
player.items[2741] = 100
amount, total, finished = COLLECT_MISSIONS.handIn(player, mission)
check("ostatnia partia: bierze tylko brakujace 70", amount == 70 and total == 120 and finished and player.items[2741] == 30)
check("stan ukonczony", COLLECT_MISSIONS.state(player, mission) == COLLECT_MISSIONS.STATE_DONE)
amount = COLLECT_MISSIONS.handIn(player, mission)
check("po ukonczeniu nic nie zabiera", amount == 0 and player.items[2741] == 30)
local rewarded = 0
mission.reward = function() rewarded = rewarded + 1 end
player.storage = {}
COLLECT_MISSIONS.start(player, mission); player.items[2741] = 120
COLLECT_MISSIONS.handIn(player, mission); COLLECT_MISSIONS.handIn(player, mission)
check("nagroda (gdy bedzie) wydawana raz", rewarded == 1)
-- druga misja: 50 some leaves, dostepna dopiero po kwiatach
local leaves = missions[2]
check("druga misja: 50 some leaves", leaves.itemId == 2244 and leaves.required == 50)
for _, field in ipairs({"offer", "accepted", "declined", "progress", "handedIn", "completed", "done", "keyword"}) do
	check("lisciowy tekst " .. field, type(leaves[field]) == "string" and leaves[field] ~= "")
end
check("po kwiatach kolej na liscie", COLLECT_MISSIONS.current(player, "Herbalist Selene") == leaves)
player.items[2244] = 20
check("liscie przed przyjeciem nie sa zabierane", COLLECT_MISSIONS.handIn(player, leaves) == 0 and player.items[2244] == 20)
COLLECT_MISSIONS.start(player, leaves)
amount, total, finished = COLLECT_MISSIONS.handIn(player, leaves)
check("20 lisci", amount == 20 and total == 20 and not finished)
player.items[2244] = 40
amount, total, finished = COLLECT_MISSIONS.handIn(player, leaves)
check("ostatnie 30 lisci konczy misje", amount == 30 and total == 50 and finished and player.items[2244] == 10)
check("po obu misjach zostaje ostatnia (tekst done)", COLLECT_MISSIONS.current(player, "Herbalist Selene") == leaves
	and COLLECT_MISSIONS.state(player, leaves) == COLLECT_MISSIONS.STATE_DONE)
check("NPC bez misji", COLLECT_MISSIONS.current(player, "Nobody") == nil)
local fresh = {storage = {}}
function fresh:getStorageValue(key) return self.storage[key] or -1 end
check("nowy gracz zaczyna od kwiatow", COLLECT_MISSIONS.current(fresh, "Herbalist Selene") == mission)
print(string.format("collect_missions: %d bledow", failed))
os.exit(failed == 0 and 0 or 1)
