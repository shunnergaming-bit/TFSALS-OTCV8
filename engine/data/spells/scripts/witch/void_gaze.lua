-- Void Gaze (Occultist, id 1712) - ostateczny. Od 24.11.2026 (prosba usera) wyglada i dziala jak
-- Void Orb Spell: czar przelaczany, kula Pustki nad glowa strzela pociskami w potwory w zasiegu
-- (lib/core/void_orb.lua). Obrazenia pocisku rosna z punktami: WITCH.values[1712].damage.
-- Koszty i sposob rzucania: WITCH.casts[1712], przelaczanie: WITCH.actions[1712]
-- (lib/core/spells_witch.lua, notes/28-czary-witch.md).
local SPELL_ID = 1712

VOID_ORB.register({
	name = "Void Gaze",
	percent = function(player)
		return WITCH.value(player, SPELL_ID, "damage")
	end,
	messageOn = "A void orb opens above you.",
	messageOff = "The void orb collapses.",
})

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WITCH.cast(player, SPELL_ID, variant)
end
