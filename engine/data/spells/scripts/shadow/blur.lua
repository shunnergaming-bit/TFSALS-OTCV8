-- Blur (Trickster, id 1505) - buff 10 s: unik; kazdy unik zostawia powidok (najwyzej 2).
-- Logika i liczby: SHADOW.handlers[1505] / SHADOW.values[1505] (lib/core/spells_shadow.lua).
function onCastSpell(creature, variant)
	return SHADOW.cast(creature, variant, 1505)
end
