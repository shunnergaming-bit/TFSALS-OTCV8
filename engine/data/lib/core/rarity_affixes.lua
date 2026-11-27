-- Pula afiksow (tfs1098). Tresc systemu rzadkosci - patrz data/lib/core/rarity.lua.
--
-- Kazdy afiks opisuje jeden bonus. Silnik nie zna tej tabeli: przy losowaniu zapisujemy
-- na przedmiocie sam wynik ("mods"), a C++ czyta z niego staly slownik kluczy
-- (Item::getMods). Dzieki temu dolozenie afiksu nie wymaga przebudowy serwera.
--
-- Pola:
--   key    - identyfikator zapisywany na przedmiocie; nie zmieniac po wypuszczeniu,
--            bo stare sztuki przestana sie opisywac
--   kind   - "prefix" albo "suffix"; z tego sklada sie nazwa przedmiotu
--   name   - czlon nazwy ("Sturdy" -> "Sturdy Plate Armor", "the Bear" -> "... of the Bear")
--   mod    - klucz w atrybucie "mods" czytanym przez C++:
--              armor, attack, defense, es, esspeed, speed
--              skill0 = attack speed, skill1 = melee, skill4 = distance, skill5 = shield
--              stat0 = max health, stat1 = max mana, stat3 = magic level
--              res0 = physical, res1 = energy, res2 = earth, res3 = fire,
--              res9 = ice, res10 = holy, res11 = death
--   label  - linia w podpowiedzi; %s to wylosowana wartosc
--   groups - na jakich przedmiotach moze wypasc: weapon, shield, armor, jewel
--   pool   - grupa wykluczania: dwa afiksy z tym samym pool nie wypadna na jednej sztuce
--            (brak = wyklucza sie po mod)
--   weight - waga losowania w obrebie grupy (domyslnie 100)
--   tiers  - progi wartosci wg poziomu przedmiotu, od najnizszego; bierzemy ostatni
--            wpis o ilvl <= poziom przedmiotu
--   flask  - afiks mikstury (grupy flask / lifeflask / manaflask). NIE ma pola mod i nie
--            trafia do atrybutu "mods": pola na mikstury nie sa aktywnym sprzetem, wiec
--            silnik nic by z nim nie zrobil. Czyta go data/lib/core/potions.lua przy lyku:
--              amount   - % wiecej odnowienia         rate     - % szybsze odnowienie
--              instant  - % odnowienia od razu        cooldown - % krotszy cooldown pola
--              lowlife  - % wiecej przy niskim zyciu
--              cure     - zdejmuje stan z pola cure ("POISON" -> CONDITION_POISON)
--              buff     - buff z pola buff (POTIONS.buffs) na czas dzialania mikstury
RARITY_AFFIXES = {
	-- === obrona ===
	{
		key = "sturdy", kind = "prefix", name = "sturdy",
		mod = "armor", label = "+%s Armor",
		-- Bez tarcz: Player::getArmor sumuje tylko glowe, amulet, zbroje, nogi, buty
		-- i pierscien, wiec armor z tarczy nigdy nie dotarlby do gracza.
		groups = {"armor"},
		tiers = {
			{ilvl = 1, min = 20, max = 60},
			{ilvl = 15, min = 60, max = 140},
			{ilvl = 30, min = 140, max = 260},
			{ilvl = 50, min = 260, max = 460},
		},
	},
	{
		key = "warded", kind = "prefix", name = "warded",
		mod = "es", label = "+%s Energy Shield",
		groups = {"armor", "shield", "jewel"},
		tiers = {
			{ilvl = 1, min = 5, max = 15},
			{ilvl = 15, min = 15, max = 35},
			{ilvl = 30, min = 35, max = 70},
			{ilvl = 50, min = 70, max = 130},
		},
	},
	{
		key = "flowing", kind = "suffix", name = "the current",
		mod = "esspeed", label = "+%s%% Energy Shield Recharge Rate",
		groups = {"armor", "shield", "jewel"},
		weight = 60,
		tiers = {
			{ilvl = 5, min = 5, max = 12},
			{ilvl = 25, min = 12, max = 24},
			{ilvl = 45, min = 24, max = 40},
		},
	},

	-- === zycie i mana ===
	{
		key = "bear", kind = "suffix", name = "the bear",
		mod = "stat0", label = "+%s Maximum Health",
		groups = {"armor", "shield", "jewel", "weapon"},
		tiers = {
			{ilvl = 1, min = 10, max = 30},
			{ilvl = 15, min = 30, max = 70},
			{ilvl = 30, min = 70, max = 140},
			{ilvl = 50, min = 140, max = 250},
		},
	},
	{
		key = "owl", kind = "suffix", name = "the owl",
		mod = "stat1", label = "+%s Maximum Mana",
		groups = {"armor", "jewel", "weapon"},
		tiers = {
			{ilvl = 1, min = 10, max = 30},
			{ilvl = 15, min = 30, max = 70},
			{ilvl = 30, min = 70, max = 140},
			{ilvl = 50, min = 140, max = 250},
		},
	},

	-- === ofensywa ===
	{
		-- Stary afiks "+N Attack" sprzed przejscia na przedzial obrazen. NIE losuje sie
		-- juz (legacy), ale musi tu zostac: sztuki wylosowane wczesniej maja na sobie
		-- zapis "vicious:N" i bez tego wpisu przestalyby sie opisywac. Klucza afiksu
		-- nie wolno przerabiac po wypuszczeniu - od tego sa nowe klucze.
		key = "vicious", kind = "prefix", name = "vicious", legacy = true,
		mod = "attack", label = "+%s Attack",
		groups = {"weapon"},
		tiers = {
			{ilvl = 1, min = 2, max = 5},
		},
	},
	{
		-- Odpowiednik "Adds X to Y Physical Damage" z PoE: losujemy dolny koniec,
		-- gorny wychodzi z niego przez pair.scale (patrz RARITY.pairValue).
		key = "serrated", kind = "prefix", name = "serrated",
		mod = "attackmin", pair = {mod = "attackmax", scale = 1.7},
		label = "Adds %s to %s Physical Damage",
		groups = {"weapon"},
		tiers = {
			{ilvl = 1, min = 2, max = 5},
			{ilvl = 15, min = 5, max = 10},
			{ilvl = 30, min = 10, max = 18},
			{ilvl = 50, min = 18, max = 30},
		},
	},
	{
		-- Procent mnozacy caly przedzial - w PoE sumuje sie addytywnie z bonusem
		-- ze Strength/Dexterity i dopiero razem mnozy wylosowana wartosc.
		key = "savage", kind = "prefix", name = "savage",
		mod = "physinc", label = "%s%% increased Physical Damage",
		groups = {"weapon", "jewel"},
		weight = 70,
		tiers = {
			{ilvl = 5, min = 8, max = 18},
			{ilvl = 25, min = 18, max = 32},
			{ilvl = 45, min = 32, max = 55},
		},
	},
	{
		key = "swift", kind = "prefix", name = "swift",
		mod = "skill0", label = "+%s Attack Speed",
		groups = {"weapon", "jewel"},
		weight = 60,
		tiers = {
			{ilvl = 5, min = 1, max = 3},
			{ilvl = 25, min = 3, max = 6},
			{ilvl = 45, min = 6, max = 10},
		},
	},
	{
		key = "brutal", kind = "suffix", name = "the brute",
		mod = "skill1", label = "+%s Melee Fighting",
		groups = {"weapon", "jewel"},
		tiers = {
			{ilvl = 1, min = 1, max = 3},
			{ilvl = 20, min = 3, max = 6},
			{ilvl = 40, min = 6, max = 11},
		},
	},
	{
		key = "hawk", kind = "suffix", name = "the hawk",
		mod = "skill4", label = "+%s Distance Fighting",
		groups = {"weapon", "jewel"},
		tiers = {
			{ilvl = 1, min = 1, max = 3},
			{ilvl = 20, min = 3, max = 6},
			{ilvl = 40, min = 6, max = 11},
		},
	},
	{
		key = "tortoise", kind = "suffix", name = "the tortoise",
		mod = "skill5", label = "+%s Shielding",
		groups = {"shield", "armor"},
		tiers = {
			{ilvl = 1, min = 1, max = 3},
			{ilvl = 20, min = 3, max = 6},
			{ilvl = 40, min = 6, max = 11},
		},
	},
	{
		key = "arcane", kind = "prefix", name = "arcane",
		mod = "stat3", label = "+%s Magic Level",
		groups = {"weapon", "jewel", "armor"},
		weight = 60,
		tiers = {
			{ilvl = 5, min = 1, max = 2},
			{ilvl = 25, min = 2, max = 4},
			{ilvl = 45, min = 4, max = 7},
		},
	},

	-- === ruch ===
	{
		key = "hasted", kind = "prefix", name = "hasted",
		mod = "speed", label = "+%s%% Movement Speed",
		groups = {"feet", "jewel"},
		weight = 50,
		tiers = {
			{ilvl = 1, min = 3, max = 8},
			{ilvl = 25, min = 8, max = 15},
			{ilvl = 45, min = 15, max = 25},
		},
	},

	-- === odpornosci ===
	{
		key = "stone", kind = "suffix", name = "stone", pool = "resist",
		mod = "res0", label = "+%s%% Physical Resistance",
		groups = {"armor", "shield"},
		weight = 40,
		tiers = {
			{ilvl = 10, min = 1, max = 3},
			{ilvl = 30, min = 3, max = 5},
			{ilvl = 50, min = 5, max = 8},
		},
	},
	{
		key = "ember", kind = "suffix", name = "embers", pool = "resist",
		mod = "res3", label = "+%s%% Fire Resistance",
		groups = {"armor", "shield", "jewel"},
		tiers = {
			{ilvl = 5, min = 3, max = 8},
			{ilvl = 25, min = 8, max = 15},
			{ilvl = 45, min = 15, max = 25},
		},
	},
	{
		key = "frost", kind = "suffix", name = "frost", pool = "resist",
		mod = "res9", label = "+%s%% Ice Resistance",
		groups = {"armor", "shield", "jewel"},
		tiers = {
			{ilvl = 5, min = 3, max = 8},
			{ilvl = 25, min = 8, max = 15},
			{ilvl = 45, min = 15, max = 25},
		},
	},
	{
		key = "storm", kind = "suffix", name = "storms", pool = "resist",
		mod = "res1", label = "+%s%% Energy Resistance",
		groups = {"armor", "shield", "jewel"},
		tiers = {
			{ilvl = 5, min = 3, max = 8},
			{ilvl = 25, min = 8, max = 15},
			{ilvl = 45, min = 15, max = 25},
		},
	},
	{
		key = "grave", kind = "suffix", name = "the grave", pool = "resist",
		mod = "res11", label = "+%s%% Death Resistance",
		groups = {"armor", "shield", "jewel"},
		tiers = {
			{ilvl = 10, min = 3, max = 8},
			{ilvl = 30, min = 8, max = 15},
			{ilvl = 50, min = 15, max = 25},
		},
	},

	-- === mikstury (data/lib/core/potions.lua) ===
	-- Prefiksy zmieniaja samo odnowienie, sufiksy dokladaja efekt uboczny - uklad
	-- flaszek z PoE. Wartosci startowe, do strojenia razem z reszta przedmiotow.
	{
		key = "saturated", kind = "prefix", name = "saturated",
		flask = "amount", label = "%s%% increased Amount Recovered",
		groups = {"flask"},
		tiers = {
			{ilvl = 1, min = 10, max = 20},
			{ilvl = 15, min = 20, max = 35},
			{ilvl = 30, min = 35, max = 50},
			{ilvl = 50, min = 50, max = 70},
		},
	},
	{
		key = "catalysed", kind = "prefix", name = "catalysed",
		flask = "rate", label = "%s%% increased Recovery Rate",
		groups = {"flask"},
		tiers = {
			{ilvl = 1, min = 15, max = 25},
			{ilvl = 15, min = 25, max = 40},
			{ilvl = 30, min = 40, max = 60},
			{ilvl = 50, min = 60, max = 90},
		},
	},
	{
		key = "bubbling", kind = "prefix", name = "bubbling",
		flask = "instant", label = "%s%% of Recovery is applied Instantly",
		groups = {"flask"},
		weight = 70,
		tiers = {
			{ilvl = 1, min = 10, max = 20},
			{ilvl = 15, min = 20, max = 30},
			{ilvl = 30, min = 30, max = 40},
			{ilvl = 50, min = 40, max = 50},
		},
	},
	{
		key = "alchemists", kind = "prefix", name = "alchemist's",
		flask = "cooldown", label = "%s%% reduced Cooldown",
		groups = {"flask"},
		weight = 60,
		tiers = {
			{ilvl = 5, min = 5, max = 10},
			{ilvl = 25, min = 10, max = 17},
			{ilvl = 45, min = 17, max = 25},
		},
	},
	{
		-- Prog niskiego zycia: POTIONS.lowLifePercent (35%). Etykieta podaje go wprost,
		-- wiec zmiana stalej wymaga zmiany tekstu.
		key = "panicked", kind = "prefix", name = "panicked",
		flask = "lowlife", label = "%s%% more Recovery if used below 35%% Health",
		groups = {"lifeflask"},
		weight = 70,
		tiers = {
			{ilvl = 1, min = 15, max = 25},
			{ilvl = 20, min = 25, max = 40},
			{ilvl = 40, min = 40, max = 60},
		},
	},

	-- Sufiksy zdejmujace stan: wartosc nic nie znaczy (zawsze 1), a pool sprawia,
	-- ze na jednej miksturze jest najwyzej jeden z nich.
	{
		key = "curing", kind = "suffix", name = "curing", pool = "cure",
		flask = "cure", cure = "POISON", label = "Removes Poison on use",
		groups = {"flask"}, weight = 40,
		tiers = {{ilvl = 1, min = 1, max = 1}},
	},
	{
		key = "dousing", kind = "suffix", name = "dousing", pool = "cure",
		flask = "cure", cure = "FIRE", label = "Removes Burning on use",
		groups = {"flask"}, weight = 40,
		tiers = {{ilvl = 1, min = 1, max = 1}},
	},
	{
		key = "grounding", kind = "suffix", name = "grounding", pool = "cure",
		flask = "cure", cure = "ENERGY", label = "Removes Electrified on use",
		groups = {"flask"}, weight = 40,
		tiers = {{ilvl = 1, min = 1, max = 1}},
	},
	{
		key = "staunching", kind = "suffix", name = "staunching", pool = "cure",
		flask = "cure", cure = "BLEEDING", label = "Removes Bleeding on use",
		groups = {"flask"}, weight = 40,
		tiers = {{ilvl = 1, min = 1, max = 1}},
	},
	{
		key = "thawing", kind = "suffix", name = "thawing", pool = "cure",
		flask = "cure", cure = "FREEZING", label = "Removes Freezing on use",
		groups = {"flask"}, weight = 40,
		tiers = {{ilvl = 1, min = 1, max = 1}},
	},
	{
		key = "exorcism", kind = "suffix", name = "exorcism", pool = "cure",
		flask = "cure", cure = "CURSED", label = "Removes Curse on use",
		groups = {"flask"}, weight = 40,
		tiers = {{ilvl = 10, min = 1, max = 1}},
	},

	-- Sufiksy z buffem na czas dzialania mikstury (POTIONS.buffs).
	{
		key = "adrenaline", kind = "suffix", name = "adrenaline",
		flask = "buff", buff = "speed", label = "+%s%% Movement Speed during Potion effect",
		groups = {"flask"},
		weight = 70,
		tiers = {
			{ilvl = 1, min = 5, max = 10},
			{ilvl = 20, min = 10, max = 18},
			{ilvl = 40, min = 18, max = 28},
		},
	},
	{
		key = "bulwark", kind = "suffix", name = "the bulwark",
		flask = "buff", buff = "shield", label = "+%s Shielding during Potion effect",
		groups = {"flask"},
		tiers = {
			{ilvl = 1, min = 3, max = 6},
			{ilvl = 20, min = 6, max = 12},
			{ilvl = 40, min = 12, max = 20},
		},
	},
	{
		key = "ferocity", kind = "suffix", name = "ferocity",
		flask = "buff", buff = "melee", label = "+%s Melee Fighting during Potion effect",
		groups = {"flask"},
		tiers = {
			{ilvl = 1, min = 2, max = 4},
			{ilvl = 20, min = 4, max = 8},
			{ilvl = 40, min = 8, max = 14},
		},
	},
	{
		key = "marksman", kind = "suffix", name = "the marksman",
		flask = "buff", buff = "distance", label = "+%s Distance Fighting during Potion effect",
		groups = {"flask"},
		tiers = {
			{ilvl = 1, min = 2, max = 4},
			{ilvl = 20, min = 4, max = 8},
			{ilvl = 40, min = 8, max = 14},
		},
	},
	{
		key = "sorcery", kind = "suffix", name = "sorcery",
		flask = "buff", buff = "magic", label = "+%s Magic Level during Potion effect",
		groups = {"flask"},
		weight = 60,
		tiers = {
			{ilvl = 5, min = 1, max = 2},
			{ilvl = 25, min = 2, max = 4},
			{ilvl = 45, min = 4, max = 6},
		},
	},
}
