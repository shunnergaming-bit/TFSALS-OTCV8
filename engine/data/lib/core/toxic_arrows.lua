-- Deszcz zatrutych strzal: wspolne dzialanie czaru Rain of Toxic Arrows Pathfindera (id 1212,
-- lib/core/spells_ranger.lua) i czaru testowego "toxic arrow test" (spells/scripts/attack/toxic_arrow_test.lua).
-- Prosba usera 24.11.2026, opis: notes/08-czary.md.
--
-- Po wskazaniu kratki celownikiem (obszar SIZE x SIZE) przy postaci staja widmowi lucznicy (efekty
-- 974-977 wg kierunku do obszaru) i strzelaja w gore (979), a na obszar spadaja strzaly (978).
-- Liczba strzal zalezy od poziomu czaru: MIN_ARROWS na 1. poziomie, a na MAX_LEVEL tyle, ile obszar
-- ma kratek, na ktore strzala moze spasc (do 64) - liniowo pomiedzy. Strzaly leca najpierw w potwory
-- w obszarze (po jednej), reszta na losowe wolne kratki.
--
-- Klatki po 100 ms. 974-977: 4x4 kratki, 12 klatek, strzal w 8. klatce. 979: 8x8, strzaly wylatuja
-- w gore od 8. klatki - ten sam moment, wiec oba efekty startuja razem. 978: 8x8, strzala spada
-- z lewej gory, rozblysk w 6. klatce. Efekt wielokratkowy jest rysowany w lewo i w gore od swojej
-- kratki, stad przesuniecia *_ANCHOR (w kratkach), zeby rysunek trafil w postac albo cel.

TOXIC_ARROWS = TOXIC_ARROWS or {}

local SIZE = 8                  -- bok obszaru (i srednica celownika)
-- Parzysty bok nie ma srodkowej kratki: obszar siega LEFT_UP kratek w lewo/gore od wskazanej
-- i SIZE - 1 - LEFT_UP w prawo/dol (dla 8: od -4 do +3).
local LEFT_UP = math.floor(SIZE / 2)
local MIN_ARROWS = 3            -- strzaly na 1. poziomie czaru
local MAX_LEVEL = 10            -- poziom, na ktorym strzaly zapelniaja caly obszar
local ARCHER_EFFECT = {east = 974, north = 975, south = 976, west = 977}
local ARCHERS = 3               -- lucznicy w szeregu: przy postaci i po bokach
local ARCHER_SPACING = 2        -- kratki miedzy lucznikami
local ARCHER_ANCHOR = {x = 1, y = 1}
local LAUNCH_EFFECT = 979
local LAUNCH_ANCHOR = {x = 1, y = 4}
local SHOT_TIME = 700           -- ms od pojawienia sie lucznika do strzalu (8. klatka)
local ARROW_EFFECT = 978
local ARROW_ANCHOR = {x = 1, y = 1}
local FALL_TIME = 500           -- ms od startu efektu 978 do rozblysku na kratce
local INTERVAL = 60             -- ms miedzy kolejnymi strzalami

local function shifted(position, anchor)
	return Position(position.x + anchor.x, position.y + anchor.y, position.z)
end

local function distance(a, b)
	return math.max(math.abs(a.x - b.x), math.abs(a.y - b.y))
end

-- Kratka, na ktora strzala moze spasc: z podloga, bez sciany, poza strefa ochronna i w linii wzroku
-- od wskazanej kratki (strzaly nie spadaja za sciana).
local function legal(center, position)
	local tile = Tile(position)
	return tile and tile:getGround() and not tile:hasProperty(CONST_PROP_BLOCKSOLID)
		and not tile:hasFlag(TILESTATE_PROTECTIONZONE) and center:isSightClear(position) and true or false
end

local function inArea(center, position)
	local dx, dy = position.x - center.x, position.y - center.y
	return position.z == center.z and dx >= -LEFT_UP and dx <= SIZE - 1 - LEFT_UP and dy >= -LEFT_UP and dy <= SIZE - 1 - LEFT_UP
end

