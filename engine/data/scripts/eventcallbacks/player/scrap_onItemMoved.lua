local event = Event()

-- Loot z ziemi (oznaczony przez SCRAP) przestaje byc lootem, gdy gracz go ruszy -
-- do plecaka, do ekwipunku ALBO na inna kratke. Zdejmujemy znaczniki, zeby odlozony
-- pozniej na te sama kratke nie zamienil sie w zlom. Timer wygasania zna tylko kratke
-- z chwili dropu, wiec przesuniety po ziemi przedmiot zostawal ze znacznikiem, ktorego
-- nic juz nie sprzatalo; przesuniecie liczy sie teraz jak przejecie. onItemMoved odpala
-- sie PO udanym ruchu, a przy dzieleniu stacka dostaje tylko przeniesiona czesc -
-- reszta na ziemi dalej wygasa.
event.onItemMoved = function(self, item, count, fromPosition, toPosition, fromThing, toThing)
	if not item:getCustomAttribute("lootId") then
		return
	end
	item:removeCustomAttribute("lootId")
	item:removeCustomAttribute("lootOwner")
end

event:register()
