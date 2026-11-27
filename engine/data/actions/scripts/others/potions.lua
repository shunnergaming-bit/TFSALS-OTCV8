-- Mikstury.
--
-- Cala logika siedzi w data/lib/core/potions.lua (POTIONS): mikstura dziala tylko
-- z pola na mikstury (sloty 12 i 14), kazde pole ma cooldown po lyku, a sztuka moze
-- miec wlasne afiksy. Tutaj zostaje samo wejscie akcji z actions.xml.
--
-- Cel klikniecia ("use with") jest ignorowany - pije zawsze ten, kto uzywa.

function onUse(player, item, fromPosition, target, toPosition, isHotkey)
	-- Biblioteka wchodzi dopiero z `/reload global` albo restartem; sam reload akcji
	-- zostawilby ten skrypt bez POTIONS.
	if not POTIONS then
		player:sendCancelMessage("Potions are being updated. Please try again in a moment.")
		return true
	end
	return POTIONS.use(player, item)
end
