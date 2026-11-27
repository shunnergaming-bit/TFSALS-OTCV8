-- Entangle (Warden, id 1103) - celownik 3x3: pnacza - obrazenia i oplatanie.
-- Logika i liczby: RANGER.casts[1103], RANGER.values[1103] (lib/core/spells_ranger.lua, notes/28-czary-ranger.md).
function onCastSpell(creature, variant)
	return RANGER.castSpell(1103, creature, variant)
end
