-- Backstab (Assassin, id 1301) - cios z 3 kratek: obrazenia z broni i Dexterity, premia do krytyka, gdy cel nie atakuje gracza; z Hidden Sneak Attack.
-- Logika i liczby: SHADOW.handlers[1301] / SHADOW.values[1301] (lib/core/spells_shadow.lua).
function onCastSpell(creature, variant)
	return SHADOW.cast(creature, variant, 1301)
end
