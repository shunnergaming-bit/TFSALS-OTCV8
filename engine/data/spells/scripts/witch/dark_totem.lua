-- Dark Totem (Occultist, id 1706) - celownik: totem wstaje, 15 s bije wrogow, chowa sie (dawniej Despair).
-- Dzialanie, koszty i sposob rzucania: WITCH.actions[1706], WITCH.casts[1706], liczby: WITCH.values[1706]
-- (lib/core/spells_witch.lua, notes/28-czary-witch.md).
local SPELL_ID = 1706

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WITCH.cast(player, SPELL_ID, variant)
end
