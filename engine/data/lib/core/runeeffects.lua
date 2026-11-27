-- Efekty runiczne (notes/24-efekty-runiczne.md). Klient: modules/game_runeeffects, opcode 72.
--
-- Efekt to lista warstw, ktore klient rysuje wokol postaci: obrazek PNG z
-- client data/images/runeeffects/ albo efekt z Tibia.dat - obracany, barwiony, pulsujacy,
-- pod postacia albo nad nia. Outfit niesie tylko id efektu (lookRuneEffect, ostatnie pole
-- outfitu dla klientow z buildem >= 1); definicje ida stad do klienta na jego prosbe.
--
-- Id sa STALE: siedza w storage graczy (71000 + id). Nie zmieniac i nie uzywac ponownie
-- po usunietym efekcie. Zakres 71000..71999 jest zajety (PSTRG_RUNE_EFFECT_* w server/src/const.h).
--
-- Pola warstwy (wszystkie poza texture/effect opcjonalne):
--   texture  nazwa pliku PNG bez rozszerzenia z data/images/runeeffects/ ([A-Za-z0-9_-])
--   effect   id efektu z Tibia.dat (mozna razem z texture)
--   x, y     przesuniecie w pikselach wzgledem srodka postaci
--   speed    predkosc obrotu: pelny obrot co ok. 1047/speed ms; ujemna = w druga strone; 0 = stoi
--   scale    skala (1.0 = rozmiar pliku; efekt z .dat: 1.0 = jego rozmiar w kratkach)
--   opacity  0..1
--   color    "#rrggbb" (mnoznik barwy; brak = bez barwienia)
--   flicker  0..1 pulsowanie krycia, shift 0..1 cykliczna zmiana barwy
--   order    kolejnosc rysowania (wyzsza = wyzej), front = true: nad postacia (domyslnie pod)

local H = 349 -- efekty z paczki HoneyClient maja u nas numer Honey + 349 (notes/23-efekty-honey.md)

-- /reload global wykonuje ten plik ponownie: efekty zlozone (RUNE_EFFECTS.compose) musza przezyc,
-- bo gracze maja ich id w outficie, a klienci - ich definicje.
local previousRuneEffects = rawget(_G, "RUNE_EFFECTS")

