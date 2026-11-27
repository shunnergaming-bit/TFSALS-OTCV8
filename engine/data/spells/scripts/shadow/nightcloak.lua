-- Nightcloak (Assassin, id 1302) - aura (rezerwacja 15% many): po chwili bez walki Hidden, w Hidden szybciej.
-- Logika i liczby: SHADOW.handlers[1302] / SHADOW.values[1302] (lib/core/spells_shadow.lua).
function onCastSpell(creature, variant)
	return SHADOW.cast(creature, variant, 1302)
end
