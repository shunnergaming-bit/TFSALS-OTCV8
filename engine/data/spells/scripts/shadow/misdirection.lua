-- Misdirection (Trickster, id 1506) - zamiana z iluzja (klik w iluzje do 7 kratek); jej wrogowie bija iluzje; unik na 3 s.
-- Logika i liczby: SHADOW.handlers[1506] / SHADOW.values[1506] (lib/core/spells_shadow.lua).
function onCastSpell(creature, variant)
	return SHADOW.cast(creature, variant, 1506)
end
