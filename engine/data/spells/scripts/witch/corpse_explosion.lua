-- Corpse Explosion (Necromancer, id 1603) - celownik: najblizsze zwloki wybuchaja (3x3), bron + czesc zycia zmarlego.
-- Dzialanie, koszty i sposob rzucania: WITCH.actions[1603], WITCH.casts[1603], liczby: WITCH.values[1603]
-- (lib/core/spells_witch.lua, notes/28-czary-witch.md).
local SPELL_ID = 1603

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WITCH.cast(player, SPELL_ID, variant)
end
