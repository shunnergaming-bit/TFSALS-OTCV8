-- Intervene (Guardian, id 2403) - doskok do rannego sojusznika w 6 kratkach albo oslona.
-- Logika i liczby: TEMPLAR.casts[2403] i TEMPLAR.values[2403] (lib/core/spells_templar.lua).
function onCastSpell(creature, variant)
	return TEMPLAR.cast(creature, variant, 2403)
end
