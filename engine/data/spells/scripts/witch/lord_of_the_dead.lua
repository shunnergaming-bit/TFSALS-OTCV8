-- Lord of the Dead (Necromancer, id 1612) - ostateczny: wrogowie wstaja jako szkielety, slugi nie wygasaja.
-- Dzialanie, koszty i sposob rzucania: WITCH.actions[1612], WITCH.casts[1612], liczby: WITCH.values[1612]
-- (lib/core/spells_witch.lua, notes/28-czary-witch.md).
local SPELL_ID = 1612

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WITCH.cast(player, SPELL_ID, variant)
end
