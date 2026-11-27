-- Pact of Embers (Infernalist, id 2108) - aura za rezerwacje 15% zycia: regeneracja i ogien obok.
-- Logika i liczby: SORCERER.actions[2108] i SORCERER.values[2108] w lib/core/spells_sorcerer.lua.
function onCastSpell(creature, variant)
	return SORCERER.onCast(2108, creature, variant)
end