-- Plan salwy: lista {position, targetId}. Liczba strzal wg poziomu (MIN_ARROWS .. wszystkie dozwolone
-- kratki obszaru); najpierw po strzale w potwory w obszarze, potem losowe wolne kratki.
local function plan(player, center, level)
	local free, capacity = {}, 0
	for dx = -LEFT_UP, SIZE - 1 - LEFT_UP do
		for dy = -LEFT_UP, SIZE - 1 - LEFT_UP do
			local position = Position(center.x + dx, center.y + dy, center.z)
			if legal(center, position) then
				capacity = capacity + 1
				free[position.x .. ":" .. position.y] = position
			end
		end
	end

	local count = math.min(capacity, MIN_ARROWS + math.floor((capacity - MIN_ARROWS) * (level - 1) / (MAX_LEVEL - 1) + 0.5))
	if capacity < MIN_ARROWS then
		count = capacity
	end
	local arrows = {}
	for _, creature in ipairs(Game.getSpectators(center, false, false, LEFT_UP, LEFT_UP, LEFT_UP, LEFT_UP) or {}) do
		if #arrows >= count then
			break
		end
		if PROFESSION_SPELLS.isEnemy(player, creature) and creature:getHealth() > 0 then
			local position = creature:getPosition()
			local key = position.x .. ":" .. position.y
			if inArea(center, position) and free[key] then
				free[key] = nil
				arrows[#arrows + 1] = {position = Position(position.x, position.y, position.z), targetId = creature:getId()}
			end
		end
	end

	local rest = {}
	for _, position in pairs(free) do
		rest[#rest + 1] = position
	end
	-- kolejnosc pairs() nie jest stala, wiec najpierw porzadek, potem losowanie
	table.sort(rest, function(a, b)
		if a.x ~= b.x then
			return a.x < b.x
		end
		return a.y < b.y
	end)
	while #arrows < count and #rest > 0 do
		arrows[#arrows + 1] = {position = table.remove(rest, math.random(#rest))}
	end
	return arrows
end

-- Trafienie jednej strzaly: obrazenia zadaje funkcja czaru (hit), tu tylko wspolne warunki.
local function strike(playerId, creature, hit)
	local player = Player(playerId)
	if not player or creature:getHealth() <= 0 then
		return
	end
	local tile = Tile(creature:getPosition())
	if tile and tile:hasFlag(TILESTATE_PROTECTIONZONE) then
		return
	end
	hit(player, creature)
end

-- Rozblysk: strzala wycelowana w potwora rani jego (jesli nie odszedl dalej niz kratke od miejsca
-- upadku), strzala w pusta kratke - potwory, ktore w tym czasie na nia weszly.
local function land(playerId, position, targetId, hit)
	local player = Player(playerId)
	if not player then
		return
	end
	if targetId then
		local target = Creature(targetId)
		if target and target:getPosition().z == position.z and distance(target:getPosition(), position) <= 1 then
			strike(playerId, target, hit)
		end
		return
	end
	-- zasieg 1, nie 0: Game.getSpectators z zasiegiem 0 zwraca caly widok (notes/28-czary-profesji.md)
	for _, creature in ipairs(Game.getSpectators(position, false, false, 1, 1, 1, 1) or {}) do
		local where = creature:getPosition()
		if where.z == position.z and distance(where, position) == 0 and PROFESSION_SPELLS.isEnemy(player, creature) then
			strike(playerId, creature, hit)
		end
	end
end

local function arrow(playerId, position, targetId, hit)
	if not Player(playerId) then
		return
	end
	-- strzala w potwora leci tam, gdzie stoi on w chwili startu efektu
	local target = targetId and Creature(targetId)
	if target and target:getPosition().z == position.z then
		local where = target:getPosition()
		position = Position(where.x, where.y, where.z)
	end
	shifted(position, ARROW_ANCHOR):sendMagicEffect(ARROW_EFFECT)
	addEvent(land, FALL_TIME, playerId, position, targetId, hit)
end

-- Szereg lucznikow przy postaci, prostopadle do kierunku strzalu, twarza do obszaru.
local function archers(origin, center)
	local dx, dy = center.x - origin.x, center.y - origin.y
	local direction, sideX, sideY
	if math.abs(dx) >= math.abs(dy) then
		direction, sideX, sideY = dx >= 0 and "east" or "west", 0, 1
	else
		direction, sideX, sideY = dy > 0 and "south" or "north", 1, 0
	end
	for index = 1, ARCHERS do
		local step = (index - (ARCHERS + 1) / 2) * ARCHER_SPACING
		local position = Position(origin.x + math.floor(sideX * step), origin.y + math.floor(sideY * step), origin.z)
		shifted(position, ARCHER_ANCHOR):sendMagicEffect(ARCHER_EFFECT[direction])
		shifted(position, LAUNCH_ANCHOR):sendMagicEffect(LAUNCH_EFFECT)
	end
end

TOXIC_ARROWS.size = SIZE
TOXIC_ARROWS.maxLevel = MAX_LEVEL

-- Salwa na obszar wokol center (kratka z celownika). level 1..MAX_LEVEL, hit(player, creature)
-- zadaje obrazenia jednej strzaly (wolane dla kazdego trafionego potwora, poza strefa ochronna).
-- Zwraca liczbe wystrzelonych strzal.
function TOXIC_ARROWS.fire(caster, center, level, hit)
	level = math.max(1, math.min(MAX_LEVEL, math.floor(level or 1)))
	local playerId = caster:getId()
	center = Position(center.x, center.y, center.z)
	archers(caster:getPosition(), center)
	local arrows = plan(caster, center, level)
	for index, entry in ipairs(arrows) do
		addEvent(arrow, SHOT_TIME + (index - 1) * INTERVAL, playerId, entry.position, entry.targetId, hit)
	end
	return #arrows
end
