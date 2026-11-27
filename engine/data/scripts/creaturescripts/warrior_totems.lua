-- Jadeitowe totemy Warbringera (lib/core/spells_warrior.lua): zniszczony Jade Totem daje
-- wlascicielowi 2 Jade. Zdarzenie rejestruje WARRIOR.totemPlaced na kazdym postawionym totemie
-- Warbringera - zwykle znikniecie totemu (koniec czasu, zastapienie) nie wola onDeath.

local death = CreatureEvent("WarriorTotemDeath")

function death.onDeath(creature)
	if WARRIOR and WARRIOR.onTotemDeath then
		WARRIOR.onTotemDeath(creature)
	end
	return true
end

death:register()
