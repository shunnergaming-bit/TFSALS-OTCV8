-- Nature's Ward (Warden, id 1108) - aura za rezerwacje 20% many na gracza i towarzysza.
-- Logika i liczby: RANGER.casts[1108], RANGER.values[1108] (lib/core/spells_ranger.lua, notes/28-czary-ranger.md).
function onCastSpell(creature, variant)
	return RANGER.castSpell(1108, creature, variant)
end
