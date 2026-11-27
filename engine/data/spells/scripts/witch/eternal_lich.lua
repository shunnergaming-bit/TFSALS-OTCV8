-- Eternal Lich (Lich, id 1812) - ostateczny: dusza zamiast smierci, wiecej zimna i smierci, fala mrozu.
-- Dzialanie, koszty i sposob rzucania: WITCH.actions[1812], WITCH.casts[1812], liczby: WITCH.values[1812]
-- (lib/core/spells_witch.lua, notes/28-czary-witch.md).
local SPELL_ID = 1812

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WITCH.cast(player, SPELL_ID, variant)
end
