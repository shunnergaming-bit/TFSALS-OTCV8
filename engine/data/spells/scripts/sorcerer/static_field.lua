-- Static Field (Stormweaver, id 2002) - buff ruchu, chodzenie laduje Static.
-- Logika i liczby: SORCERER.actions[2002] i SORCERER.values[2002] w lib/core/spells_sorcerer.lua.
function onCastSpell(creature, variant)
	return SORCERER.onCast(2002, creature, variant)
end
