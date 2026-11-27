-- Oferta sklepu w grze (okno Shop klienta, modules/game_shop). To JEDYNE miejsce, w ktorym
-- zmienia sie zakladki, przedmioty i ceny. Logika zakupu: shop.lua, opis: notes/26-sklep.md.
-- Oferte zaakceptowal user 22.11.2026 (piec zakladek, ceny w punktach sklepu).
-- 25.11.2026: doszla zakladka Pets; zakladka Rune Effects (13 ofert) usunieta na prosbe usera -
-- rodzaj "runeeffect" w shop.lua zostaje, kopia ofert: backups-info-bonuses-20261125/shop_offers.lua.
--
-- Zakladka: name (napis w oknie), icon (obrazek zakladki) i offers (lista ofert).
--   icon = {item = <id serwerowe przedmiotu>}
--        | {image = "<sciezka obrazka w kliencie>"}
--        | {looktype = <looktype stwora>}
--
-- Oferta - pola wspolne:
--   id           STALY klucz oferty: [a-z0-9-], do 64 znakow, unikalny w calym sklepie.
--                Zapisuje sie w historii zakupow (tabela shop_history), wiec nie wolno go
--                zmienic ani uzyc ponownie dla innej rzeczy. Wycofana oferta = usuniety wpis.
--   cost         cena w punktach (accounts.premium_points), liczba calkowita 1..100000
--   title        nazwa w oknie, do 100 znakow (po angielsku)
--   description  opis pod nazwa, do 255 znakow (po angielsku)
--   kind         co gracz dostaje:
--     "item"        itemId (id serwerowe), count 1..100 - do plecaka albo skrzynki, nigdy na ziemie
--     "runeeffect"  effect = id z RUNE_EFFECTS.definitions (runeeffects.lua), image = plik z
--                   client data/images/runeeffects/ bez ".png" - obrazek oferty w oknie
--     "mount"       mount = id z data/XML/mounts.xml, looktype = clientid tego samego mounta
--     "pet"         pet = id z PETS.definitions (pets.lua) - latajacy stworek przy postaci,
--                   wybierany potem w oknie Set Pet
--     "premium"     days = dni premium dla calego konta, icon = id serwerowe przedmiotu-obrazka
--
-- Po kazdej zmianie: `cd server && lua5.4 tests/shop.lua` - test sprawdza CALA te oferte
-- na items.xml, mounts.xml, runeeffects.lua, pets.lua i obrazkach klienta. Potem /reload global albo restart.

