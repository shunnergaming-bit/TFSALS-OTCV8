-- Silent Death (Assassin, id 1312) - czar ostateczny: Hidden, ktorego nic nie ujawnia, kazdy atak Sneak Attack, +obrazenia, zabicia przedluzaja.
-- Logika i liczby: SHADOW.handlers[1312] / SHADOW.values[1312] (lib/core/spells_shadow.lua).
function onCastSpell(creature, variant)
	return SHADOW.cast(creature, variant, 1312)
end
