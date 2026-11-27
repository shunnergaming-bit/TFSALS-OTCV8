-- Efekt runiczny zakladany przez czar. Aury podaja go polem runeEffect w AURAS.register
-- (lib/core/auras.lua wola stad set/clear/apply) - czar nie wola tego liba sam.
-- Efekt runiczny siedzi w outficie (lookRuneEffect), a gracz ma tam tez wlasny wybor z okna Outfits
-- (storage RUNE_EFFECTS.storageCurrent). Czar nie rusza tego storage, wiec po zgaszeniu i po relogu
-- wraca wlasny efekt gracza (albo zaden). Kilka czarow naraz: widac wszystkie ich efekty jednoczesnie
-- (prosba usera 24.11.2026) - outfit ma jedno pole, wiec RUNE_EFFECTS.compose sklada z nich jeden
-- efekt zlozony. Gdy sie nie da (koniec zakresu id), zostaje efekt wlaczonego najpozniej.

RUNE_OVERRIDE = RUNE_OVERRIDE or {}
RUNE_OVERRIDE.active = RUNE_OVERRIDE.active or {} -- [id gracza] = lista {key, id efektu}, najnowszy na koncu

-- Warunki CONDITION_OUTFIT (subId), ktore na chwile zmieniaja wyglad postaci: bez subId (0),
-- Colossus Maraudera (10113), dusza Priesta (12510). Dopoki ktorys trwa, apply NIE rusza outfitu:
-- creature:getOutfit() zwraca wtedy wyglad z warunku, a creature:setOutfit() zapisuje go jako
-- wyglad domyslny - postac zostalaby w przebraniu na stale (takze po relogu).
-- Nowy czar zmieniajacy wyglad warunkiem musi dopisac tu swoje subId.
RUNE_OVERRIDE.transformSubIds = {0, 10113, 12510}

local function transformed(player)
	if not player.hasCondition or not CONDITION_OUTFIT then
		return false
	end
	for _, subId in ipairs(RUNE_OVERRIDE.transformSubIds) do
		if player:hasCondition(CONDITION_OUTFIT, subId) then
			return true
		end
	end
	return false
end

-- Ta sama bramka dla RUNE_EFFECTS.wear (lib/core/runeeffects.lua).
RUNE_OVERRIDE.isTransformed = transformed

local function own(player)
	local wanted = math.max(0, player:getStorageValue(RUNE_EFFECTS.storageCurrent))
	if wanted ~= 0 and not RUNE_EFFECTS.has(player, wanted) then
		wanted = 0
	end
	return wanted
end

-- Ustawia w outficie efekt najnowszego czaru albo wlasny efekt gracza. Wolane tez co tick aury:
-- zmiana outfitu w oknie Outfits zdejmuje nieodblokowany efekt, wiec trzeba go przywracac.
function RUNE_OVERRIDE.apply(player)
	if transformed(player) then
		return -- wroci przy nastepnym ticku aury albo przy set/clear po koncu przebrania
	end
	local list = RUNE_OVERRIDE.active[player:getId()]
	local wanted
	if list and #list > 0 then
		local ids = {}
		for index, entry in ipairs(list) do
			ids[index] = entry.id
		end
		wanted = #ids > 1 and RUNE_EFFECTS.compose and RUNE_EFFECTS.compose(ids) or list[#list].id
	else
		wanted = own(player)
	end
	local outfit = player:getOutfit()
	if outfit.lookRuneEffect ~= wanted then
		outfit.lookRuneEffect = wanted
		player:setOutfit(outfit)
	end
end

-- Czar key zaklada efekt id (ponowne wywolanie z tym samym key niczego nie przestawia).
function RUNE_OVERRIDE.set(player, key, id)
	local playerId = player:getId()
	local list = RUNE_OVERRIDE.active[playerId] or {}
	RUNE_OVERRIDE.active[playerId] = list
	local found = false
	for _, entry in ipairs(list) do
		if entry.key == key then
			entry.id = id
			found = true
		end
	end
	if not found then
		list[#list + 1] = {key = key, id = id}
	end
	RUNE_OVERRIDE.apply(player)
end

-- Czar key zdejmuje swoj efekt.
function RUNE_OVERRIDE.clear(player, key)
	local playerId = player:getId()
	local list = RUNE_OVERRIDE.active[playerId]
	if list then
		for index = #list, 1, -1 do
			if list[index].key == key then
				table.remove(list, index)
			end
		end
		if #list == 0 then
			RUNE_OVERRIDE.active[playerId] = nil
		end
	end
	RUNE_OVERRIDE.apply(player)
end

-- Gracza juz nie ma (wylogowanie, smierc): zapominamy jego efekty bez ruszania outfitu.
function RUNE_OVERRIDE.forget(playerId)
	RUNE_OVERRIDE.active[playerId] = nil
end
