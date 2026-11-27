-- Tempest (Stormweaver, id 2010) - celownik: wszystkie chmury w 3x3.
-- Logika i liczby: SORCERER.actions[2010] i SORCERER.values[2010] w lib/core/spells_sorcerer.lua.
function onCastSpell(creature, variant)
	return SORCERER.onCast(2010, creature, variant)
end
