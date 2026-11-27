-- Bone Spear (Necromancer, id 1605) - linia 6 kratek w strone celu (albo przed siebie), trafieni gubia kupki kosci.
-- Dzialanie, koszty i sposob rzucania: WITCH.actions[1605], WITCH.casts[1605], liczby: WITCH.values[1605]
-- (lib/core/spells_witch.lua, notes/28-czary-witch.md).
local SPELL_ID = 1605

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WITCH.cast(player, SPELL_ID, variant)
end
