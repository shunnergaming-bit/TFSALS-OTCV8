-- Wrath of the Titan (Titan, id 412) - ostateczny buff: +2 Masy, ciosy wrecz odrzucaja, Kregle bez limitu.
-- Logika i liczby: WARRIOR w lib/core/spells_warrior.lua (WARRIOR.values[412]), notes/28-czary-warrior.md.
function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return WARRIOR.wrath(player)
end
