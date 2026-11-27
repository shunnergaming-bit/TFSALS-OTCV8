-- Malediction (Occultist, id 1710) - celownik: sfera na 4 s - przyciaga i bije rdzen 3x3, na koniec +3 Doom (dawna Void Sphere).
-- Dzialanie, koszty i sposob rzucania: WITCH.actions[1710], WITCH.casts[1710], liczby: WITCH.values[1710]
-- (lib/core/spells_witch.lua, notes/28-czary-witch.md).
local SPELL_ID = 1710

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WITCH.cast(player, SPELL_ID, variant)
end
