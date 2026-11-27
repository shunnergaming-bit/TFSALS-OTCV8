-- Verdict (Inquisitor, id 2204) - fala 3 kratki przed postacia, odpala trafiony wyrok z premia (0.4 s).
-- Logika i liczby: TEMPLAR.casts[2204] i TEMPLAR.values[2204] (lib/core/spells_templar.lua).
function onCastSpell(creature, variant)
	return TEMPLAR.cast(creature, variant, 2204)
end
