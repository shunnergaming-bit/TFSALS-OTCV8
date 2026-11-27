function onLogout(player)
	local playerId = player:getId()
	if nextUseStaminaTime[playerId] then
		nextUseStaminaTime[playerId] = nil
	end
	-- ladowanie czaru nie ma po co czekac na gracza, ktorego juz nie ma
	CASTING.clear(playerId)
	-- tak samo aury: caly ich stan zyje w pamieci procesu
	AURAS.clear(playerId)
	-- przeliczone mody drzewka zyja tylko w pamieci procesu
	CREED.forgetMods(player)
	-- kubelki limitow drogich zadan tez nie maja po co zostawac
	if forgetRequestLimits then
		forgetRequestLimits(player)
	end
	-- pozostale tabele kluczowane id sesji gracza (audyt 26.11.2026, znaleziska 03-07 i 11-04)
	if GROUND_FX and GROUND_FX.pendingAim then
		GROUND_FX.pendingAim[playerId] = nil
	end
	if RUNE_EFFECTS and RUNE_EFFECTS.forget then
		RUNE_EFFECTS.forget(playerId)
	end
	if PETS and PETS.forget then
		PETS.forget(playerId)
	end
	if STORAGE_MIGRATION then
		STORAGE_MIGRATION.forget(playerId)
	end
	return true
end
