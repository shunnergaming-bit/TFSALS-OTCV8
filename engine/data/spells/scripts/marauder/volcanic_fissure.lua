-- Volcanic Fissure (Chieftain, id 210) - szczelina 6 kratek przed postacia: X% obrazen broni jako
-- ogien, ziemia plonie 4 s (Y% na sekunde, tick w MARAUDER), a trafienie wroga stojacego na
-- szczelinie wywoluje erupcje Z% (MARAUDER.onDealDamage). Ladowanie 0.6 s.
local SPELL_ID = 210
local CAST = {spell = "Volcanic Fissure", time = 600}

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return CASTING.start(player, CAST, variant, function(caster)
		local tiles = MARAUDER.line(caster, MARAUDER.fissure.length)
		if #tiles == 0 then
			return false
		end
		local minimum, maximum = MARAUDER.damage(caster, SPELL_ID, "fire")
		MARAUDER.hitTiles(caster, tiles, COMBAT_FIREDAMAGE, minimum, maximum, CONST_ME_FIREAREA)
		local gMin, gMax = MARAUDER.damageOf(caster, SPELL_ID, "ground", "fire")
		MARAUDER.state.fissures[caster:getId()] = {tiles = tiles, expires = os.mtime() + MARAUDER.fissure.burnMs,
			groundMin = gMin, groundMax = gMax}
		MARAUDER.ensureTicker(caster)
		return true
	end)
end
