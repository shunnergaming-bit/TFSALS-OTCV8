-- Void Sphere (Occultist, id 1707) - celownik: jeden wybuch 3x3 (death), efekt 3090.
-- Dzialanie, koszty i sposob rzucania: WITCH.actions[1707], WITCH.casts[1707], liczby: WITCH.values[1707]
-- (lib/core/spells_witch.lua, notes/28-czary-witch.md).
local SPELL_ID = 1707

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WITCH.cast(player, SPELL_ID, variant)
end
