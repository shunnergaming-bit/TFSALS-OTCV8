-- Thunderstorm (Stormweaver, id 2009) - buff 10 s: chmura, szybsze i silniejsze uderzenia.
-- Logika i liczby: SORCERER.actions[2009] i SORCERER.values[2009] w lib/core/spells_sorcerer.lua.
function onCastSpell(creature, variant)
	return SORCERER.onCast(2009, creature, variant)
end
