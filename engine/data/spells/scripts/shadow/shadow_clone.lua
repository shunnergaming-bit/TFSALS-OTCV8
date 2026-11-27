-- Shadow Clone (Trickster, id 1507) - przywolanie klona: bije cel gracza i powtarza jego czary ataku za czesc obrazen.
-- Logika i liczby: SHADOW.handlers[1507] / SHADOW.values[1507] (lib/core/spells_shadow.lua).
function onCastSpell(creature, variant)
	return SHADOW.cast(creature, variant, 1507)
end
