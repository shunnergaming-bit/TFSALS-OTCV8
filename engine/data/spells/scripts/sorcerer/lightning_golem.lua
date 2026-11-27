-- Lightning Golem (Elementalist, id 1907) - przywolanie golema blyskawic, buff: cast i ruch.
-- Logika i liczby: SORCERER.actions[1907] i SORCERER.values[1907] w lib/core/spells_sorcerer.lua.
function onCastSpell(creature, variant)
	return SORCERER.onCast(1907, creature, variant)
end
