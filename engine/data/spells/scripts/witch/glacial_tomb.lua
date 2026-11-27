-- Glacial Tomb (Lich, id 1810) - celownik 5x5: zimno i natychmiastowe zamrozenie, zamrozeni pekaja.
-- Dzialanie, koszty i sposob rzucania: WITCH.actions[1810], WITCH.casts[1810], liczby: WITCH.values[1810]
-- (lib/core/spells_witch.lua, notes/28-czary-witch.md).
local SPELL_ID = 1810

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WITCH.cast(player, SPELL_ID, variant)
end
