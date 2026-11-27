-- Undefeated (Gladiator, id 812) - ostateczny buff: blok kazdego ciosu wrecz i z dystansu, riposta po kazdym bloku.
-- Dzialanie: DUELIST.casts[812], liczby: DUELIST.values[812] (lib/core/spells_duelist.lua).

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player or not DUELIST then
		return false
	end
	return DUELIST.cast(player, 812, variant)
end