GAME_SHOP_OFFERS = {
	{
		name = "Crafting",
		icon = {item = 60150},
		offers = {
			{id = "crafting-chisel-1", kind = "item", itemId = 60150, count = 1, cost = 40,
				title = "Socket Chisel",
				description = "Adds one socket to a piece of equipment, up to the limit of its type."},
			{id = "crafting-chisel-5", kind = "item", itemId = 60150, count = 5, cost = 180,
				title = "5x Socket Chisel",
				description = "Five socket chisels for the price of four and a half."},
			{id = "crafting-remover-1", kind = "item", itemId = 60151, count = 1, cost = 25,
				title = "Gem Remover",
				description = "Takes every gem out of an item and gives them back to you. Consumed on use."},
			{id = "crafting-flame-1", kind = "item", itemId = 60233, count = 1, cost = 50,
				title = "Corrupted Flame",
				description = "Corrupts an unequipped item with an unpredictable result. A corrupted item can never be changed again."},
			{id = "crafting-flame-5", kind = "item", itemId = 60233, count = 5, cost = 225,
				title = "5x Corrupted Flame",
				description = "Five corrupted flames for the price of four and a half."},
		},
	},
	{
		name = "Gems",
		icon = {item = 60149},
		offers = {
			{id = "gem-ruby-polished", kind = "item", itemId = 60133, count = 1, cost = 30,
				title = "Polished Ruby",
				description = "Weapon: physical damage. Armour: maximum health. Shield and jewellery: fire resistance."},
			{id = "gem-sapphire-polished", kind = "item", itemId = 60136, count = 1, cost = 30,
				title = "Polished Sapphire",
				description = "Weapon: intelligence. Armour: maximum mana. Shield and jewellery: ice resistance."},
			{id = "gem-emerald-polished", kind = "item", itemId = 60139, count = 1, cost = 30,
				title = "Polished Emerald",
				description = "Weapon: dexterity. Armour: evasion. Shield and jewellery: earth resistance."},
			{id = "gem-topaz-polished", kind = "item", itemId = 60142, count = 1, cost = 30,
				title = "Polished Topaz",
				description = "Weapon: attack speed. Armour: energy shield. Shield and jewellery: energy resistance."},
			{id = "gem-amethyst-polished", kind = "item", itemId = 60145, count = 1, cost = 30,
				title = "Polished Amethyst",
				description = "Weapon: strength. Armour: armor. Shield and jewellery: death resistance."},
			{id = "gem-diamond-polished", kind = "item", itemId = 60148, count = 1, cost = 30,
				title = "Polished Diamond",
				description = "Weapon: accuracy. Armour: physical resistance. Shield and jewellery: holy resistance."},
			{id = "gem-ruby-flawless", kind = "item", itemId = 60134, count = 1, cost = 80,
				title = "Flawless Ruby",
				description = "The best ruby. Weapon: physical damage. Armour: maximum health. Shield and jewellery: fire resistance."},
			{id = "gem-sapphire-flawless", kind = "item", itemId = 60137, count = 1, cost = 80,
				title = "Flawless Sapphire",
				description = "The best sapphire. Weapon: intelligence. Armour: maximum mana. Shield and jewellery: ice resistance."},
			{id = "gem-emerald-flawless", kind = "item", itemId = 60140, count = 1, cost = 80,
				title = "Flawless Emerald",
				description = "The best emerald. Weapon: dexterity. Armour: evasion. Shield and jewellery: earth resistance."},
			{id = "gem-topaz-flawless", kind = "item", itemId = 60143, count = 1, cost = 80,
				title = "Flawless Topaz",
				description = "The best topaz. Weapon: attack speed. Armour: energy shield. Shield and jewellery: energy resistance."},
			{id = "gem-amethyst-flawless", kind = "item", itemId = 60146, count = 1, cost = 80,
				title = "Flawless Amethyst",
				description = "The best amethyst. Weapon: strength. Armour: armor. Shield and jewellery: death resistance."},
			{id = "gem-diamond-flawless", kind = "item", itemId = 60149, count = 1, cost = 80,
				title = "Flawless Diamond",
				description = "The best diamond. Weapon: accuracy. Armour: physical resistance. Shield and jewellery: holy resistance."},
		},
	},
	{
		name = "Mounts",
		icon = {looktype = 368},
		offers = {
			{id = "mount-widow-queen", kind = "mount", mount = 1, looktype = 368, cost = 200,
				title = "Widow Queen",
				description = "A mount for this character. Riding a mount requires a Premium Account."},
			{id = "mount-racing-bird", kind = "mount", mount = 2, looktype = 369, cost = 200,
				title = "Racing Bird",
				description = "A mount for this character. Riding a mount requires a Premium Account."},
			{id = "mount-war-bear", kind = "mount", mount = 3, looktype = 370, cost = 200,
				title = "War Bear",
				description = "A mount for this character. Riding a mount requires a Premium Account."},
			{id = "mount-black-sheep", kind = "mount", mount = 4, looktype = 371, cost = 200,
				title = "Black Sheep",
				description = "A mount for this character. Riding a mount requires a Premium Account."},
			{id = "mount-midnight-panther", kind = "mount", mount = 5, looktype = 372, cost = 200,
				title = "Midnight Panther",
				description = "A mount for this character. Riding a mount requires a Premium Account."},
			{id = "mount-draptor", kind = "mount", mount = 6, looktype = 373, cost = 200,
				title = "Draptor",
				description = "A mount for this character. Riding a mount requires a Premium Account."},
		},
	},
	{
		name = "Pets",
		icon = {looktype = 10643},
		offers = {
			{id = "pet-little-star", kind = "pet", pet = 1, cost = 150,
				title = "Little Star",
				description = "A flying pet for this character. Choose it with Set Pet in your character menu."},
			{id = "pet-owlet", kind = "pet", pet = 2, cost = 150,
				title = "Owlet",
				description = "A flying pet for this character. Choose it with Set Pet in your character menu."},
			{id = "pet-dusk-bat", kind = "pet", pet = 3, cost = 150,
				title = "Dusk Bat",
				description = "A flying pet for this character. Choose it with Set Pet in your character menu."},
			{id = "pet-rose-kitsune", kind = "pet", pet = 4, cost = 150,
				title = "Rose Kitsune",
				description = "A flying pet for this character. Choose it with Set Pet in your character menu."},
			{id = "pet-dawn-phoenix", kind = "pet", pet = 5, cost = 150,
				title = "Dawn Phoenix",
				description = "A flying pet for this character. Choose it with Set Pet in your character menu."},
			{id = "pet-ember-phoenix", kind = "pet", pet = 6, cost = 150,
				title = "Ember Phoenix",
				description = "A flying pet for this character. Choose it with Set Pet in your character menu."},
			{id = "pet-dusk-kitsune", kind = "pet", pet = 7, cost = 150,
				title = "Dusk Kitsune",
				description = "A flying pet for this character. Choose it with Set Pet in your character menu."},
			{id = "pet-azure-faerie-dragon", kind = "pet", pet = 8, cost = 150,
				title = "Azure Faerie Dragon",
				description = "A flying pet for this character. Choose it with Set Pet in your character menu."},
			{id = "pet-emerald-faerie-dragon", kind = "pet", pet = 9, cost = 150,
				title = "Emerald Faerie Dragon",
				description = "A flying pet for this character. Choose it with Set Pet in your character menu."},
			{id = "pet-thorn-wisp", kind = "pet", pet = 10, cost = 150,
				title = "Thorn Wisp",
				description = "A flying pet for this character. Choose it with Set Pet in your character menu."},
			{id = "pet-void-drake", kind = "pet", pet = 11, cost = 150,
				title = "Void Drake",
				description = "A flying pet for this character. Choose it with Set Pet in your character menu."},
			{id = "pet-abyss-drake", kind = "pet", pet = 12, cost = 150,
				title = "Abyss Drake",
				description = "A flying pet for this character. Choose it with Set Pet in your character menu."},
			{id = "pet-golden-griffin", kind = "pet", pet = 13, cost = 150,
				title = "Golden Griffin",
				description = "A flying pet for this character. Choose it with Set Pet in your character menu."},
			{id = "pet-crimson-griffin", kind = "pet", pet = 14, cost = 150,
				title = "Crimson Griffin",
				description = "A flying pet for this character. Choose it with Set Pet in your character menu."},
			{id = "pet-snow-cloud", kind = "pet", pet = 15, cost = 150,
				title = "Snow Cloud",
				description = "A flying pet for this character. Choose it with Set Pet in your character menu."},
			{id = "pet-frost-cloud", kind = "pet", pet = 16, cost = 150,
				title = "Frost Cloud",
				description = "A flying pet for this character. Choose it with Set Pet in your character menu."},
			{id = "pet-frost-fairy", kind = "pet", pet = 17, cost = 150,
				title = "Frost Fairy",
				description = "A flying pet for this character. Choose it with Set Pet in your character menu."},
			{id = "pet-sun-fairy", kind = "pet", pet = 18, cost = 150,
				title = "Sun Fairy",
				description = "A flying pet for this character. Choose it with Set Pet in your character menu."},
			{id = "pet-mist-spirit", kind = "pet", pet = 19, cost = 150,
				title = "Mist Spirit",
				description = "A flying pet for this character. Choose it with Set Pet in your character menu."},
			{id = "pet-ember-spirit", kind = "pet", pet = 20, cost = 150,
				title = "Ember Spirit",
				description = "A flying pet for this character. Choose it with Set Pet in your character menu."},
		},
	},
	{
		name = "Account",
		icon = {item = 16101},
		offers = {
			{id = "account-premium-30", kind = "premium", days = 30, icon = 16101, cost = 150,
				title = "Premium Account (30 days)",
				description = "Adds 30 days of Premium to your whole account. Needed to ride mounts and to create market offers."},
		},
	},
}
