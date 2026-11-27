-- Efekty "swiecacy pierscien" w kolorach rzadkosci (notes/23-efekty-honey.md, paczka
-- packs/rarity-orbs-20261121.pack). To ta sama animacja co efekty 3094-3096 z HoneyClient
-- (1 kratka, 8 klatek), przebarwiona na kolory z RARITY.tiers, CORRUPTION.color i D.maps.
-- Uzywane przez blysk na zwlokach (lib/core/loot_beam.lua); wczytywane z core.lua.
--
--   position:sendMagicEffect(RARITY_EFFECTS.item[RARITY.RARE])
--   position:sendMagicEffect(RARITY_EFFECTS.map[mapItemId])
--
-- Podglad w grze (GOD): /effect 3097, 3111
-- Po zmianie koloru rzadkosci efekt trzeba wygenerowac od nowa (tools/honey-effects/pack_rarity.js).

RARITY_EFFECTS = {
	-- klucz = stopien rzadkosci przedmiotu (RARITY.COMMON .. RARITY.MYTHIC)
	item = {
		[0] = 3097, -- Common        #c8c8c8
		[1] = 3098, -- Magic         #6a9bff
		[2] = 3099, -- Rare          #b45ef7
		[3] = 3100, -- Legendary     #ffd24a
		[4] = 3101, -- Unique        #d08a3c
		[5] = 3102, -- Mythic Unique #3fdc84
	},
	corrupted = 3103, -- kolor korupcji #e0404a (ramka 201)
	-- klucz = id przedmiotu mapy dungeonu (DUNGEON.maps)
	map = {
		[60119] = 3104, -- Aquatic  #45b9ed
		[60120] = 3105, -- Infernal #ff783e
		[60121] = 3106, -- Frozen   #8de5ff
		[60122] = 3107, -- Toxic    #83d64b
		[60123] = 3108, -- Necrotic #bc8aff
		[60124] = 3109, -- Storm    #68a6ff
		[60125] = 3110, -- Ancient  #d9b66f
		[60126] = 3111, -- Abyssal  #9656df
	},
}
