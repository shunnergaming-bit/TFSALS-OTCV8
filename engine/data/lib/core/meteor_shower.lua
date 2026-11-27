-- Deszcz meteorow: wspolne dzialanie czaru Meteor Shower Infernalisty (id 2109,
-- lib/core/spells_sorcerer.lua) i czaru testowego "meteor shower test"
-- (spells/scripts/attack/meteor_shower.lua). Prosby usera 23 i 24.11.2026, opis: notes/08-czary.md.
--
-- W kwadracie SIZE x SIZE wokol wskazanej kratki spada po kolei METEORS meteorow (efekt 2289) na
-- losowe kratki; kazdy wybucha (efekt 2290) i rani wrogow w kwadracie 3x3 wokol miejsca upadku.
--
-- 2289 to 8x8 kratek, 7 klatek x 100 ms: meteor leci z lewego gornego rogu i konczy na kratce
-- efektu, wiec idzie wprost na kratke upadku. 2290 (4x4, 10 klatek) ma srodek kratke w lewo
-- i w gore od swojej kratki - stad BLAST_ANCHOR.

METEOR_SHOWER = METEOR_SHOWER or {}

local SIZE = 10                 -- bok obszaru, w ktorym spadaja meteory (i srednica celownika)
-- Parzysty bok nie ma srodkowej kratki: obszar siega LEFT_UP kratek w lewo/gore od wskazanej
-- i SIZE - 1 - LEFT_UP w prawo/dol (dla 10: od -5 do +4).
local LEFT_UP = math.floor(SIZE / 2)
local METEORS = 8               -- ile meteorow w jednym rzuceniu
local INTERVAL = 200            -- ms miedzy kolejnymi meteorami
local METEOR_EFFECT = 2289
local FALL_TIME = 700           -- ms lotu meteoru (7 klatek)
local BLAST_EFFECT = 2290
local BLAST_ANCHOR = 1
local BLAST_RADIUS = 1          -- wybuch 3x3
local PICK_TRIES = 12           -- proby wylosowania kratki, na ktora meteor moze spasc

METEOR_SHOWER.size = SIZE
METEOR_SHOWER.meteors = METEORS

-- Losowa kratka obszaru, na ktora meteor moze spasc: z podloga, bez sciany, poza strefa ochronna
-- i w linii wzroku od wskazanej kratki (meteory nie spadaja za sciana). nil, gdy sie nie udalo.
local function pickTile(center)
	local right = SIZE - 1 - LEFT_UP
	for _ = 1, PICK_TRIES do
		local position = Position(center.x + math.random(-LEFT_UP, right), center.y + math.random(-LEFT_UP, right), center.z)
		local tile = Tile(position)
		if tile and tile:getGround() and not tile:hasProperty(CONST_PROP_BLOCKSOLID)
			and not tile:hasFlag(TILESTATE_PROTECTIONZONE) and center:isSightClear(position) then
			return position
		end
	end
	return nil
end

local function blast(playerId, position, hit)
	Position(position.x + BLAST_ANCHOR, position.y + BLAST_ANCHOR, position.z):sendMagicEffect(BLAST_EFFECT)
	local player = Player(playerId)
	if not player then
		return
	end
	-- zasieg 0 w getSpectators oznacza caly widok, wiec bierzemy BLAST_RADIUS i filtrujemy dokladnie
	for _, creature in ipairs(Game.getSpectators(position, false, false, BLAST_RADIUS, BLAST_RADIUS, BLAST_RADIUS, BLAST_RADIUS) or {}) do
		if PROFESSION_SPELLS.isEnemy(player, creature) and creature:getHealth() > 0 then
			local where = creature:getPosition()
			local tile = Tile(where)
			if where.z == position.z
				and math.max(math.abs(where.x - position.x), math.abs(where.y - position.y)) <= BLAST_RADIUS
				and not (tile and tile:hasFlag(TILESTATE_PROTECTIONZONE))
				and position:isSightClear(where) then
				hit(player, creature)
			end
		end
	end
end

-- Jeden meteor: kratke losujemy dopiero w chwili startu, zeby deszcz nie byl znany z gory.
local function meteor(playerId, center, hit)
	if not Player(playerId) then
		return
	end
	local position = pickTile(center)
	if not position then
		return
	end
	position:sendMagicEffect(METEOR_EFFECT)
	addEvent(blast, FALL_TIME, playerId, position, hit)
end

-- Deszcz na obszar wokol center. hit(caster, creature) zadaje obrazenia jednemu wrogowi w wybuchu
-- (wolany raz na wroga na meteor). Zwraca false, gdy rzucajacy stoi w strefie ochronnej.
function METEOR_SHOWER.fire(caster, center, hit)
	local tile = caster:getTile()
	if tile and tile:hasFlag(TILESTATE_PROTECTIONZONE) then
		return false
	end
	local playerId = caster:getId()
	center = Position(center.x, center.y, center.z)
	meteor(playerId, center, hit)
	for index = 1, METEORS - 1 do
		addEvent(meteor, index * INTERVAL, playerId, center, hit)
	end
	return true
end
