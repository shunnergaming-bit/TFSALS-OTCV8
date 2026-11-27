-- Tornado - czar testowy, dostepny dla wszystkich (prosba usera 24.11.2026: "969 - zrob odwrotny
-- efekt z tego jako tornado, ktore leci w target i zamiast sie zwezac rozszerza sie, az na koncu
-- razi wszystkich w polu razenia; 968 (efekt) na celu").
--
-- "tornado" na zaznaczonym celu: z postaci leci wir (efekt czastek "tornado_grow" - klatki efektu
-- 969 puszczone od tylu, wiec zamiast sie zwezac rozwija sie do 5x5 kratek) i po TRAVEL ms dociera
-- do celu. Wtedy wir znika (efekt 1014), na celu gra efekt 968, a wszystkie potwory w kwadracie 5x5 wokol niego obrywaja.
-- Zwykly efekt z Tibia.dat stoi na kratce, dlatego lot robi silnik czastek (opcode 70), jak
-- w Void Orb Spell. TRAVEL musi zgadzac sie z zyciem czastki w effects.lua klienta (lifeMin/lifeMax).

local TRAVEL = 1000             -- ms lotu wiru = dlugosc animacji (14 klatek)
local RADIUS = 2                -- pole razenia 5x5 wokol celu = pelny rozmiar wiru
local HIT_EFFECT = 968          -- 5x5 kratek, rysowany w lewo i w gore od swojej kratki
local HIT_ANCHOR = 2            -- przesuniecie, zeby srodek efektu wypadl na celu
local VANISH_EFFECT = 1014      -- znikniecie wiru (wybor usera): 3x3 kratki, gra na celu razem z 968
local VANISH_ANCHOR = 1
local DAMAGE_FACTOR = 1.0       -- ulamek wspolnej formuly czarow (lib/core/spell_damage.lua)
local DAMAGE_TYPE = COMBAT_ENERGYDAMAGE
local DAMAGE_ELEMENT = "energy"
local HIDE_HIT_EFFECT = true    -- bez domyslnego efektu obrazen energy - zostaje 968
-- Srodek sprite'a stwora wzgledem srodka kratki, w pikselach mapy (jak w lib/core/void_orb.lua).
local SPRITE_OFFSET = {x = -8, y = -8}

local function burst(playerId, targetId, fallback)
	local player = Player(playerId)
	if not player then
		return
	end
	-- wir konczy tam, gdzie cel stoi teraz; gdy cel zniknal w locie - w ostatnim znanym miejscu
	local target = Creature(targetId)
	local center = fallback
	if target then
		local where = target:getPosition()
		if where.z == fallback.z then
			center = Position(where.x, where.y, where.z)
		end
	end
	Position(center.x + VANISH_ANCHOR, center.y + VANISH_ANCHOR, center.z):sendMagicEffect(VANISH_EFFECT)
	Position(center.x + HIT_ANCHOR, center.y + HIT_ANCHOR, center.z):sendMagicEffect(HIT_EFFECT)

	local minimum, maximum = SPELL_DAMAGE.values(player, "intelligence", DAMAGE_ELEMENT)
	minimum = math.min(-1, math.floor(minimum * DAMAGE_FACTOR))
	maximum = math.min(minimum, math.floor(maximum * DAMAGE_FACTOR))
	for _, creature in ipairs(Game.getSpectators(center, false, false, RADIUS, RADIUS, RADIUS, RADIUS) or {}) do
		if PROFESSION_SPELLS.isEnemy(player, creature) and creature:getHealth() > 0 then
			local where = creature:getPosition()
			local tile = Tile(where)
			if where.z == center.z
				and math.max(math.abs(where.x - center.x), math.abs(where.y - center.y)) <= RADIUS
				and not (tile and tile:hasFlag(TILESTATE_PROTECTIONZONE))
				and center:isSightClear(where) then
				doTargetCombat(playerId, creature, DAMAGE_TYPE, minimum, maximum, CONST_ME_NONE, ORIGIN_SPELL,
					false, false, false, HIDE_HIT_EFFECT)
			end
		end
	end
end

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	local target = Creature(variant:getNumber())
	if not player or not target then
		return false
	end
	local origin, where = player:getPosition(), target:getPosition()
	PARTICLES.playPath(origin, where, TRAVEL, "tornado_grow", {
		fromCreature = player, fromOffset = SPRITE_OFFSET,
		toCreature = target, toOffset = SPRITE_OFFSET,
	})
	addEvent(burst, TRAVEL, player:getId(), target:getId(), Position(where.x, where.y, where.z))
	return true
end
