-- Searing Totem (Chieftain, id 204) - totem na wskazanej kratce (20 s), co sekunde strzela kula ognia
-- w najblizszego wroga w 5 kratkach za X% obrazen broni. Rodzaj totemu: TOTEMS "searing"
-- (lib/core/spells_marauder.lua). Mana i cooldown po wskazaniu kratki (MARAUDER.aimed[204]).
local SPELL_ID = 204

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player or not TOTEMS then
		return false
	end
	return MARAUDER.aimCast(player, SPELL_ID, function(caster, position)
		local totem, reason = TOTEMS.place(caster, "searing", position)
		if not totem then
			caster:sendCancelMessage(reason)
		end
	end)
end
