-- Corrupted flame uzyty na przedmiocie ("Use with") - korupcja jak Vaal Orb z PoE.
-- Logika: data/lib/core/corruption.lua. onUse zwraca zawsze true: odmowe gracz dostaje
-- wlasnym komunikatem, a false dolozyloby jeszcze "You cannot use this object".

local flame = Action()

function flame.onUse(player, item, fromPosition, target, toPosition, isHotkey)
	CORRUPTION.use(player, item, target)
	return true
end

flame:id(CORRUPTION.flameId)
flame:register()
