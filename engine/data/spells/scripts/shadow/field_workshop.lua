-- Field Workshop (Saboteur, id 1411) - totem (wspolny TOTEMS): odbudowuje zuzyte pulapki, +1 do limitow, oslona, wybuch na koniec.
-- Logika i liczby: SHADOW.handlers[1411] / SHADOW.values[1411] (lib/core/spells_shadow.lua).
function onCastSpell(creature, variant)
	return SHADOW.cast(creature, variant, 1411)
end
