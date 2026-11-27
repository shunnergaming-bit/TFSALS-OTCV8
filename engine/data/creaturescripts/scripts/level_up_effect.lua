-- Efekt czastek przy zdobyciu poziomu (modules/game_particles, efekt "level_up").
--
-- Oddzielne zdarzenie "advance", zeby skill_points.lua zostal przy tym, co liczy:
-- punkty. Tutaj jest tylko oprawa - efekt leci do wszystkich, ktorzy widza gracza,
-- nie tylko do niego samego.

function onAdvance(player, skill, oldLevel, newLevel)
	if skill ~= SKILL_LEVEL or newLevel <= oldLevel then
		return true
	end

	PARTICLES.playOnCreature(player, "level_up")
	return true
end
