-- Mana Shield (Hierophant, id 2302) - aura na siebie: czesc obrazen z many.
-- Logika i liczby: TEMPLAR.casts[2302] i TEMPLAR.values[2302] (lib/core/spells_templar.lua).
function onCastSpell(creature, variant)
	return TEMPLAR.cast(creature, variant, 2302)
end
