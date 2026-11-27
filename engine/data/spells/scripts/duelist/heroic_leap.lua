-- Heroic Leap (Champion, id 907) - skok na kratke z celownika, ladowanie 3x3 z prowokacja; mana i cooldown przy skoku.
-- Dzialanie: DUELIST.casts[907], liczby: DUELIST.values[907] (lib/core/spells_duelist.lua).

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player or not DUELIST then
		return false
	end
	return DUELIST.cast(player, 907, variant)
end
