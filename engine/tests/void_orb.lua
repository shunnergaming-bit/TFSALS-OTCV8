-- Test czaru Void Orb Spell na atrapie silnika (wlaczenie, strzal, trafienie, PZ, zgaszenie).
-- Uruchamianie z katalogu serwera:  lua5.4 tests/void_orb.lua
local sent, events, hits, now = {}, {}, {}, 0
local effects = {}
json = {encode = function(v) return v end}
COMBAT_DEATHDAMAGE, CONST_ME_NONE, ORIGIN_SPELL, CONST_ME_POFF = 1, 0, 1, 3
MESSAGE_STATUS_SMALL, TILESTATE_PROTECTIONZONE = 1, 1
function addEvent(fn, delay, ...) events[#events + 1] = {fn = fn, at = now + delay, args = {...}} return #events end
function stopEvent(id) events[id] = nil end
local creatures, pzTiles = {}, {}
local function pos(x, y, z)
	local p = {x = x, y = y, z = z}
	function p:isSightClear() return true end
	function p:sendMagicEffect(id) effects[#effects + 1] = id end
	return p
end
local function creature(id, x, y, kind)
	local c = {id = id, pos = pos(x, y, 7), health = 100, outfit = {lookType = 1, lookRuneEffect = 0}, storage = {}}
	function c:getId() return id end
	function c:getPosition() return self.pos end
	function c:getHealth() return self.health end
	function c:isPlayer() return kind == "player" end
	function c:isMonster() return kind == "monster" end
	function c:getMaster() return nil end
	function c:getPlayer() return kind == "player" and self or nil end
	function c:getMana() return 100 end
	function c:getOutfit() return {lookType = self.outfit.lookType, lookRuneEffect = self.outfit.lookRuneEffect} end
	function c:setOutfit(o) self.outfit = o end
	function c:getStorageValue(k) return self.storage[k] or -1 end
	function c:getTile() return Tile(self.pos) end
	function c:getGroup() return {getAccess = function() return false end} end
	function c:sendTextMessage() end
	function c:sendExtendedOpcode(op, payload) if op ~= 75 then sent[#sent + 1] = payload end end
	creatures[id] = c
	return c
end
function Player(id) local c = creatures[id] return c and c:isPlayer() and c or nil end
function Creature(id) return creatures[id] end
function Tile(p) return {hasFlag = function() return pzTiles[p.x .. ":" .. p.y] == true end} end
Game = {getSpectators = function(p, multi, onlyPlayers, rx)
	local list = {}
	for _, c in pairs(creatures) do
		if (not onlyPlayers or c:isPlayer()) and math.abs(c.pos.x - p.x) <= rx and math.abs(c.pos.y - p.y) <= rx then list[#list + 1] = c end
	end
	return list
end}
function doTargetCombat(cid, target, kind, minimum, maximum) hits[#hits + 1] = {target = target.id, min = minimum, max = maximum} end
SPELL_DAMAGE = {values = function() return -10, -20 end}
dofile("data/lib/core/particles.lua")
dofile("data/lib/core/auras.lua")
dofile("data/lib/core/profession_spells.lua")
RUNE_EFFECTS = {storageCurrent = 71000, has = function(p, id) return p.storage[71000 + id] == 1 end}
dofile("data/lib/core/rune_override.lua")
dofile("data/lib/core/void_orb.lua")
dofile("data/spells/scripts/attack/void_orb.lua")

local function run(ms)
	local stop = now + ms
	while true do
		local nextId
		for id, e in pairs(events) do if e.at <= stop and (not nextId or e.at < events[nextId].at) then nextId = id end end
		if not nextId then break end
		local e = events[nextId]; events[nextId] = nil; now = e.at
		e.fn(table.unpack(e.args))
	end
	now = stop
end
local function check(label, ok) print((ok and "ok   " or "BLAD ") .. label) if not ok then os.exit(1) end end

local player = creature(1, 100, 100, "player")
player.storage[71000] = 12; player.storage[71012] = 1; player.outfit.lookRuneEffect = 12
local far = creature(2, 107, 100, "monster")   -- 7 kratek: poza zasiegiem
check("wlaczenie", onCastSpell(player) == true)
check("kula zalozona", player.outfit.lookRuneEffect == 65)
run(2500)
check("poza zasiegiem nie strzela", #hits == 0 and #sent == 0)
-- 10 potworow w zasiegu: leci 8 pociskow, w 8 najblizszych (id 20 i 21 stoja najdalej)
for index = 0, 7 do creature(10 + index, 101 + index % 4, 99 + math.floor(index / 4), "monster") end
creature(20, 106, 100, "monster"); creature(21, 100, 106, "monster")
run(1000)
local bolts, targets = 0, {}
for _, p in ipairs(sent) do
	if p.effect == "void_orb_bolt" then
		bolts = bolts + 1; targets[p.toId] = (targets[p.toId] or 0) + 1
		check("pocisk z kuli", p.fromId == 1 and p.fromOffset.x == -40 and p.duration == p.travel)
	end
end
local distinct = 0
for id, count in pairs(targets) do distinct = distinct + 1; check("jeden pocisk na potwora", count == 1 and id ~= 20 and id ~= 21) end
check("8 pociskow w 8 najblizszych", bolts == 8 and distinct == 8)
run(450)
check("8 trafien po przelocie", #hits == 8 and hits[1].min == -5 and hits[1].max == -10)
check("efekt 3088 na kazdym trafionym", #effects == 8 and effects[1] == 3088 and effects[8] == 3088)
pzTiles["100:100"] = true
local before = #hits; run(400); before = #hits; run(3000)
check("w PZ nie strzela", #hits == before)
-- od 24.11.2026 strefa ochronna gasi kazda aure i nie pozwala jej wlaczyc
check("PZ gasi aure i oddaje wlasny efekt", not AURAS.isActive(player, "Void Orb Spell") and player.outfit.lookRuneEffect == 12)
check("w PZ nie da sie wlaczyc", onCastSpell(player) == false and player.outfit.lookRuneEffect == 12)
pzTiles["100:100"] = nil
check("poza PZ wlacza sie znowu", onCastSpell(player) == true and player.outfit.lookRuneEffect == 65)
check("zgaszenie", onCastSpell(player) == true)
check("wraca wlasny efekt gracza", player.outfit.lookRuneEffect == 12)
run(500) -- pociski wystrzelone tuz przed zgaszeniem jeszcze doleca
before = #hits; run(5000)
check("po zgaszeniu cisza", #hits == before)

-- Void Gaze (Witch, 1712): ta sama kula, obrazenia w % z punktow drzewka; dwie kule naraz nie gasza sie nawzajem
WITCH = {value = function() return 100 end, cast = function(p) return AURAS.toggle(p, "Void Gaze") end}
local orbCast = onCastSpell
dofile("data/spells/scripts/witch/void_gaze.lua")
local gazeCast = onCastSpell
check("Void Gaze: wlaczenie", gazeCast(player) == true and player.outfit.lookRuneEffect == 65)
before = #hits; run(1450)
check("Void Gaze: salwy po 8 trafien za 100% formuly", #hits > before and (#hits - before) % 8 == 0 and hits[#hits].min == -10 and hits[#hits].max == -20)
check("Void Orb Spell obok", orbCast(player) == true)
check("zgaszenie Void Gaze zostawia kule drugiego czaru", gazeCast(player) == true and player.outfit.lookRuneEffect == 65)
check("zgaszenie obu zdejmuje kule", orbCast(player) == true and player.outfit.lookRuneEffect == 12)
