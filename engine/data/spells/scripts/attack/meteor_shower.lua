-- Meteor Shower Test - czar testowy, dostepny dla wszystkich (prosba usera 23.11.2026).
--
-- "meteor shower test" pokazuje celownik jak przy totemach. Po kliknieciu w kwadracie 10x10 wokol
-- wskazanej kratki spada 8 meteorow (efekt 2289), kazdy wybucha (2290) i rani ogniem potwory w 3x3.
-- Wyglad i przebieg: lib/core/meteor_shower.lua - ten sam deszcz ma czar Meteor Shower Infernalisty
-- (id 2109), ktory od 24.11.2026 zajmuje slowa "meteor shower".

local DAMAGE_FACTOR = 1.0       -- ulamek wspolnej formuly czarow (lib/core/spell_damage.lua), na meteor
local DAMAGE_TYPE = COMBAT_FIREDAMAGE
local HIDE_HIT_EFFECT = false   -- true = bez domyslnego plomyka obrazen fire na potworze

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
	GROUND_FX.requestAim(player, "Meteor Shower", METEOR_SHOWER.size, function(caster, position)
		METEOR_SHOWER.fire(caster, position, hit)
	end)
	return true
end
