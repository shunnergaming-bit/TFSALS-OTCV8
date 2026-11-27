-- Elemental Ward (Elementalist, id 1902) - aura za rezerwacje 15% many: reakcje lecza i oddaja mane.
-- Logika i liczby: SORCERER.actions[1902] i SORCERER.values[1902] w lib/core/spells_sorcerer.lua.
function onCastSpell(creature, variant)
	return SORCERER.onCast(1902, creature, variant)
end
