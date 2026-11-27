-- Rocket Bomb Test - czar testowy, dostepny dla wszystkich (prosba usera 24.11.2026).
--
-- "rocket bomb test" pokazuje celownik jak przy totemach (GROUND_FX.requestAim). Po kliknieciu na
-- wskazana kratke spada rakieta (efekt 1873) i wybucha (1874), raniac ogniem potwory w 5x5.
-- Wyglad i przebieg: lib/core/rocket_bomb.lua - te sama rakiete ma czar Rocket Bomb Deadeye'a
-- (id 1009), ktory zajmuje slowa "rocket bomb".

local DAMAGE_FACTOR = 1.5       -- ulamek wspolnej formuly czarow (lib/core/spell_damage.lua)
local DAMAGE_TYPE = COMBAT_FIREDAMAGE
local HIDE_HIT_EFFECT = true    -- bez domyslnego plomyka obrazen fire na potworze - zostaje wybuch

local function hit(player, creature)
	local minimum, maximum = SPELL_DAMAGE.values(player, "intelligence", "fire")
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
	-- pozycja z celownika jest juz sprawdzona: ta sama podloga, zasieg, linia wzroku, kratka z podloga
	GROUND_FX.requestAim(player, "Rocket Bomb", ROCKET_BOMB.size, function(caster, position)
		ROCKET_BOMB.fire(caster, position, hit)
	end)
	return true
end
