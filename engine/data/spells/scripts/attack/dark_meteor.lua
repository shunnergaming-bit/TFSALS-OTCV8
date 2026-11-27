-- Dark Meteor - czar testowy, dostepny dla wszystkich (prosba usera 23.11.2026).
--
-- "dark meteor" pokazuje celownik jak przy totemach (GROUND_FX.requestAim). Po kliknieciu na
-- wskazana kratke spada meteor (efekt 2485), a potem wybucha (efekt 2484) i rani potwory
-- w kwadracie SIZE x SIZE obrazeniami death - bez domyslnych czarnych chmurek na potworach.
--
-- Oba efekty maja po 14 klatek x 100 ms i sa zrobione do grania RAZEM: 2485 (8x8 kratek) to
-- meteor lecacy 7 klatek z lewego gornego rogu, a 2484 (7x7) ma 7 pustych klatek i dopiero
-- potem wybuch. Ida wiec jednym pakietem, a obrazenia wchodza po IMPACT_DELAY ms.
-- Duzy efekt jest rysowany w lewo i w gore od swojej kratki, stad przesuniecia kotwic.

local SIZE = 8                  -- bok obszaru razenia w kratkach (i srednica celownika)
-- Parzysty bok nie ma srodkowej kratki: obszar siega LEFT_UP kratek w lewo/gore od wskazanej
-- i SIZE - 1 - LEFT_UP w prawo/dol (dla 8: od -4 do +3).
local LEFT_UP = math.floor(SIZE / 2)
local METEOR_EFFECT = 2485
local METEOR_ANCHOR = 1         -- meteor konczy lot kratke w lewo i w gore od kratki efektu
local BLAST_EFFECT = 2484
local BLAST_ANCHOR = 3          -- srodek wybuchu 7x7 lezy 3 kratki w lewo i w gore od kratki efektu
local IMPACT_DELAY = 700        -- ms: klatka, w ktorej meteor dolatuje i zaczyna sie wybuch
local DAMAGE_FACTOR = 1.5       -- ulamek wspolnej formuly czarow (lib/core/spell_damage.lua)
local DAMAGE_TYPE = COMBAT_DEATHDAMAGE

local function impact(playerId, center)
	local player = Player(playerId)
	if not player then
		return
	end
	local minimum, maximum = SPELL_DAMAGE.values(player, "intelligence", "death")
	minimum = math.min(-1, math.floor(minimum * DAMAGE_FACTOR))
	maximum = math.min(minimum, math.floor(maximum * DAMAGE_FACTOR))

	local right = SIZE - 1 - LEFT_UP
	for _, creature in ipairs(Game.getSpectators(center, false, false, LEFT_UP, LEFT_UP, LEFT_UP, LEFT_UP) or {}) do
		if PROFESSION_SPELLS.isEnemy(player, creature) and creature:getHealth() > 0 then
			local position = creature:getPosition()
			local dx, dy = position.x - center.x, position.y - center.y
			local tile = Tile(position)
			if position.z == center.z and dx >= -LEFT_UP and dx <= right and dy >= -LEFT_UP and dy <= right
				and not (tile and tile:hasFlag(TILESTATE_PROTECTIONZONE))
				and center:isSightClear(position) then
				-- ostatni argument (hideHitEffect): bez czarnych chmurek obrazen death na potworze
				doTargetCombat(playerId, creature, DAMAGE_TYPE, minimum, maximum, CONST_ME_NONE, ORIGIN_SPELL,
					false, false, false, true)
			end
		end
	end
end

local function drop(player, center)
	Position(center.x + METEOR_ANCHOR, center.y + METEOR_ANCHOR, center.z):sendMagicEffect(METEOR_EFFECT)
	Position(center.x + BLAST_ANCHOR, center.y + BLAST_ANCHOR, center.z):sendMagicEffect(BLAST_EFFECT)
	addEvent(impact, IMPACT_DELAY, player:getId(), Position(center.x, center.y, center.z))
end

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	-- pozycja z celownika jest juz sprawdzona: ta sama podloga, zasieg, linia wzroku, kratka z podloga
	GROUND_FX.requestAim(player, "Dark Meteor", SIZE, function(caster, position)
		local tile = caster:getTile()
		if tile and tile:hasFlag(TILESTATE_PROTECTIONZONE) then
			return
		end
		drop(caster, position)
	end)
	return true
end
