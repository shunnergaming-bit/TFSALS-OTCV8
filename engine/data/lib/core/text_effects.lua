-- Napisy-efekty: animowane slowa nad kratka ("BLOCK!", "LEVEL UP!", "STRIKE!" itd.).
-- Notatka: notes/27-efekty-ra.md. Wczytywane z core.lua.
--
--   position:sendMagicEffect(TEXT_EFFECTS.levelUp)
--
-- Zrodlo: efekty 610-666 z klienta "RA" (paczka packs/ra-effects-20261122.pack), u nas
-- 3112-3168, czyli numer zrodla + 2502, oraz wlasne napisy 3169-3180. Obie paczki sa dolaczone
-- do Tibia.dat/Tibia.spr klienta od 22.11.2026, wiec numery sa stale. Gracz z klientem sprzed
-- tej aktualizacji ich nie zobaczy (efekt, ktorego nie ma w jego .dat, po prostu sie nie rysuje).
--
-- Efekt ma 2 kratki wysokosci i 2-3 szerokosci, a jego kotwica to prawa dolna kratka: napis
-- wypada nad wskazana kratka i na lewo od niej. Szerokie napisy (3 kratki) mozna wyslac na
-- kratke o 1 w prawo od celu, zeby wypadly na srodku.
--
-- Podglad w grze (GOD): /effect 3112, 3151 i /effect 3152, 3168 (import), /effect 3169, 3180 (wlasne)

TEXT_EFFECTS = {
	warpaint = 3112,       -- zrodlo 610  WARPAINT!
	bleeding = 3113,       -- 611  BLEEDING!
	levelUp = 3114,        -- 612  LEVEL UP!  (zloty, pochylony, z iskrami - wzor wlasnych napisow)
	vampiric = 3115,       -- 613  VAMPIRIC!
	stab = 3116,           -- 614  STAB!
	skyShot = 3117,        -- 615  SKY SHOT!
	restore = 3118,        -- 616  RESTORE!
	freeze = 3119,         -- 617  FREEZE!
	cursed = 3120,         -- 618  CURSED!
	ignite = 3121,         -- 619  IGNITE!
	electrified = 3122,    -- 620  ELECTRIFIED!
	shocked = 3123,        -- 621  SHOCKED!
	miss = 3124,           -- 622  MISS!
	smite = 3125,          -- 623  SMITE!
	poisoned = 3126,       -- 624  POISONED!
	muted = 3127,          -- 625  MUTED!
	heal = 3128,           -- 626  HEAL!
	dazzled = 3129,        -- 627  DAZZLED!
	wind = 3130,           -- 628  WIND!
	toxic = 3131,          -- 629  TOXIC!
	leaves = 3132,         -- 630  wirujace liscie, bez napisu (3 klatki)
	block = 3133,          -- 631  BLOCK!
	dodge = 3134,          -- 632  DODGE!
	reflect = 3135,        -- 633  REFLECT!  (pomaranczowy)
	upgrade = 3136,        -- 634  UPGRADE!
	ticket = 3137,         -- 635  TICKET!
	quest = 3138,          -- 636  QUEST!
	double = 3139,         -- 637  DOUBLE!
	reflectPale = 3140,    -- 638  REFLECT!  (blady fiolet)
	craft = 3141,          -- 639  CRAFT!
	avoid = 3142,          -- 640  AVOID!
	parry = 3143,          -- 641  PARRY!
	magicShield = 3144,    -- 642  MAGIC! -> SHIELD!  (niebieski)
	magicBlock = 3145,     -- 643  MAGIC! -> BLOCK!   (szary)
	restore2 = 3146,       -- 644  RESTORE!  (druga wersja)
	success = 3147,        -- 645  SUCCESS!
	failed = 3148,         -- 646  FAILED!
	-- STRIKE! w dziewieciu odmianach; nazwy wg ikony obok napisu (przypisanie do zywiolu
	-- to juz decyzja skryptu, ktory ich uzyje)
	strikeDark = 3149,     -- 647  ciemna kula
	strikeStone = 3150,    -- 648  kamien
	strikePink = 3151,     -- 649  rozowy wir
	strikeSpark = 3152,    -- 650  zloty blysk
	strikeFire = 3153,     -- 651  ogien
	strikeIce = 3154,      -- 652  lod
	strikeGreen = 3155,    -- 653  zielona maz
	strikeAxe = 3156,      -- 654  topor
	flashCut = 3157,       -- 655  FLASH CUT!
	lightFlash = 3158,     -- 656  LIGHT FLASH!
	strikeBoulder = 3159,  -- 657  STRIKE! z brazowym glazem
	blessingWar = 3160,    -- 658  BLESSING WAR!
	crimsonVial = 3161,    -- 659  CRIMSON VIAL!
	throw = 3162,          -- 660  THROW!
	chilledFoot = 3163,    -- 661  CHILLED FOOT!
	crippledShots = 3164,  -- 662  CRIPPLED SHOTS!
	fanOfKnives = 3165,    -- 663  FAN OF KNIVES!
	feelBlood = 3166,      -- 664  FEEL BLOOD!
	rangeStand = 3167,     -- 665  RANGE STAND!
	riposte = 3168,        -- 666  RIPOSTE!

	-- Wlasne napisy na wzor 612 (paczka packs/text-effects-20261122.pack, generator
	-- client/make-text-effects.py, lista w client/text-effects.json). Zestaw zaakceptowany
	-- przez usera 22.11.2026; nowe napisy = nowa paczka i kolejne numery, tych nie zmieniac.
	critical = 3169,       -- CRITICAL!       #ff4a3d
	overkill = 3170,       -- OVERKILL!       #ff7a2e
	evaded = 3171,         -- EVADED!         #3fd6c0
	corrupted = 3177,      -- CORRUPTED!      #e0404a (kolor korupcji)
	socketed = 3178,       -- SOCKETED!       #45b9ed
	fatePoint = 3179,      -- FATE POINT!     #8de5ff
	dungeonClear = 3180,   -- DUNGEON CLEAR!  #83d64b
	-- napis z nazwa rzadkosci w jej kolorze; klucz = stopien (RARITY.MAGIC .. RARITY.MYTHIC),
	-- tak samo jak RARITY_EFFECTS.item. Common celowo nie ma napisu.
	rarity = {
		[1] = 3172, -- MAGIC!      #6a9bff
		[2] = 3173, -- RARE!       #b45ef7
		[3] = 3174, -- LEGENDARY!  #ffd24a
		[4] = 3175, -- UNIQUE!     #d08a3c
		[5] = 3176, -- MYTHIC!     #3fdc84
	},
}
