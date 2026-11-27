-- Feint (Trickster, id 1501) - cios i powidok obok gracza, ktory przyciaga cel na chwile.
-- Logika i liczby: SHADOW.handlers[1501] / SHADOW.values[1501] (lib/core/spells_shadow.lua).
function onCastSpell(creature, variant)
	return SHADOW.cast(creature, variant, 1501)
end
