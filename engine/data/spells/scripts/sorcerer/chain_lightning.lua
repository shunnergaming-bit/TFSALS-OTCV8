-- Chain Lightning (Stormweaver, id 2003) - blyskawica lancuchowa.
-- Logika i liczby: SORCERER.actions[2003] i SORCERER.values[2003] w lib/core/spells_sorcerer.lua.
function onCastSpell(creature, variant)
	return SORCERER.onCast(2003, creature, variant)
end