RUNE_EFFECTS = {
	opcode = 72,
	storageCurrent = 71000,
	storageUnlockBase = 71000,
	maxId = 999,
	syncCooldown = 2, -- sekundy miedzy pelnymi odpowiedziami dla jednego gracza
	-- Efekty zlozone (kilka czarow naraz na jednej postaci, lib/core/rune_override.lua): id z tego
	-- zakresu przydzielane w locie, tylko na czas zycia procesu. Zwyklych efektow tu nie wpisywac.
	compositeFirstId = 800,
	compositeLastId = 999,
	maxLayers = 16, -- twardy limit warstw na efekt w exe klienta (Game::addRuneEffectLayer)

	definitions = {
		[1] = {name = "Arcane Circle", layers = {
			{texture = "1", speed = 0.1, color = "#cc88ff", shift = 0.3},
		}},
		[2] = {name = "Fire Seal", layers = {
			{texture = "2", speed = 0.1, flicker = 0.7, shift = 0.46},
		}},
		[3] = {name = "Ice Rune", layers = {
			{texture = "3", effect = 287 + H, speed = 0.4, scale = 0.7, color = "#00ccff", shift = 0.1},
		}},
		[4] = {name = "Shadow Sigil", layers = {
			{texture = "4", speed = 0.1, scale = 0.9, color = "#8800cc", shift = 0.5},
		}},
		[5] = {name = "Holy Glyph", layers = {
			{texture = "5", speed = 0.1, scale = 0.9, color = "#ffff88", flicker = 0.1},
		}},
		[6] = {name = "Dual Flame", layers = {
			{texture = "2", speed = 0.1, color = "#ff4400", flicker = 0.3, shift = 0.25, order = 1},
			{effect = 984 + H, scale = 0.7, color = "#ffaa00", shift = 0.25, order = 2},
		}},
		[7] = {name = "Holy Storm", layers = {
			{texture = "5", speed = 0.2, scale = 1.2, opacity = 0.7, color = "#ffff88", order = 1},
			{effect = 12 + H, opacity = 0.5, order = 2, front = true},
			{effect = 33 + H, y = -4, speed = 0.5, scale = 0.8, opacity = 0.4, color = "#aaffaa", flicker = 0.5, order = 3, front = true},
		}},
		[8] = {name = "Triple Orbit", layers = {
			{texture = "6", speed = 0.3, scale = 0.6, opacity = 0.7, color = "#cc88ff", shift = 0.3, order = 1},
			{texture = "7", speed = 0.3, scale = 0.6, opacity = 0.7, color = "#88ccff", shift = 0.3, order = 2},
			{texture = "8", speed = 0.3, scale = 0.6, opacity = 0.7, color = "#ffcc88", shift = 0.3, order = 3},
		}},
		[9] = {name = "Arcane Burst", layers = {
			{effect = 2176 + H, scale = 0.4, color = "#cc88ff", shift = 0.1, order = 1},
			{effect = 2177 + H, speed = 0.2, scale = 0.5, color = "#8800cc", shift = 1, order = 2},
		}},
		[10] = {name = "Inferno Vortex", layers = {
			{texture = "animated3", y = -5, scale = 0.25, flicker = 0.2, shift = 0.3, order = 1},
			{effect = 2745 + H, y = -5, scale = 5.0, shift = 1, order = 2},
			{texture = "animated6", scale = 0.15, opacity = 0.5, flicker = 0.4, shift = 0.1, order = 3},
			{texture = "animated4", scale = 0.15, flicker = 0.4, shift = 0.1, order = 3},
			{texture = "animated", scale = 0.25, flicker = 0.4, shift = 0.1, order = 3},
		}},
		[11] = {name = "Void Sigil", layers = {
			{texture = "11", speed = 0.25, color = "#aa44ff", flicker = 0.15, shift = 0.4, order = 1},
			{texture = "12", speed = 0.10, color = "#44aaff", flicker = 0.3, shift = 0.2, order = 2},
		}},
		[12] = {name = "Prismatic Nova", layers = {
			{texture = "1", speed = 0.04, scale = 1.1, color = "#44ffbe", flicker = 1, shift = 1, order = 1},
			{texture = "2", speed = 0.04, scale = 1.2, color = "#ff4450", shift = 1, order = 2},
			{texture = "3", speed = 0.14, color = "#ff4444", shift = 0.5, order = 3},
			{texture = "4", speed = 0.24, scale = 1.1, color = "#44ff44", shift = 0.5, order = 4},
			{texture = "5", speed = 0.03, color = "#09db17", flicker = 1, shift = 0.15, order = 5},
			{texture = "6", speed = 0.3, opacity = 0.5, color = "#d90016", flicker = 0.2, shift = 0.3, order = 6},
			{effect = 287 + H, x = -14, y = -15, scale = 1.2, shift = 1, order = 8},
		}},
		[13] = {name = "Astral Seal", layers = {
			{texture = "3", speed = 0.25, opacity = 0.85, color = "#aa44ff", flicker = 0.15, shift = 0.4, order = 1},
			{texture = "decal008", speed = -0.25, scale = 0.2, color = "#44aaff", flicker = 0.3, shift = 0.2, order = 2},
			{texture = "EF-03magic003", speed = 0.12, scale = 0.5, color = "#44aaff", flicker = 0.5, shift = 1, order = 2},
			{texture = "EF-33circle046", speed = 0.55, scale = 0.1, color = "#44aaff", shift = 1, order = 2},
			{effect = 287 + H, x = -14, y = -15, scale = 1.2, shift = 1, order = 3},
		}},

		-- 14-61: wlasne efekty (22.11.2026). Tekstury rysuje client/make-rune-effects.py; sa juz
		-- w docelowych barwach i rozmiarze, wiec warstwy nie maja color ani scale. Ruch klatkowy
		-- (fale, pioruny, macki, impulsy) siedzi w animowanych PNG - tu tylko obrot i polozenie.
		-- Rzut gry: ziemia widziana z gory, wysokosc biegnie ukosem w lewo i w gore (tak lezy sprite
		-- postaci). Obracac wolno tylko warstwy lezace plasko na ziemi; wszystko, co stoi, unosi sie
		-- albo otacza sylwetke, ma speed = 0 i przesuniecie x, y wyliczone w generatorze.
		[14] = {name = "Tidal Ripples", layers = {
			{texture = "ripple-rings"},
		}},
		[15] = {name = "Storm Cage", layers = {
			{texture = "storm-arcs", speed = 0.05, order = 1},
			{texture = "storm-sparks", opacity = 0.9, order = 2, front = true},
		}},
		[16] = {name = "Molten Fissure", layers = {
			{texture = "fissure-cracks", flicker = 1, order = 1},
			{texture = "ember-rise", x = -12, y = -12, order = 2, front = true},
		}},
		[17] = {name = "Glacial Star", layers = {
			{texture = "frost-flake", speed = 0.03, order = 1},
			{texture = "frost-glints", order = 2},
		}},
		-- Zebatki sa zazebione: przesuniecia malych kol i stosunek predkosci 12:8 (zeby duzego do
		-- malego) wynikaja z geometrii w generatorze - zmieniac tylko razem z nim.
		[18] = {name = "Clockwork", layers = {
			{texture = "gear-large", speed = 0.06, order = 1},
			{texture = "gear-small", x = -35, y = 20, speed = -0.09, order = 2},
			{texture = "gear-small", x = 35, y = -20, speed = -0.09, order = 2},
		}},
		[19] = {name = "Verdant Wreath", layers = {
			{texture = "vine-wreath", speed = -0.04, order = 1},
			{texture = "petal-drift", x = -12, y = -12, order = 2, front = true},
		}},
		[20] = {name = "Blood Moon", layers = {
			{texture = "blood-pulse", order = 1},
			{texture = "blood-crescents", speed = 0.12, order = 2},
		}},
		[21] = {name = "Consecration", layers = {
			{texture = "consecration", flicker = 0.4},
		}},
		[22] = {name = "Abyssal Tendrils", layers = {
			{texture = "tendrils", speed = 0.015},
		}},
		[23] = {name = "Orrery", layers = {
			{texture = "orrery-rings", order = 1},
			{texture = "orrery-planets", order = 2, front = true},
		}},
		[24] = {name = "Blade Dance", layers = {
			{texture = "blade-daggers", speed = -0.3, order = 1},
			{texture = "blade-ring", speed = 0.22, order = 2},
		}},
		[25] = {name = "Honeycomb Ward", layers = {
			{texture = "honeycomb"},
		}},
		[26] = {name = "Constellation", layers = {
			{texture = "constellation", speed = 0.025},
		}},
		[27] = {name = "Whirlwind", layers = {
			{texture = "gale-outer", speed = 0.16, order = 1},
			{texture = "gale-mid", speed = 0.3, order = 2},
			{texture = "gale-inner", speed = 0.55, order = 3},
		}},
		[28] = {name = "Arcane Circuit", layers = {
			{texture = "circuit"},
		}},
		[29] = {name = "Wraithfire", layers = {
			{texture = "wraithfire-back", x = -4, y = -4, order = 1},
			{texture = "wraithfire-front", x = -4, y = -4, opacity = 0.9, order = 2, front = true},
		}},
		[30] = {name = "Chains of Fate", layers = {
			{texture = "chains"},
		}},
		[31] = {name = "Ouroboros", layers = {
			{texture = "ouroboros", speed = 0.07},
		}},
		[32] = {name = "Equilibrium", layers = {
			{texture = "yinyang", speed = 0.12},
		}},
		[33] = {name = "Compass Rose", layers = {
			{texture = "compass-rose", order = 1},
			{texture = "compass-needle", order = 2},
		}},
		[34] = {name = "Widow's Web", layers = {
			{texture = "web"},
		}},
		[35] = {name = "Lotus Bloom", layers = {
			{texture = "lotus"},
		}},
		[36] = {name = "Shattered Mirror", layers = {
			{texture = "mirror-shards"},
		}},
		[37] = {name = "Eclipse", layers = {
			{texture = "eclipse", speed = 0.03},
		}},
		-- wskaznik stoi w miejscu nad kolem: y = -50 to brzeg kola (promien 45) plus polowa wskaznika
		[38] = {name = "Wheel of Fortune", layers = {
			{texture = "fortune-wheel", speed = 0.25, order = 1},
			{texture = "fortune-pointer", y = -50, order = 2},
		}},
		[39] = {name = "Bone Circle", layers = {
			{texture = "bone-circle", speed = -0.05},
		}},
		[40] = {name = "Charmed", layers = {
			{texture = "heart-floor", speed = 0.05, order = 1},
			{texture = "hearts-rise", x = -12, y = -12, order = 2, front = true},
		}},
		[41] = {name = "Midas Touch", layers = {
			{texture = "coins"},
		}},
		[42] = {name = "Watchers", layers = {
			{texture = "watchers"},
		}},
		[43] = {name = "Resonance", layers = {
			{texture = "resonance"},
		}},
		[44] = {name = "Mana Bubble", layers = {
			{texture = "mana-bubble", front = true},
		}},
		[45] = {name = "Crystal Spires", layers = {
			{texture = "spires-back", order = 1},
			{texture = "spires-front", order = 2, front = true},
			{texture = "spire-glints", order = 3, front = true},
		}},
		[46] = {name = "Raven Flock", layers = {
			{texture = "ravens", front = true},
		}},
		[47] = {name = "Fireflies", layers = {
			{texture = "fireflies", front = true},
		}},
		[48] = {name = "Infinity", layers = {
			{texture = "infinity", speed = 0.03},
		}},
		[49] = {name = "Hunter's Mark", layers = {
			{texture = "reticle", flicker = 0.4},
		}},
		[50] = {name = "Ritual Candles", layers = {
			{texture = "ritual-floor", order = 1},
			{texture = "ritual-flames", order = 2},
		}},

		-- 51-61: efekty przestrzenne ("izometryczne"). Stoja przy stopach postaci i ida w gore po
		-- przekatnej rzutu; zadna warstwa sie nie obraca (poza plama swiatla 52, ktora lezy plasko).
		-- Przesuniecia x, y ustawiaja stopy z tekstury pod stopami postaci - liczby sa w generatorze.
		[51] = {name = "Cyclone", layers = {
			{texture = "cyclone-back", x = -15, y = -15, order = 1},
			{texture = "cyclone-front", x = -15, y = -15, order = 2, front = true},
		}},
		[52] = {name = "Seraph Halo", layers = {
			{texture = "halo-light", speed = 0.03, opacity = 0.9, order = 1},
			{texture = "halo-motes", order = 2, front = true},
			{texture = "halo-ring", x = -17, y = -18, order = 3, front = true},
		}},
		[53] = {name = "Ring of Fire", layers = {
			{texture = "firering-back", x = 4, y = 4, order = 1},
			{texture = "firering-front", x = 4, y = 4, order = 2, front = true},
		}},
		[54] = {name = "Frozen Cage", layers = {
			{texture = "icecage-back", x = -14, y = -14, order = 1},
			{texture = "icecage-front", x = -14, y = -14, opacity = 0.9, order = 2, front = true},
			{texture = "icecage-glints", x = -14, y = -14, order = 3, front = true},
		}},
		[55] = {name = "Twin Helix", layers = {
			{texture = "helix", x = -12, y = -12, front = true},
		}},
		[56] = {name = "Ascension", layers = {
			{texture = "ascension", x = -12, y = -12, front = true},
		}},
		[57] = {name = "Thunderstrike", layers = {
			{texture = "thunderstrike", x = -16, y = -16, front = true},
		}},
		[58] = {name = "Raincloud", layers = {
			{texture = "raincloud", x = -16, y = -16, front = true},
		}},
		[59] = {name = "Sword of Damocles", layers = {
			{texture = "damocles", x = -16, y = -16, front = true},
		}},
		[60] = {name = "Geyser", layers = {
			{texture = "geyser", x = -8, y = -8, front = true},
		}},
		[61] = {name = "Runestones", layers = {
			{texture = "runestones-back", x = -4, y = -4, order = 1},
			{texture = "runestones-front", x = -4, y = -4, order = 2, front = true},
		}},
		-- 62 (22.11.2026, prosba usera: "obszerniejsza 51 i drugi efekt na zewnatrz postaci, np. polaczyc
		-- te 2 w 1"): wiekszy lej (tornado-*, stoi przy stopach jak 51) + wir wiatru na ziemi z 27.
		-- Smugi na ziemi leza plasko, wiec wolno je obracac; sa przesuniete ze srodka sylwetki na stopy
		-- (10, 10), zeby lej wyrastal z ich srodka. Lej ma 1 obrot na 2,16 s (klatki), wir krazy wolniej
		-- im dalej od srodka.
		[62] = {name = "Tornado", layers = {
			-- gale-*-bare: smugi z 27 bez lisci (prosba usera 24.11.2026); efekt nosi tez Whirlwind Marudera
			{texture = "gale-outer-bare", x = 10, y = 10, speed = 0.22, opacity = 0.75, order = 1},
			{texture = "gale-mid-bare", x = 10, y = 10, speed = 0.4, opacity = 0.5, order = 2},
			{texture = "tornado-back", x = -18, y = -18, order = 3},
			{texture = "tornado-front", x = -18, y = -18, order = 4, front = true},
		}},
		-- 63-97 (23.11.2026, prosba usera: "nowe unikalne ciekawe izometryczne", potem "30 innych"):
		-- duzy element przestrzenny w rzucie gry (polowka za postacia, polowka przed nia - albo cala
		-- tekstura nad postacia, w ktorej dalsza strona znika za sylwetka) + wlasna tekstura na ziemi
		-- wokol stop, przesunieta na stopy (10, 10). Tekstury przestrzenne 160x160 maja stopy w (108, 108),
		-- stad (-18, -18). Krecic wolno tylko warstwy plaskie (ziemia, dysk 65, wir portalu 81 - lezy
		-- w plaszczyznie pion + NE-SW, ktora rzut przenosi bez znieksztalcen). Opis: notes/24.
		[63] = {name = "Meteor Shower", layers = {
			{texture = "meteor-ground", x = 10, y = 10, order = 1},
			{texture = "meteor-shower", x = -6, y = -26, order = 2, front = true},
		}},
		[64] = {name = "Medusae", layers = {
			{texture = "medusa-caustics", x = 10, y = 10, order = 1},
			{texture = "medusae", x = -18, y = -18, order = 2, front = true},
		}},
		[65] = {name = "Singularity", layers = {
			{texture = "void-well", x = 10, y = 10, speed = 0.2, order = 1},
			{texture = "void-debris", x = -18, y = -18, order = 2, front = true},
			{texture = "void-disk", x = -32, y = -32, speed = 0.6, order = 3, front = true},
			{texture = "void-core", x = -32, y = -32, order = 4, front = true},
		}},
		[66] = {name = "Earthshatter", layers = {
			{texture = "shatter-ground", x = 10, y = 10, order = 1},
			{texture = "earthshatter", x = -18, y = -18, order = 2, front = true},
		}},
		[67] = {name = "Fairy Ring", layers = {
			{texture = "fairy-moss", x = 10, y = 10, order = 1},
			{texture = "fairy-back", x = -18, y = -18, order = 2},
			{texture = "fairy-front", x = -18, y = -18, order = 3, front = true},
			{texture = "fairy-glow", x = -18, y = -18, order = 4, front = true},
		}},
		[68] = {name = "Sky Lanterns", layers = {
			{texture = "lantern-candles", x = 10, y = 10, order = 1},
			{texture = "sky-lanterns", x = -18, y = -18, order = 2, front = true},
		}},
		[69] = {name = "Aegis Dome", layers = {
			{texture = "aegis-base", x = 10, y = 10, order = 1},
			{texture = "aegis-dome", x = -18, y = -18, order = 2, front = true},
		}},
		[70] = {name = "Tesla Coils", layers = {
			{texture = "tesla-plate", x = 10, y = 10, order = 1},
			{texture = "tesla-back", x = -18, y = -18, order = 2},
			{texture = "tesla-front", x = -18, y = -18, order = 3, front = true},
			{texture = "tesla-arcs", x = -18, y = -18, order = 4, front = true},
		}},
		[71] = {name = "Snow Globe", layers = {
			{texture = "globe-back", x = -18, y = -18, order = 1},
			{texture = "globe-glass", x = -18, y = -18, order = 2, front = true},
		}},
		[72] = {name = "Blade Ward", layers = {
			{texture = "ward-circle", x = 10, y = 10, order = 1},
			{texture = "blade-ward", x = -18, y = -18, order = 2, front = true},
		}},
		[73] = {name = "Tsunami", layers = {
			{texture = "tsunami-pool", x = 10, y = 10, order = 1},
			{texture = "tsunami", x = -18, y = -18, order = 2, front = true},
		}},
		[74] = {name = "Floating Islands", layers = {
			{texture = "island-craters", x = 10, y = 10, order = 1},
			{texture = "floating-islands", x = -18, y = -18, order = 2, front = true},
		}},
		[75] = {name = "Spectral Stairway", layers = {
			{texture = "stair-sigil", x = 10, y = 10, order = 1},
			{texture = "stairway", x = -18, y = -18, order = 2, front = true},
		}},
		[76] = {name = "Jade Serpent", layers = {
			{texture = "serpent-clouds", x = 10, y = 10, speed = 0.05, order = 1},
			{texture = "jade-serpent", x = -18, y = -18, order = 2, front = true},
		}},
		[77] = {name = "Hallow Patch", layers = {
			{texture = "hallow-vines", x = 10, y = 10, order = 1},
			{texture = "pumpkins-back", x = -18, y = -18, order = 2},
			{texture = "pumpkins-front", x = -18, y = -18, order = 3, front = true},
			{texture = "hallow-night", x = -18, y = -18, order = 4, front = true},
		}},
		[78] = {name = "Butterfly Swarm", layers = {
			{texture = "meadow", x = 10, y = 10, order = 1},
			{texture = "butterflies", x = -18, y = -18, order = 2, front = true},
		}},
		[79] = {name = "Arcane Tome", layers = {
			{texture = "tome-script", x = 10, y = 10, speed = 0.08, order = 1},
			{texture = "arcane-tome", x = -18, y = -18, order = 2, front = true},
		}},
		[80] = {name = "Witch's Cauldron", layers = {
			{texture = "cauldron-spill", x = 10, y = 10, order = 1},
			{texture = "cauldron", x = -18, y = -18, order = 2, front = true},
		}},
		[81] = {name = "Rift Gate", layers = {
			{texture = "rift-cracks", x = 10, y = 10, order = 1},
			{texture = "rift-vortex", x = -17, y = -17, speed = 0.5, order = 2},
			{texture = "rift-rim", x = -17, y = -17, order = 3},
			{texture = "rift-shards", x = -18, y = -18, order = 4, front = true},
		}},
		[82] = {name = "Koi Leap", layers = {
			{texture = "koi-moat", x = 10, y = 10, order = 1},
			{texture = "koi-leap", x = -18, y = -18, order = 2, front = true},
		}},
		[83] = {name = "Chronomancer", layers = {
			{texture = "clock-face", x = 10, y = 10, order = 1},
			{texture = "clock-hour", x = 10, y = 10, speed = 0.05, order = 2},
			{texture = "clock-minute", x = 10, y = 10, speed = 0.6, order = 3},
			{texture = "chronomancer", x = -18, y = -18, order = 4, front = true},
		}},
		[84] = {name = "Celestial Cycle", layers = {
			{texture = "sundial", x = 10, y = 10, order = 1},
			{texture = "celestial", x = -18, y = -18, order = 2, front = true},
		}},
		[85] = {name = "Grasping Dead", layers = {
			{texture = "graveyard", x = 10, y = 10, order = 1},
			{texture = "grasping-dead", x = -18, y = -18, order = 2, front = true},
		}},
		[86] = {name = "Totem Circle", layers = {
			{texture = "totem-ground", x = 10, y = 10, order = 1},
			{texture = "totems-back", x = -18, y = -18, order = 2},
			{texture = "totems-front", x = -18, y = -18, order = 3, front = true},
			{texture = "totem-spirits", x = -18, y = -18, order = 4, front = true},
		}},
		[87] = {name = "Bamboo Grove", layers = {
			{texture = "zen-sand", x = 10, y = 10, order = 1},
			{texture = "bamboo", x = -18, y = -18, order = 2, front = true},
		}},
		[88] = {name = "Elder Roots", layers = {
			{texture = "root-soil", x = 10, y = 10, order = 1},
			{texture = "roots-back", x = -18, y = -18, order = 2},
			{texture = "roots-front", x = -18, y = -18, order = 3, front = true},
			{texture = "root-glow", x = -18, y = -18, order = 4, front = true},
		}},
		[89] = {name = "Serenade", layers = {
			{texture = "piano-ring", x = 10, y = 10, order = 1},
			{texture = "serenade", x = -18, y = -18, order = 2, front = true},
		}},
		[90] = {name = "Arcana Deck", layers = {
			{texture = "arcana-star", x = 10, y = 10, speed = 0.04, order = 1},
			{texture = "arcana", x = -18, y = -18, order = 2, front = true},
		}},
		[91] = {name = "Hologram", layers = {
			{texture = "holo-pad", x = 10, y = 10, order = 1},
			{texture = "holo-sweep", x = 10, y = 10, speed = 0.5, order = 2},
			{texture = "hologram", x = -18, y = -18, order = 3, front = true},
		}},
		[92] = {name = "Fireworks", layers = {
			{texture = "firework-tubes", x = 10, y = 10, order = 1},
			{texture = "fireworks", x = -18, y = -18, order = 2, front = true},
		}},
		[93] = {name = "Kraken", layers = {
			{texture = "kraken-abyss", x = 10, y = 10, order = 1},
			{texture = "kraken-swirl", x = 10, y = 10, speed = 0.15, order = 2},
			{texture = "kraken", x = -18, y = -18, order = 3, front = true},
		}},
		[94] = {name = "Jackpot", layers = {
			{texture = "jackpot-hoard", x = 10, y = 10, order = 1},
			{texture = "jackpot", x = -18, y = -18, order = 2, front = true},
		}},
		[95] = {name = "Balloon Garden", layers = {
			{texture = "balloon-pegs", x = 10, y = 10, order = 1},
			{texture = "balloons", x = -18, y = -18, order = 2, front = true},
		}},
		[96] = {name = "Braziers", layers = {
			{texture = "brazier-floor", x = 10, y = 10, order = 1},
			{texture = "braziers-back", x = -18, y = -18, order = 2},
			{texture = "braziers-front", x = -18, y = -18, order = 3, front = true},
			{texture = "brazier-fire", x = -18, y = -18, order = 4, front = true},
		}},
		[97] = {name = "Prism", layers = {
			{texture = "prism-ring", x = 10, y = 10, speed = 0.06, order = 1},
			{texture = "prism", x = -18, y = -18, order = 2, front = true},
		}},
		-- runa aury Blood Rage (Marauder), prosba usera 24.11.2026
		[98] = {name = "Blood Rage", layers = {
			{texture = "rage-sigil", x = 10, y = 10, speed = -0.08, order = 1},
			{texture = "blood-rage", x = -18, y = -18, order = 2, front = true},
		}},
	},
}

local lastSync = {} -- id gracza -> os.time() ostatniej pelnej odpowiedzi

-- ["21+52"] = id efektu zlozonego
RUNE_EFFECTS.composites = {}
if type(previousRuneEffects) == "table" and type(previousRuneEffects.composites) == "table" then
	for key, id in pairs(previousRuneEffects.composites) do
		local definition = previousRuneEffects.definitions[id]
		if definition and definition.composite and not RUNE_EFFECTS.definitions[id] then
			RUNE_EFFECTS.definitions[id] = definition
			RUNE_EFFECTS.composites[key] = id
		end
	end
end

-- Efekt, ktory gracz moze wybrac, dostac albo kupic. Zlozone do tego nie naleza.
local function validId(id)
	return type(id) == "number" and id >= 1 and id <= RUNE_EFFECTS.maxId and id == math.floor(id)
		and RUNE_EFFECTS.definitions[id] ~= nil and not RUNE_EFFECTS.definitions[id].composite
end

-- Jeden efekt z warstw kilku (ids: lista id zwyklych efektow). Zwraca id efektu zlozonego albo nil,
-- gdy skonczyl sie zakres albo ktoregos efektu nie ma. Nowa definicja idzie od razu do wszystkich
-- graczy w grze (akcja "add"); kto zaloguje sie pozniej, dostanie ja w pelnej synchronizacji.
function RUNE_EFFECTS.compose(ids)
	local sorted, seen = {}, {}
	for _, id in ipairs(ids) do
		if not validId(id) then
			return nil
		end
		if not seen[id] then
			seen[id] = true
			sorted[#sorted + 1] = id
		end
	end
	table.sort(sorted)
	if #sorted == 1 then
		return sorted[1]
	end
	local key = table.concat(sorted, "+")
	if RUNE_EFFECTS.composites[key] then
		return RUNE_EFFECTS.composites[key]
	end

	local newId
	for id = RUNE_EFFECTS.compositeFirstId, RUNE_EFFECTS.compositeLastId do
		if not RUNE_EFFECTS.definitions[id] then
			newId = id
			break
		end
	end
	if not newId then
		return nil
	end

	local names, layers = {}, {}
	for index, id in ipairs(sorted) do
		local definition = RUNE_EFFECTS.definitions[id]
		names[#names + 1] = definition.name
		for _, layer in ipairs(definition.layers) do
			if #layers < RUNE_EFFECTS.maxLayers then
				local copy = {}
				for field, value in pairs(layer) do
					copy[field] = value
				end
				-- warstwy kolejnego efektu nad warstwami poprzedniego, kolejnosc wewnatrz efektu bez zmian
				copy.order = math.min(100, (copy.order or 0) + (index - 1) * 20)
				layers[#layers + 1] = copy
			end
		end
	end
	local definition = {name = table.concat(names, " + "), layers = layers, composite = true}
	RUNE_EFFECTS.definitions[newId] = definition
	RUNE_EFFECTS.composites[key] = newId

	local message = json.encode({action = "add", id = newId, name = definition.name, layers = layers})
	for _, online in ipairs(Game.getPlayers()) do
		online:sendExtendedOpcode(RUNE_EFFECTS.opcode, message)
	end
	return newId
end

-- Efekt po id albo nazwie (bez rozrozniania wielkosci liter); nil, gdy takiego nie ma.
function RUNE_EFFECTS.find(key)
	local id = tonumber(key)
	if id then
		return validId(id) and id or nil
	end
	if type(key) ~= "string" then
		return nil
	end
	local name = key:lower()
	for effectId, definition in pairs(RUNE_EFFECTS.definitions) do
		if definition.name:lower() == name then
			return effectId
		end
	end
	return nil
end

-- Tak samo jak Player::hasRuneEffect w silniku: konto z dostepem (GM) ma wszystkie.
function RUNE_EFFECTS.has(player, id)
	if not validId(id) then
		return false
	end
	if player:getGroup():getAccess() then
		return true
	end
	return player:getStorageValue(RUNE_EFFECTS.storageUnlockBase + id) > 0
end

function RUNE_EFFECTS.ownedList(player)
	local list = {}
	for id in pairs(RUNE_EFFECTS.definitions) do
		if RUNE_EFFECTS.has(player, id) then
			list[#list + 1] = id
		end
	end
	table.sort(list)
	return list
end

function RUNE_EFFECTS.sendOwned(player)
	player:sendExtendedOpcode(RUNE_EFFECTS.opcode, json.encode({action = "owned", list = RUNE_EFFECTS.ownedList(player)}))
end

-- Pelny stan dla klienta: definicje po jednej na wiadomosc (limit 8192 B na string), potem lista odblokowanych.
function RUNE_EFFECTS.send(player)
	local opcode = RUNE_EFFECTS.opcode
	player:sendExtendedOpcode(opcode, json.encode({action = "begin"}))
	local ids = {}
	for id in pairs(RUNE_EFFECTS.definitions) do
		ids[#ids + 1] = id
	end
	table.sort(ids)
	for _, id in ipairs(ids) do
		local definition = RUNE_EFFECTS.definitions[id]
		player:sendExtendedOpcode(opcode, json.encode({action = "def", id = id, name = definition.name, layers = definition.layers}))
	end
	player:sendExtendedOpcode(opcode, json.encode({action = "done", list = RUNE_EFFECTS.ownedList(player)}))
end

-- Zaklada efekt (0 = zdejmuje) i zapamietuje wybor tak jak okno outfitow. false, gdy gracz go nie ma.
function RUNE_EFFECTS.wear(player, id)
	if id ~= 0 and not RUNE_EFFECTS.has(player, id) then
		return false
	end
	player:setStorageValue(RUNE_EFFECTS.storageCurrent, id > 0 and id or -1)
	-- Postac w przebraniu (CONDITION_OUTFIT: Colossus, dusza Priesta...): getOutfit() oddaje wyglad
	-- z warunku, a setOutfit() zapisalby go jako domyslny - postac zostalaby w przebraniu na stale
	-- (audyt 26.11.2026, znalezisko 11-04; ta sama pulapka co w rune_override.lua). Wybor jest juz
	-- w storage: zalozy go RUNE_OVERRIDE.apply po koncu przebrania albo nastepne logowanie.
	if RUNE_OVERRIDE and RUNE_OVERRIDE.isTransformed and RUNE_OVERRIDE.isTransformed(player) then
		return true
	end
	local outfit = player:getOutfit()
	outfit.lookRuneEffect = id
	player:setOutfit(outfit)
	return true
end

-- Wylogowanie (creaturescripts/scripts/logout.lua): odstep prosby "sync" liczy sie po id sesji
-- gracza, wiec bez sprzatania szybki relog tej samej postaci zostawal bez listy efektow.
function RUNE_EFFECTS.forget(playerId)
	lastSync[playerId] = nil
end

function RUNE_EFFECTS.grant(player, id)
	if not validId(id) then
		return false
	end
	player:setStorageValue(RUNE_EFFECTS.storageUnlockBase + id, 1)
	RUNE_EFFECTS.sendOwned(player)
	return true
end

function RUNE_EFFECTS.revoke(player, id)
	if type(id) ~= "number" or id < 1 or id > RUNE_EFFECTS.maxId then
		return false
	end
	player:setStorageValue(RUNE_EFFECTS.storageUnlockBase + id, -1)
	if player:getStorageValue(RUNE_EFFECTS.storageCurrent) == id and not RUNE_EFFECTS.has(player, id) then
		RUNE_EFFECTS.wear(player, 0)
	end
	RUNE_EFFECTS.sendOwned(player)
	return true
end

function RUNE_EFFECTS.handleOpcode(player, buffer)
	if #buffer > 256 then
		return
	end
	local ok, request = pcall(json.decode, buffer)
	if not ok or type(request) ~= "table" then
		return
	end

	if request.action == "sync" then
		local playerId = player:getId()
		local now = os.time()
		if lastSync[playerId] and now - lastSync[playerId] < RUNE_EFFECTS.syncCooldown then
			return
		end
		lastSync[playerId] = now
		RUNE_EFFECTS.send(player)
	end
	-- nieznana akcja: bez odpowiedzi
end
