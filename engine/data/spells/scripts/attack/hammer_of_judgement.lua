-- Hammer of Judgement - czar testowy, dostepny dla wszystkich (prosba usera 23.11.2026).
--
-- "hammer of judgement" pokazuje celownik jak przy totemach. Po kliknieciu nad wskazana kratka
-- pojawia sie mlot (efekt 1993), uderza w nia i rani potwory w kwadracie SIZE x SIZE.
--
-- 1993 to 9x9 kratek, 12 klatek x 100 ms: przez 4 klatki mlot materializuje sie w gorze,
-- w 5. spada, w 6. jest blysk uderzenia - stad IMPACT_DELAY. Glowica uderza 2 kratki w lewo
-- i w gore od kratki efektu (duzy efekt jest rysowany w lewo i w gore od swojej kratki) -
-- stad HAMMER_ANCHOR.

local SIZE = 9                  -- bok obszaru razenia w kratkach (i srednica celownika); nieparzysty
local RADIUS = math.floor(SIZE / 2)
local HAMMER_EFFECT = 1993
local HAMMER_ANCHOR = 2
local IMPACT_DELAY = 500        -- ms od pojawienia sie mlota do uderzenia
local DAMAGE_FACTOR = 1.5       -- ulamek wspolnej formuly czarow (lib/core/spell_damage.lua)
local DAMAGE_TYPE = COMBAT_HOLYDAMAGE
local HIDE_HIT_EFFECT = false   -- true = bez domyslnego efektu obrazen holy na potworze

local function impact(playerId, center)
	local player = Player(playerId)
	if not player then
		return
	end
	local minimum, maximum = SPELL_DAMAGE.values(player, "intelligence", "holy")
	minimum = math.min(-1, math.floor(minimum * DAMAGE_FACTOR))
	maximum = math.min(minimum, math.floor(maximum * DAMAGE_FACTOR))

	for _, creature in ipairs(Game.getSpectators(center, false, false, RADIUS, RADIUS, RADIUS, RADIUS) or {}) do
		if PROFESSION_SPELLS.isEnemy(player, creature) and creature:getHealth() > 0 then
			local position = creature:getPosition()
			local tile = Tile(position)
			if position.z == center.z
				and math.max(math.abs(position.x - center.x), math.abs(position.y - center.y)) <= RADIUS
				and not (tile and tile:hasFlag(TILESTATE_PROTECTIONZONE))
				and center:isSightClear(position) then
				doTargetCombat(playerId, creature, DAMAGE_TYPE, minimum, maximum, CONST_ME_NONE, ORIGIN_SPELL,
					false, false, false, HIDE_HIT_EFFECT)
			end
		end
	end
end

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	-- pozycja z celownika jest juz sprawdzona: ta sama podloga, zasieg, linia wzroku, kratka z podloga
	GROUND_FX.requestAim(player, "Hammer of Judgement", SIZE, function(caster, position)
		local tile = caster:getTile()
		if tile and tile:hasFlag(TILESTATE_PROTECTIONZONE) then
			return
		end
		Position(position.x + HAMMER_ANCHOR, position.y + HAMMER_ANCHOR, position.z):sendMagicEffect(HAMMER_EFFECT)
		addEvent(impact, IMPACT_DELAY, caster:getId(), Position(position.x, position.y, position.z))
	end)
	return true
end
