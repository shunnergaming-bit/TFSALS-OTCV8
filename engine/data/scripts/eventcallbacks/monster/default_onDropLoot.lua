local event = Event()

-- Loot potwora. Domyslnie (SCRAP.groundLoot) przedmioty laduja na ziemi wokol zwlok
-- i po SCRAP.pickupTime sekundach zamieniaja sie w zlom dla zabojcy - logika w
-- data/lib/core/scrap.lua. Z groundLoot = false zachowanie z czystego TFS (do zwlok).
event.onDropLoot = function(self, corpse)
	-- czas lezenia zwlok (SCRAP.corpseTime) - przed wszystkimi wyjsciami z funkcji, bo
	-- dotyczy kazdego potwora, takze gdy loot jest wylaczony albo gracz nie ma staminy
	SCRAP.setCorpseLifetime(corpse)

	if configManager.getNumber(configKeys.RATE_LOOT) == 0 then
		return
	end

	local player = Player(corpse:getCorpseOwner())
	local mType = self:getType()
	local doCreateLoot = false

	if not player or player:getStamina() > 840 or not configManager.getBoolean(configKeys.STAMINA_SYSTEM) then
		doCreateLoot = true
	end

	local dropped = nil
	if doCreateLoot then
		local monsterLoot = mType:getLoot()
		if SCRAP.groundLoot then
			dropped = SCRAP.dropMonsterLoot(self, corpse, player, monsterLoot)
		else
			local map = DUNGEON.rollDrop(self)
			if map and corpse:addItemEx(map) ~= RETURNVALUE_NOERROR then map:remove() end
			for i = 1, #monsterLoot do
				local item = corpse:createLootItem(monsterLoot[i])
				if not item then
					print("[Warning] DropLoot: Could not add loot item to corpse.")
				end
			end
		end
	end

	if player then
		local text
		if not doCreateLoot then
			text = ("Loot of %s: nothing (due to low stamina)."):format(mType:getNameDescription())
		elseif dropped then
			text = ("Loot of %s: %s."):format(mType:getNameDescription(),
				#dropped > 0 and table.concat(dropped, ", ") or "nothing")
		else
			text = ("Loot of %s: %s."):format(mType:getNameDescription(), corpse:getContentDescription())
		end
		local party = player:getParty()
		if party then
			party:broadcastPartyLoot(text)
		else
			player:sendTextMessage(MESSAGE_LOOT, text)
		end
	end
end

event:register()
