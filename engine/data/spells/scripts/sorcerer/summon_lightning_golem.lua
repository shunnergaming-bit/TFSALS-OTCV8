-- Summon Lightning Golem (Stormweaver, id 2011) - golem blyskawic bijacy fala w strone celu.
-- Logika i liczby: SORCERER.actions[2011], SORCERER.values[2011] i SORCERER.stormGolem w lib/core/spells_sorcerer.lua.
function onCastSpell(creature, variant)
	return SORCERER.onCast(2011, creature, variant)
end
