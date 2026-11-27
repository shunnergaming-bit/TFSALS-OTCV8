-- Dark Totem Test - czar testowy, dostepny dla wszystkich (prosba usera 24.11.2026).
--
-- "dark totem test" pokazuje celownik jak przy totemach profesji; na wskazanej kratce wstaje totem
-- (efekt 2551), stoi 15 s, co sekunde bije najblizszego wroga i chowa sie (efekt 2550).
-- Wyglad i przebieg: lib/core/dark_totem.lua - ten sam totem ma czar Dark Totem Occultisty
-- (id 1706), ktory zajmuje slowa "dark totem".

local KIND = "dark_totem"
local DAMAGE_FACTOR = 0.6       -- ulamek wspolnej formuly czarow (lib/core/spell_damage.lua), na atak

DARK_TOTEM.define(KIND, function(owner)
	local minimum, maximum = SPELL_DAMAGE.values(owner, "intelligence", "death")
	return math.floor(minimum * DAMAGE_FACTOR), math.floor(maximum * DAMAGE_FACTOR)
end)

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	-- pozycja z celownika jest juz sprawdzona: ta sama podloga, zasieg, linia wzroku, kratka z podloga
	GROUND_FX.requestAim(player, "Dark Totem", 1, function(caster, position)
		if not DARK_TOTEM.raise(caster, KIND, position) then
			caster:sendCancelMessage(DARK_TOTEM.cannotPlace)
		end
	end)
	return true
end
