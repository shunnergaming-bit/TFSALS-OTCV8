-- Czar testowy: "level up" podnosi poziom o jeden.
--
-- Sluzy do ogladania efektu czastek "level_up" - efekt leci normalna droga,
-- czyli ze zdarzenia advance (creaturescripts/scripts/level_up_effect.lua),
-- wiec czar sprawdza dokladnie to samo, co prawdziwy awans.
--
-- Do wyrzucenia albo wylaczenia (enabled="0" w spells.xml) przed premiera.

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end

	-- addLevel(1) dosypuje tyle expa, ile dzieli progi obu poziomow - awans
	-- przechodzi przez addExperience, wiec advance odpala sie tak jak zwykle.
	player:addLevel(1)
	return true
end
