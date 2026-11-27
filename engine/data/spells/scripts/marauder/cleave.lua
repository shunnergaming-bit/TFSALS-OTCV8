-- Cleave (Berserker, id 304) - szeroki zamach w luku 3 kratek przed postacia: X% obrazen broni,
-- Y% szansy na krwawienie (Bleeding: 50% trafienia w 5 s).
local SPELL_ID = 304

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	local minimum, maximum = MARAUDER.damage(player, SPELL_ID, "physical")
	local hit = MARAUDER.hitTiles(player, MARAUDER.arc(player), COMBAT_PHYSICALDAMAGE, minimum, maximum, CONST_ME_HITAREA)
	local chance = MARAUDER.value(player, SPELL_ID, "bleed")
	for _, enemy in ipairs(hit) do
		if math.random(100) <= chance then
			MARAUDER.bleed(player, enemy, MARAUDER.averageHit(minimum, maximum))
		end
	end
	return true
end
