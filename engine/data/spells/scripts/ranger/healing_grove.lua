-- Healing Grove (Warden, id 1105) - celownik do 5 kratek: totem-sadzonka, ktora leczy i oplata.
-- Logika i liczby: RANGER.casts[1105], RANGER.values[1105] (lib/core/spells_ranger.lua, notes/28-czary-ranger.md).
function onCastSpell(creature, variant)
	return RANGER.castSpell(1105, creature, variant)
end
