-- Sockety i gemy: uzycie gema, dluta i gem removera na przedmiocie ("Use with").
-- Cala logika siedzi w data/lib/core/sockets.lua; tu tylko podpiecie id.
--
-- onUse zwraca zawsze true: odmowe gracz dostaje wlasnym komunikatem z SOCKETS,
-- a false wyslalby jeszcze ogolne "You cannot use this object".

local gems = Action()

function gems.onUse(player, item, fromPosition, target, toPosition, isHotkey)
	SOCKETS.insert(player, item, target)
	return true
end

for _, gem in ipairs(SOCKETS.gems) do
	for _, id in ipairs(gem.ids) do
		gems:id(id)
	end
end
gems:register()

local chisel = Action()

function chisel.onUse(player, item, fromPosition, target, toPosition, isHotkey)
	SOCKETS.addSocket(player, item, target)
	return true
end

chisel:id(SOCKETS.chiselId)
chisel:register()

local remover = Action()

function remover.onUse(player, item, fromPosition, target, toPosition, isHotkey)
	SOCKETS.extract(player, item, target)
	return true
end

remover:id(SOCKETS.removerId)
remover:register()
