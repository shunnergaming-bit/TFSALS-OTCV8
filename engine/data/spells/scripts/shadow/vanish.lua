-- Vanish (Assassin, id 1305) - Hidden od razu, takze w walce; zdejmuje paraliz; przez 1.5 s obrazenia nie ujawniaja; CD z punktow.
-- Logika i liczby: SHADOW.handlers[1305] / SHADOW.values[1305] (lib/core/spells_shadow.lua).
function onCastSpell(creature, variant)
	return SHADOW.cast(creature, variant, 1305)
end
