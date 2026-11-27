-- Warchief Totem (Chieftain, id 207) - totem na wskazanej kratce (20 s), co 1.5 s uderza w ziemie:
-- X% obrazen broni (pol fizycznych, pol ognia) wrogom wokol (3x3). Rodzaj: TOTEMS "warchief".
local SPELL_ID = 207

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player or not TOTEMS then
		return false
	end
	return MARAUDER.aimCast(player, SPELL_ID, function(caster, position)
		local totem, reason = TOTEMS.place(caster, "warchief", position)
		if not totem then
			caster:sendCancelMessage(reason)
		end
	end)
end
