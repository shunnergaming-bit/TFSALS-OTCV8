-- Arena Stance (Gladiator, id 805) - aura za rezerwacje 25% many: blok, blok czarow z polowa szansy, -10% ruchu.
-- Dzialanie: DUELIST.casts[805], liczby: DUELIST.values[805] (lib/core/spells_duelist.lua).
if DUELIST and AURAS then
	AURAS.register(DUELIST.auras["Arena Stance"])
end

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player or not DUELIST then
		return false
	end
	return DUELIST.cast(player, 805, variant)
end
