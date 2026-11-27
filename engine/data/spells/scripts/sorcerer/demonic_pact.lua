-- Demonic Pact (Infernalist, id 2107) - pakt 15 s: czary bez kosztu, potem dlug.
-- Logika i liczby: SORCERER.actions[2107] i SORCERER.values[2107] w lib/core/spells_sorcerer.lua.
function onCastSpell(creature, variant)
	return SORCERER.onCast(2107, creature, variant)
end
