-- Stone Golem (Elementalist, id 1905) - przywolanie golema z kamienia, buff: armour i zycie.
-- Logika i liczby: SORCERER.actions[1905] i SORCERER.values[1905] w lib/core/spells_sorcerer.lua.
function onCastSpell(creature, variant)
	return SORCERER.onCast(1905, creature, variant)
end
