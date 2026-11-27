-- Thunderhead (Stormweaver, id 2004) - aura za rezerwacje 20% many: stale chmury burzowe.
-- Logika i liczby: SORCERER.actions[2004] i SORCERER.values[2004] w lib/core/spells_sorcerer.lua.
function onCastSpell(creature, variant)
	return SORCERER.onCast(2004, creature, variant)
end
