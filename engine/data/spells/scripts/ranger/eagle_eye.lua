-- Eagle Eye (Deadeye, id 1005) - aura za rezerwacje 15% many: mniej obrazen, gdy nikt nie stoi blisko.
-- Logika i liczby: RANGER.casts[1005], RANGER.values[1005] (lib/core/spells_ranger.lua, notes/28-czary-ranger.md).
function onCastSpell(creature, variant)
	return RANGER.castSpell(1005, creature, variant)
end
