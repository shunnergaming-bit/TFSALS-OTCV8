-- Flame Golem (Elementalist, id 1903) - przywolanie golema ognia, buff: obrazenia czarow.
-- Logika i liczby: SORCERER.actions[1903] i SORCERER.values[1903] w lib/core/spells_sorcerer.lua.
function onCastSpell(creature, variant)
	return SORCERER.onCast(1903, creature, variant)
end
