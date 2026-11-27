-- Rakieta z nieba: wspolne dzialanie czaru Rocket Bomb Deadeye'a (id 1009, lib/core/spells_ranger.lua)
-- i czaru testowego "rocket bomb test" (spells/scripts/attack/rocket_bomb.lua).
-- Prosby usera 24.11.2026 ("1873 to id pocisku, ktory ma leciec z gory, a efekt koncowy (boom) ma
-- byc 1874"; potem: Snipe -> Rocket Bomb), opis: notes/08-czary.md.
--
-- Na wskazana kratke spada z gory rakieta (efekt 1873) i wybucha (efekt 1874), raniac wrogow
-- w kwadracie SIZE x SIZE wokol miejsca upadku.
--
-- Klatki po 100 ms. 1873 (8x8 kratek, 7 klatek): rakieta leci z lewego gornego rogu i po 2 klatkach
-- uderza mniej wiecej w srodek rysunku, dalej zostaje sam dym. 1874 (7x7, 9 klatek) ma 2 puste
-- klatki i dopiero potem wybuch - efekty sa zrobione do grania RAZEM, wiec ida jednym pakietem,
-- a obrazenia wchodza po IMPACT_DELAY ms. Duzy efekt jest rysowany w lewo i w gore od swojej
-- kratki, stad przesuniecia kotwic.

ROCKET_BOMB = ROCKET_BOMB or {}

local SIZE = 5                  -- bok obszaru razenia w kratkach (i srednica celownika) = pierscien wybuchu
local RADIUS = math.floor(SIZE / 2)
local ROCKET_EFFECT = 1873
local ROCKET_ANCHOR = 3         -- rakieta uderza 3 kratki w lewo i w gore od kratki efektu
local BLAST_EFFECT = 1874
local BLAST_ANCHOR = 3          -- srodek wybuchu 7x7 lezy 3 kratki w lewo i w gore od kratki efektu
local IMPACT_DELAY = 200        -- ms: klatka, w ktorej rakieta uderza i zaczyna sie wybuch

ROCKET_BOMB.size = SIZE

local function impact(playerId, center, hit)
	local player = Player(playerId)
	if not player then
		return
	end
	for _, creature in ipairs(Game.getSpectators(center, false, false, RADIUS, RADIUS, RADIUS, RADIUS) or {}) do
		if PROFESSION_SPELLS.isEnemy(player, creature) and creature:getHealth() > 0 then
			local position = creature:getPosition()
			local tile = Tile(position)
			if position.z == center.z
				and math.max(math.abs(position.x - center.x), math.abs(position.y - center.y)) <= RADIUS
				and not (tile and tile:hasFlag(TILESTATE_PROTECTIONZONE))
				and center:isSightClear(position) then
				hit(player, creature)
			end
		end
	end
end

-- Rakieta na kratke center. hit(caster, creature) zadaje obrazenia jednemu wrogowi w wybuchu.
-- Zwraca false, gdy rzucajacy stoi w strefie ochronnej.
function ROCKET_BOMB.fire(caster, center, hit)
	local tile = caster:getTile()
	if tile and tile:hasFlag(TILESTATE_PROTECTIONZONE) then
		return false
	end
	Position(center.x + ROCKET_ANCHOR, center.y + ROCKET_ANCHOR, center.z):sendMagicEffect(ROCKET_EFFECT)
	Position(center.x + BLAST_ANCHOR, center.y + BLAST_ANCHOR, center.z):sendMagicEffect(BLAST_EFFECT)
	addEvent(impact, IMPACT_DELAY, caster:getId(), Position(center.x, center.y, center.z), hit)
	return true
end
