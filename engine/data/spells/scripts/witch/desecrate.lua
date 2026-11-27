-- Desecrate (Necromancer, id 1610) - celownik: totem-nagrobek na 9 s, co 1.5 s pelzacz wybuchajacy przy wrogu.
-- Dzialanie, koszty i sposob rzucania: WITCH.actions[1610], WITCH.casts[1610], liczby: WITCH.values[1610]
-- (lib/core/spells_witch.lua, notes/28-czary-witch.md).
local SPELL_ID = 1610

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WITCH.cast(player, SPELL_ID, variant)
end
