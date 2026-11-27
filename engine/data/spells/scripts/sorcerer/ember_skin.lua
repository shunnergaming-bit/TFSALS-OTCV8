-- Ember Skin (Infernalist, id 2102) - buff: odpornosc na ogien i zwrot zaplaconego zycia.
-- Logika i liczby: SORCERER.actions[2102] i SORCERER.values[2102] w lib/core/spells_sorcerer.lua.
function onCastSpell(creature, variant)
	return SORCERER.onCast(2102, creature, variant)
end
