-- Toxic Arrow - czar testowy, dostepny dla wszystkich (prosba usera 24.11.2026). Slowa
-- "toxic arrow test", bo "toxic arrow" ma czar profesji Ranger (id 1201).
--
-- Celownik 8x8, lucznicy i deszcz zatrutych strzal - cale dzialanie: lib/core/toxic_arrows.lua
-- (wspolne z Rain of Toxic Arrows Pathfindera, id 1212). Tu tylko poziom i obrazenia czaru testowego.
--
-- Poziom czaru: liczba po slowach (toxic arrow test "7), inaczej punkty w Rain of Toxic Arrows
-- drzewka Rangera (1212), inaczej 1.

local TREE_SPELL = 1212         -- czar drzewka, z ktorego bierze sie poziom
local DAMAGE_FACTOR = 1.0       -- ulamek wspolnej formuly czarow (lib/core/spell_damage.lua), na strzale
local DAMAGE_TYPE = COMBAT_EARTHDAMAGE
local HIDE_HIT_EFFECT = false   -- true = bez domyslnego efektu obrazen earth na potworze

local function levelOf(player, variant)
	local level = variant and variant.getString and tonumber(variant:getString())
	if not level and RANGER and RANGER.points then
		level = RANGER.points(player, TREE_SPELL)
	end
	return math.max(1, math.min(TOXIC_ARROWS.maxLevel, math.floor(level or 1)))
end

local function hit(player, creature)
	local minimum, maximum = SPELL_DAMAGE.values(player, "intelligence", "earth")
	minimum = math.min(-1, math.floor(minimum * DAMAGE_FACTOR))
	maximum = math.min(minimum, math.floor(maximum * DAMAGE_FACTOR))
	doTargetCombat(player:getId(), creature, DAMAGE_TYPE, minimum, maximum, CONST_ME_NONE, ORIGIN_SPELL,
		false, false, false, HIDE_HIT_EFFECT)
end

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	local level = levelOf(player, variant)
	-- pozycja z celownika jest juz sprawdzona: ta sama podloga, zasieg, linia wzroku, kratka z podloga
	GROUND_FX.requestAim(player, "Toxic Arrow", TOXIC_ARROWS.size, function(caster, position)
		local tile = caster:getTile()
		if tile and tile:hasFlag(TILESTATE_PROTECTIONZONE) then
			return
		end
		TOXIC_ARROWS.fire(caster, position, level, hit)
	end)
	return true
end
