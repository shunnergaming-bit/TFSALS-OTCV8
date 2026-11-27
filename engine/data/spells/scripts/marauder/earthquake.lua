-- Earthquake (Juggernaut, id 107) - celownik 5x5 (jak sztandary): X% obrazen broni, po 1.5 s
-- wstrzas wtorny Y% (+10% za ladunek Endurance w chwili wstrzasu). Mana i cooldown schodza po
-- wskazaniu kratki (MARAUDER.aimed[107]), ladowanie 0.8 s.
local SPELL_ID = 107

local function strike(playerId, center, key)
	local player = Player(playerId)
	if not player then
		return
	end
	local minimum, maximum = MARAUDER.damageOf(player, SPELL_ID, key, "physical")
	if key == "aftershock" then
		local bonus = 1 + MARAUDER.enduranceOf(player) * MARAUDER.earthquake.aftershockPerCharge / 100
		minimum, maximum = math.floor(minimum * bonus), math.floor(maximum * bonus)
	end
	MARAUDER.hitTiles(player, MARAUDER.square(center, MARAUDER.aimed[SPELL_ID].size), COMBAT_PHYSICALDAMAGE,
		minimum, maximum, key == "aftershock" and CONST_ME_BIGCLOUDS or CONST_ME_GROUNDSHAKER)
end

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return MARAUDER.aimCast(player, SPELL_ID, function(caster, position)
		strike(caster:getId(), position, "damage")
		addEvent(strike, MARAUDER.earthquake.aftershockDelayMs, caster:getId(), position, "aftershock")
	end)
end
