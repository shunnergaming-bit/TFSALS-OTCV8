// Copyright 2023 The Forgotten Server Authors. All rights reserved.
// Use of this source code is governed by the GPL-2.0 License that can be found in the LICENSE file.

#ifndef FS_CONST_H
#define FS_CONST_H

// Rozmiar bufora jednej wiadomosci (NetworkMessage, OutputMessage). Do 26.11.2026 bylo 24590 -
// wartosc dla widoku 18x14. Serwer jest OTCv8-only z widokiem 32x22 (map.h), czyli pelny opis mapy
// (pakiet 0x64, do 8 pieter) ma 2,8 raza wiecej kratek: w gestych, wielopietrowych rejonach nie
// miescil sie w wiadomosci i byl po cichu odrzucany ("Dropped an oversized packet 0x64") - postac
// zalogowana w takim miejscu nie widziala mapy (audyt, znalezisko 02-01). 65500 to gorna granica:
// naglowek dlugosci pakietu ma 16 bitow, a NetworkMessage::MsgSize_t to uint16_t.
//
// UWAGA: NetworkMessage lezy na STOSIE funkcji wysylajacych, czasem dwie naraz (sendAddCreature
// -> sendMapDescription). Na Alpine (musl) watek ma domyslnie ok. 131 kB stosu, wiec ta stala
// wymaga powiekszenia stosu watkow - robi to raiseDefaultThreadStack() w otserv.cpp, przed
// startem dispatchera. Nie podnosic jednego bez drugiego.
static constexpr int32_t NETWORKMESSAGE_MAXSIZE = 65500;
// Pakiety OD klienta zostaja przy dawnym limicie: zaden prawdziwy klient nie wysyla wiekszych,
// a kazde polaczenie trzyma wlasny bufor.
static constexpr int32_t NETWORKMESSAGE_INCOMING_MAXSIZE = 24590;
// Stos kazdego watku tworzonego po starcie (dispatcher, scheduler, zadania bazy).
static constexpr size_t THREAD_STACK_SIZE = 8 * 1024 * 1024;
static_assert(NETWORKMESSAGE_MAXSIZE <= 65535 - 16, "dlugosc pakietu miesci sie w 16 bitach");

// Market, "pokaz wszystkie oferty" (pakiet 0xF5 z id 0): jedno zadanie to zapytanie SQL w watku gry,
// do 500 odtworzonych przedmiotow i ok. 50 pakietow, a jedynym limitem bylo 25 pakietow/s
// (audyt 26.11.2026, znalezisko 02-03). Kubelek na gracza: seria MARKET_BROWSE_ALL_BURST zadan
// (klient po jednej akcji gracza potrafi poprosic o liste dwa razy), potem jedno na
// MARKET_BROWSE_ALL_INTERVAL ms.
static constexpr int32_t MARKET_BROWSE_ALL_BURST = 4;
static constexpr int64_t MARKET_BROWSE_ALL_INTERVAL = 2000;
static_assert(THREAD_STACK_SIZE >= static_cast<size_t>(NETWORKMESSAGE_MAXSIZE) * 16, "stos watku musi pomiescic kilka wiadomosci naraz");

// OTCv8: klucz liczbowy ramki w GameItemCustomAttributes (bez cen).
static constexpr uint16_t ITEM_FRAME_ATTRIBUTE = 1;
static constexpr uint8_t GAME_ITEM_CUSTOM_ATTRIBUTES = 126;

// OTCv8: GameWingsAndAura. Z ta flaga klient czyta i wysyla w kazdym outficie dwa pola U16
// (wings, aura) po moncie, a w oknie outfitow listy skrzydel i aur. Serwer wlacza ja klientowi
// sam, pakietem 0x43 na poczatku logowania (ProtocolGame::sendClientFeatures) - NIE wolno jej
// wlaczac w features.lua klienta, bo wtedy klient i serwer musialyby wejsc co do sekundy razem.
static constexpr uint8_t GAME_WINGS_AND_AURA = 104;
// Efekty (> 255) i pociski (> 255) ida jako U16 - klient wlacza to dopiero na pakiet 0x43
// z serwera (ProtocolGame::sendClientFeatures), tak jak aury. Numery = Otc::GameFeature. notes/23.
static constexpr uint8_t GAME_MAGIC_EFFECT_U16 = 16;
static constexpr uint8_t GAME_DISTANCE_EFFECT_U16 = 77;

// Aury gracza siedza w player_storage (bez zmian schematu bazy, notes/22-aury-i-sztandary.md):
//   PSTRG_AURA_CURRENT            = id (z auras.xml) noszonej aury, brak albo 0 = bez aury
//   PSTRG_AURA_UNLOCK_BASE + id   = 1, gdy gracz ma aure o tym id odblokowana
// Zakres 70000..70999 jest zajety w data/lib/core/storages.lua - nie uzywac go w skryptach.
static constexpr uint32_t PSTRG_AURA_CURRENT = 70000;
static constexpr uint32_t PSTRG_AURA_UNLOCK_BASE = 70000;
static constexpr uint16_t AURA_MAX_ID = 999;

// Efekty runiczne (notes/24-efekty-runiczne.md): warstwy obrazkow i efektow, ktore klient rysuje
// pod i nad postacia. Id efektu (1..999) pochodzi z data/lib/core/runeeffects.lua i idzie w outficie
// jako OSTATNIE pole - ale tylko do klientow z buildem >= CLIENT_BUILD_RUNE_EFFECTS, bo starszy exe
// tego pola nie zna i rozjechalby mu sie kazdy pakiet z outfitem.
// Build klienta = U16 po znaczniku "OTCv8" w pakiecie logowania minus CLIENT_BUILD_BASE
// (klient: ProtocolGame::sendLoginPacket; "3.2" -> 320, build 1 -> 321).
// Stan gracza w player_storage, zakres 71000..71999 (zajety w data/lib/core/storages.lua):
//   PSTRG_RUNE_EFFECT_CURRENT           = noszony efekt, brak albo 0 = bez efektu
//   PSTRG_RUNE_EFFECT_UNLOCK_BASE + id  = 1, gdy gracz ma efekt o tym id
static constexpr uint8_t GAME_RUNE_EFFECTS = 128;
static constexpr uint16_t CLIENT_BUILD_BASE = 320;
static constexpr uint16_t CLIENT_BUILD_RUNE_EFFECTS = 1;
// Id czaru w pakiecie cooldownu 0xA4 jako U16 (bylo U8, max 255 - za malo na 324 czary drzewek).
// Flage GameSpellIdU16 (129) serwer wlacza pakietem 0x43 tylko klientom z buildem >= 2;
// starszy exe dostaje U8 i nie dostaje cooldownow czarow o id > 255. notes/28-czary-profesji.md
static constexpr uint8_t GAME_SPELL_ID_U16 = 129;
static constexpr uint16_t CLIENT_BUILD_SPELL_ID_U16 = 2;
static constexpr uint32_t PSTRG_RUNE_EFFECT_CURRENT = 71000;
static constexpr uint32_t PSTRG_RUNE_EFFECT_UNLOCK_BASE = 71000;
static constexpr uint16_t RUNE_EFFECT_MAX_ID = 999;

enum MagicEffectClasses : uint16_t {
	CONST_ME_NONE,

	CONST_ME_DRAWBLOOD = 1,
	CONST_ME_LOSEENERGY = 2,
	CONST_ME_POFF = 3,
	CONST_ME_BLOCKHIT = 4,
	CONST_ME_EXPLOSIONAREA = 5,
	CONST_ME_EXPLOSIONHIT = 6,
	CONST_ME_FIREAREA = 7,
	CONST_ME_YELLOW_RINGS = 8,
	CONST_ME_GREEN_RINGS = 9,
	CONST_ME_HITAREA = 10,
	CONST_ME_TELEPORT = 11,
	CONST_ME_ENERGYHIT = 12,
	CONST_ME_MAGIC_BLUE = 13,
	CONST_ME_MAGIC_RED = 14,
	CONST_ME_MAGIC_GREEN = 15,
	CONST_ME_HITBYFIRE = 16,
	CONST_ME_HITBYPOISON = 17,
	CONST_ME_MORTAREA = 18,
	CONST_ME_SOUND_GREEN = 19,
	CONST_ME_SOUND_RED = 20,
	CONST_ME_POISONAREA = 21,
	CONST_ME_SOUND_YELLOW = 22,
	CONST_ME_SOUND_PURPLE = 23,
	CONST_ME_SOUND_BLUE = 24,
	CONST_ME_SOUND_WHITE = 25,
	CONST_ME_BUBBLES = 26,
	CONST_ME_CRAPS = 27,
	CONST_ME_GIFT_WRAPS = 28,
	CONST_ME_FIREWORK_YELLOW = 29,
	CONST_ME_FIREWORK_RED = 30,
	CONST_ME_FIREWORK_BLUE = 31,
	CONST_ME_STUN = 32,
	CONST_ME_SLEEP = 33,
	CONST_ME_WATERCREATURE = 34,
	CONST_ME_GROUNDSHAKER = 35,
	CONST_ME_HEARTS = 36,
	CONST_ME_FIREATTACK = 37,
	CONST_ME_ENERGYAREA = 38,
	CONST_ME_SMALLCLOUDS = 39,
	CONST_ME_HOLYDAMAGE = 40,
	CONST_ME_BIGCLOUDS = 41,
	CONST_ME_ICEAREA = 42,
	CONST_ME_ICETORNADO = 43,
	CONST_ME_ICEATTACK = 44,
	CONST_ME_STONES = 45,
	CONST_ME_SMALLPLANTS = 46,
	CONST_ME_CARNIPHILA = 47,
	CONST_ME_PURPLEENERGY = 48,
	CONST_ME_YELLOWENERGY = 49,
	CONST_ME_HOLYAREA = 50,
	CONST_ME_BIGPLANTS = 51,
	CONST_ME_CAKE = 52,
	CONST_ME_GIANTICE = 53,
	CONST_ME_WATERSPLASH = 54,
	CONST_ME_PLANTATTACK = 55,
	CONST_ME_TUTORIALARROW = 56,
	CONST_ME_TUTORIALSQUARE = 57,
	CONST_ME_MIRRORHORIZONTAL = 58,
	CONST_ME_MIRRORVERTICAL = 59,
	CONST_ME_SKULLHORIZONTAL = 60,
	CONST_ME_SKULLVERTICAL = 61,
	CONST_ME_ASSASSIN = 62,
	CONST_ME_STEPSHORIZONTAL = 63,
	CONST_ME_BLOODYSTEPS = 64,
	CONST_ME_STEPSVERTICAL = 65,
	CONST_ME_YALAHARIGHOST = 66,
	CONST_ME_BATS = 67,
	CONST_ME_SMOKE = 68,
	CONST_ME_INSECTS = 69,
	CONST_ME_DRAGONHEAD = 70,
	CONST_ME_ORCSHAMAN = 71,
	CONST_ME_ORCSHAMAN_FIRE = 72,
	CONST_ME_THUNDER = 73,
	CONST_ME_FERUMBRAS = 74,
	CONST_ME_CONFETTI_HORIZONTAL = 75,
	CONST_ME_CONFETTI_VERTICAL = 76,
	// 77-157 are empty
	CONST_ME_BLACKSMOKE = 158,
	// 159-166 are empty
	CONST_ME_REDSMOKE = 167,
	CONST_ME_YELLOWSMOKE = 168,
	CONST_ME_GREENSMOKE = 169,
	CONST_ME_PURPLESMOKE = 170,
	CONST_ME_EARLY_THUNDER = 171,
	CONST_ME_RAGIAZ_BONECAPSULE = 172,
	CONST_ME_CRITICAL_DAMAGE = 173,
	// UROBOROUS: krytyczne leczenie (Game::combatChangeHealth); efekt z paczki, wybor usera 24.11.2026
	CONST_ME_CRITICAL_HEAL = 341,
	// 174 is empty
	CONST_ME_PLUNGING_FISH = 175,
};

enum ShootType_t : uint16_t {
	CONST_ANI_NONE,

	CONST_ANI_SPEAR = 1,
	CONST_ANI_BOLT = 2,
	CONST_ANI_ARROW = 3,
	CONST_ANI_FIRE = 4,
	CONST_ANI_ENERGY = 5,
	CONST_ANI_POISONARROW = 6,
	CONST_ANI_BURSTARROW = 7,
	CONST_ANI_THROWINGSTAR = 8,
	CONST_ANI_THROWINGKNIFE = 9,
	CONST_ANI_SMALLSTONE = 10,
	CONST_ANI_DEATH = 11,
	CONST_ANI_LARGEROCK = 12,
	CONST_ANI_SNOWBALL = 13,
	CONST_ANI_POWERBOLT = 14,
	CONST_ANI_POISON = 15,
	CONST_ANI_INFERNALBOLT = 16,
	CONST_ANI_HUNTINGSPEAR = 17,
	CONST_ANI_ENCHANTEDSPEAR = 18,
	CONST_ANI_REDSTAR = 19,
	CONST_ANI_GREENSTAR = 20,
	CONST_ANI_ROYALSPEAR = 21,
	CONST_ANI_SNIPERARROW = 22,
	CONST_ANI_ONYXARROW = 23,
	CONST_ANI_PIERCINGBOLT = 24,
	CONST_ANI_WHIRLWINDSWORD = 25,
	CONST_ANI_WHIRLWINDAXE = 26,
	CONST_ANI_WHIRLWINDCLUB = 27,
	CONST_ANI_ETHEREALSPEAR = 28,
	CONST_ANI_ICE = 29,
	CONST_ANI_EARTH = 30,
	CONST_ANI_HOLY = 31,
	CONST_ANI_SUDDENDEATH = 32,
	CONST_ANI_FLASHARROW = 33,
	CONST_ANI_FLAMMINGARROW = 34,
	CONST_ANI_SHIVERARROW = 35,
	CONST_ANI_ENERGYBALL = 36,
	CONST_ANI_SMALLICE = 37,
	CONST_ANI_SMALLHOLY = 38,
	CONST_ANI_SMALLEARTH = 39,
	CONST_ANI_EARTHARROW = 40,
	CONST_ANI_EXPLOSION = 41,
	CONST_ANI_CAKE = 42,

	CONST_ANI_TARSALARROW = 44,
	CONST_ANI_VORTEXBOLT = 45,

	CONST_ANI_PRISMATICBOLT = 48,
	CONST_ANI_CRYSTALLINEARROW = 49,
	CONST_ANI_DRILLBOLT = 50,
	CONST_ANI_ENVENOMEDARROW = 51,

	CONST_ANI_GLOOTHSPEAR = 53,
	CONST_ANI_SIMPLEARROW = 54,

	// for internal use, don't send to client
	CONST_ANI_WEAPONTYPE = 0xFFFE, // "pocisk wg broni" - poza zakresem missile'i; do 21.11.2026 bylo 0xFE,
	                              // a 254 to od paczki Honey prawdziwy missile (notes/23)
};

enum SpeakClasses : uint8_t {
	TALKTYPE_SAY = 1,
	TALKTYPE_WHISPER = 2,
	TALKTYPE_YELL = 3,
	TALKTYPE_PRIVATE_FROM = 4,
	TALKTYPE_PRIVATE_TO = 5,
	TALKTYPE_CHANNEL_Y = 7,
	TALKTYPE_CHANNEL_O = 8,
	TALKTYPE_PRIVATE_NP = 10,
	TALKTYPE_PRIVATE_PN = 12,
	TALKTYPE_BROADCAST = 13,
	TALKTYPE_CHANNEL_R1 = 14, //red - #c text
	TALKTYPE_PRIVATE_RED_FROM = 15, //@name@text
	TALKTYPE_PRIVATE_RED_TO = 16, //@name@text
	TALKTYPE_MONSTER_SAY = 36,
	TALKTYPE_MONSTER_YELL = 37,
};

enum MessageClasses : uint8_t {
	MESSAGE_STATUS_CONSOLE_BLUE = 4, /*FIXME Blue message in the console*/

	MESSAGE_STATUS_CONSOLE_RED = 13, /*Red message in the console*/

	MESSAGE_STATUS_DEFAULT = 17, /*White message at the bottom of the game window and in the console*/
	MESSAGE_STATUS_WARNING = 18, /*Red message in game window and in the console*/
	MESSAGE_EVENT_ADVANCE = 19, /*White message in game window and in the console*/

	MESSAGE_STATUS_SMALL = 21, /*White message at the bottom of the game window"*/
	MESSAGE_INFO_DESCR = 22, /*Green message in game window and in the console*/
	MESSAGE_DAMAGE_DEALT = 23,
	MESSAGE_DAMAGE_RECEIVED = 24,
	MESSAGE_HEALED = 25,
	MESSAGE_EXPERIENCE = 26,
	MESSAGE_DAMAGE_OTHERS = 27,
	MESSAGE_HEALED_OTHERS = 28,
	MESSAGE_EXPERIENCE_OTHERS = 29,
	MESSAGE_EVENT_DEFAULT = 30, /*White message at the bottom of the game window and in the console*/
	MESSAGE_LOOT = 31,

	MESSAGE_GUILD = 33, /*White message in channel (+ channelId)*/
	MESSAGE_PARTY_MANAGEMENT = 34, /*White message in channel (+ channelId)*/
	MESSAGE_PARTY = 35, /*White message in channel (+ channelId)*/
	MESSAGE_EVENT_ORANGE = 36, /*Orange message in the console*/
	MESSAGE_STATUS_CONSOLE_ORANGE = 37, /*Orange message in the console*/
};

enum FluidColors_t : uint8_t {
	FLUID_EMPTY,
	FLUID_BLUE,
	FLUID_RED,
	FLUID_BROWN,
	FLUID_GREEN,
	FLUID_YELLOW,
	FLUID_WHITE,
	FLUID_PURPLE,
};

enum FluidTypes_t : uint8_t {
	FLUID_NONE = FLUID_EMPTY,
	FLUID_WATER = FLUID_BLUE,
	FLUID_BLOOD = FLUID_RED,
	FLUID_BEER = FLUID_BROWN,
	FLUID_SLIME = FLUID_GREEN,
	FLUID_LEMONADE = FLUID_YELLOW,
	FLUID_MILK = FLUID_WHITE,
	FLUID_MANA = FLUID_PURPLE,

	FLUID_LIFE = FLUID_RED + 8,
	FLUID_OIL = FLUID_BROWN + 8,
	FLUID_URINE = FLUID_YELLOW + 8,
	FLUID_COCONUTMILK = FLUID_WHITE + 8,
	FLUID_WINE = FLUID_PURPLE + 8,

	FLUID_MUD = FLUID_BROWN + 16,
	FLUID_FRUITJUICE = FLUID_YELLOW + 16,

	FLUID_LAVA = FLUID_RED + 24,
	FLUID_RUM = FLUID_BROWN + 24,
	FLUID_SWAMP = FLUID_GREEN + 24,

	FLUID_TEA = FLUID_BROWN + 32,

	FLUID_MEAD = FLUID_BROWN + 40,
};

const uint8_t reverseFluidMap[] = {
	FLUID_EMPTY,
	FLUID_WATER,
	FLUID_MANA,
	FLUID_BEER,
	FLUID_EMPTY,
	FLUID_BLOOD,
	FLUID_SLIME,
	FLUID_EMPTY,
	FLUID_LEMONADE,
	FLUID_MILK,
};

const uint8_t clientToServerFluidMap[] = {
	FLUID_EMPTY,
	FLUID_WATER,
	FLUID_MANA,
	FLUID_BEER,
	FLUID_MUD,
	FLUID_BLOOD,
	FLUID_SLIME,
	FLUID_RUM,
	FLUID_LEMONADE,
	FLUID_MILK,
	FLUID_WINE,
	FLUID_LIFE,
	FLUID_URINE,
	FLUID_OIL,
	FLUID_FRUITJUICE,
	FLUID_COCONUTMILK,
	FLUID_TEA,
	FLUID_MEAD,
};

enum ClientFluidTypes_t : uint8_t {
	CLIENTFLUID_EMPTY = 0,
	CLIENTFLUID_BLUE = 1,
	CLIENTFLUID_PURPLE = 2,
	CLIENTFLUID_BROWN_1 = 3,
	CLIENTFLUID_BROWN_2 = 4,
	CLIENTFLUID_RED = 5,
	CLIENTFLUID_GREEN = 6,
	CLIENTFLUID_BROWN = 7,
	CLIENTFLUID_YELLOW = 8,
	CLIENTFLUID_WHITE = 9,
};

const uint8_t fluidMap[] = {
	CLIENTFLUID_EMPTY,
	CLIENTFLUID_BLUE,
	CLIENTFLUID_RED,
	CLIENTFLUID_BROWN_1,
	CLIENTFLUID_GREEN,
	CLIENTFLUID_YELLOW,
	CLIENTFLUID_WHITE,
	CLIENTFLUID_PURPLE,
};

enum SquareColor_t : uint8_t {
	SQ_COLOR_BLACK = 0,
};

enum TextColor_t : uint8_t {
	TEXTCOLOR_BLUE = 5,
	TEXTCOLOR_LIGHTGREEN = 30,
	TEXTCOLOR_LIGHTBLUE = 35,
	TEXTCOLOR_MAYABLUE = 95,
	TEXTCOLOR_DARKRED = 108,
	TEXTCOLOR_LIGHTGREY = 129,
	TEXTCOLOR_SKYBLUE = 143,
	TEXTCOLOR_PURPLE = 154,
	TEXTCOLOR_ELECTRICPURPLE = 155,
	TEXTCOLOR_RED = 180,
	TEXTCOLOR_PASTELRED = 194,
	TEXTCOLOR_ORANGE = 198,
	TEXTCOLOR_YELLOW = 210,
	TEXTCOLOR_WHITE_EXP = 215,
	TEXTCOLOR_NONE = 255,
};

enum Icons_t {
	ICON_POISON = 1 << 0,
	ICON_BURN = 1 << 1,
	ICON_ENERGY = 1 << 2,
	ICON_DRUNK = 1 << 3,
	ICON_MANASHIELD = 1 << 4,
	ICON_PARALYZE = 1 << 5,
	ICON_HASTE = 1 << 6,
	ICON_SWORDS = 1 << 7,
	ICON_DROWNING = 1 << 8,
	ICON_FREEZING = 1 << 9,
	ICON_DAZZLED = 1 << 10,
	ICON_CURSED = 1 << 11,
	ICON_PARTY_BUFF = 1 << 12,
	ICON_REDSWORDS = 1 << 13,
	ICON_PIGEON = 1 << 14,
	ICON_BLEEDING = 1 << 15,
	ICON_ROOT = 1 << 16,
};

enum WeaponType_t : uint8_t {
	WEAPON_NONE,
	WEAPON_SWORD,
	WEAPON_CLUB,
	WEAPON_AXE,
	WEAPON_SHIELD,
	WEAPON_DISTANCE,
	WEAPON_WAND,
	WEAPON_AMMO,
};

enum Ammo_t : uint8_t {
	AMMO_NONE,
	AMMO_BOLT,
	AMMO_ARROW,
	AMMO_SPEAR,
	AMMO_THROWINGSTAR,
	AMMO_THROWINGKNIFE,
	AMMO_STONE,
	AMMO_SNOWBALL,
};

enum WeaponAction_t : uint8_t {
	WEAPONACTION_NONE,
	WEAPONACTION_REMOVECOUNT,
	WEAPONACTION_REMOVECHARGE,
	WEAPONACTION_MOVE,
};

enum WieldInfo_t {
	WIELDINFO_NONE = 0 << 0,
	WIELDINFO_LEVEL = 1 << 0,
	WIELDINFO_MAGLV = 1 << 1,
	WIELDINFO_VOCREQ = 1 << 2,
	WIELDINFO_PREMIUM = 1 << 3,
};

enum Skulls_t : uint8_t {
	SKULL_NONE = 0,
	SKULL_YELLOW = 1,
	SKULL_GREEN = 2,
	SKULL_WHITE = 3,
	SKULL_RED = 4,
	SKULL_BLACK = 5,
	SKULL_ORANGE = 6,
};

enum PartyShields_t : uint8_t {
	SHIELD_NONE = 0,
	SHIELD_WHITEYELLOW = 1,
	SHIELD_WHITEBLUE = 2,
	SHIELD_BLUE = 3,
	SHIELD_YELLOW = 4,
	SHIELD_BLUE_SHAREDEXP = 5,
	SHIELD_YELLOW_SHAREDEXP = 6,
	SHIELD_BLUE_NOSHAREDEXP_BLINK = 7,
	SHIELD_YELLOW_NOSHAREDEXP_BLINK = 8,
	SHIELD_BLUE_NOSHAREDEXP = 9,
	SHIELD_YELLOW_NOSHAREDEXP = 10,
	SHIELD_GRAY = 11,
};

enum GuildEmblems_t : uint8_t {
	GUILDEMBLEM_NONE = 0,
	GUILDEMBLEM_ALLY = 1,
	GUILDEMBLEM_ENEMY = 2,
	GUILDEMBLEM_NEUTRAL = 3,
	GUILDEMBLEM_MEMBER = 4,
	GUILDEMBLEM_OTHER = 5,
};

enum item_t : uint16_t {
	ITEM_BROWSEFIELD = 460, // for internal use

	ITEM_FIREFIELD_PVP_FULL = 1487,
	ITEM_FIREFIELD_PVP_MEDIUM = 1488,
	ITEM_FIREFIELD_PVP_SMALL = 1489,
	ITEM_FIREFIELD_PERSISTENT_FULL = 1492,
	ITEM_FIREFIELD_PERSISTENT_MEDIUM = 1493,
	ITEM_FIREFIELD_PERSISTENT_SMALL = 1494,
	ITEM_FIREFIELD_NOPVP = 1500,
	ITEM_FIREFIELD_NOPVP_MEDIUM = 1501,

	ITEM_POISONFIELD_PVP = 1490,
	ITEM_POISONFIELD_PERSISTENT = 1496,
	ITEM_POISONFIELD_NOPVP = 1503,

	ITEM_ENERGYFIELD_PVP = 1491,
	ITEM_ENERGYFIELD_PERSISTENT = 1495,
	ITEM_ENERGYFIELD_NOPVP = 1504,

	ITEM_MAGICWALL = 1497,
	ITEM_MAGICWALL_PERSISTENT = 1498,
	ITEM_MAGICWALL_SAFE = 11098,
	ITEM_MAGICWALL_NOPVP = 20669,

	ITEM_WILDGROWTH = 1499,
	ITEM_WILDGROWTH_PERSISTENT = 2721,
	ITEM_WILDGROWTH_SAFE = 11099,
	ITEM_WILDGROWTH_NOPVP = 20670,

	ITEM_BAG = 1987,
	ITEM_SHOPPING_BAG = 23782,

	ITEM_GOLD_COIN = 2148,
	ITEM_PLATINUM_COIN = 2152,
	ITEM_CRYSTAL_COIN = 2160,
	ITEM_STORE_COIN = 24774, // in-game store currency

	ITEM_DEPOT = 2594,
	ITEM_LOCKER = 2589,
	ITEM_INBOX = 14404,
	ITEM_MARKET = 14405,
	ITEM_STORE_INBOX = 26052,
	ITEM_DEPOT_BOX_I = 25453,
	ITEM_DEPOT_BOX_II = 25454,
	ITEM_DEPOT_BOX_III = 25455,
	ITEM_DEPOT_BOX_IV = 25456,
	ITEM_DEPOT_BOX_V = 25457,
	ITEM_DEPOT_BOX_VI = 25458,
	ITEM_DEPOT_BOX_VII = 25459,
	ITEM_DEPOT_BOX_VIII = 25460,
	ITEM_DEPOT_BOX_IX = 25461,
	ITEM_DEPOT_BOX_X = 25462,
	ITEM_DEPOT_BOX_XI = 25463,
	ITEM_DEPOT_BOX_XII = 25464,
	ITEM_DEPOT_BOX_XIII = 25465,
	ITEM_DEPOT_BOX_XIV = 25466,
	ITEM_DEPOT_BOX_XV = 25467,
	ITEM_DEPOT_BOX_XVI = 25468,
	ITEM_DEPOT_BOX_XVII = 25469,

	ITEM_MALE_CORPSE = 3058,
	ITEM_FEMALE_CORPSE = 3065,

	ITEM_FULLSPLASH = 2016,
	ITEM_SMALLSPLASH = 2019,

	ITEM_PARCEL = 2595,
	ITEM_LETTER = 2597,
	ITEM_LETTER_STAMPED = 2598,
	ITEM_LABEL = 2599,

	ITEM_AMULETOFLOSS = 2173,

	ITEM_DOCUMENT_RO = 1968, //read-only
};

enum PlayerFlags : uint64_t {
	PlayerFlag_CannotUseCombat = 1 << 0,
	PlayerFlag_CannotAttackPlayer = 1 << 1,
	PlayerFlag_CannotAttackMonster = 1 << 2,
	PlayerFlag_CannotBeAttacked = 1 << 3,
	PlayerFlag_CanConvinceAll = 1 << 4,
	PlayerFlag_CanSummonAll = 1 << 5,
	PlayerFlag_CanIllusionAll = 1 << 6,
	PlayerFlag_CanSenseInvisibility = 1 << 7,
	PlayerFlag_IgnoredByMonsters = 1 << 8,
	PlayerFlag_NotGainInFight = 1 << 9,
	PlayerFlag_HasInfiniteMana = 1 << 10,
	PlayerFlag_HasInfiniteSoul = 1 << 11,
	PlayerFlag_HasNoExhaustion = 1 << 12,
	PlayerFlag_CannotUseSpells = 1 << 13,
	PlayerFlag_CannotPickupItem = 1 << 14,
	PlayerFlag_CanAlwaysLogin = 1 << 15,
	PlayerFlag_CanBroadcast = 1 << 16,
	PlayerFlag_CanEditHouses = 1 << 17,
	PlayerFlag_CannotBeBanned = 1 << 18,
	PlayerFlag_CannotBePushed = 1 << 19,
	PlayerFlag_HasInfiniteCapacity = 1 << 20,
	PlayerFlag_CanPushAllCreatures = 1 << 21,
	PlayerFlag_CanTalkRedPrivate = 1 << 22,
	PlayerFlag_CanTalkRedChannel = 1 << 23,
	PlayerFlag_TalkOrangeHelpChannel = 1 << 24,
	PlayerFlag_NotGainExperience = 1 << 25,
	PlayerFlag_NotGainMana = 1 << 26,
	PlayerFlag_NotGainHealth = 1 << 27,
	PlayerFlag_NotGainSkill = 1 << 28,
	PlayerFlag_SetMaxSpeed = 1 << 29,
	PlayerFlag_SpecialVIP = 1 << 30,
	PlayerFlag_NotGenerateLoot = static_cast<uint64_t>(1) << 31,
	// PlayerFlag with exponent 32 existed but was deprecated (feature dropped from client).
	PlayerFlag_IgnoreProtectionZone = static_cast<uint64_t>(1) << 33,
	PlayerFlag_IgnoreSpellCheck = static_cast<uint64_t>(1) << 34,
	PlayerFlag_IgnoreWeaponCheck = static_cast<uint64_t>(1) << 35,
	PlayerFlag_CannotBeMuted = static_cast<uint64_t>(1) << 36,
	PlayerFlag_IsAlwaysPremium = static_cast<uint64_t>(1) << 37,
	PlayerFlag_IgnoreYellCheck = static_cast<uint64_t>(1) << 38,
	PlayerFlag_IgnoreSendPrivateCheck = static_cast<uint64_t>(1) << 39
};

enum ReloadTypes_t : uint8_t {
	RELOAD_TYPE_ALL,
	RELOAD_TYPE_ACTIONS,
	RELOAD_TYPE_CHAT,
	RELOAD_TYPE_CONFIG,
	RELOAD_TYPE_CREATURESCRIPTS,
	RELOAD_TYPE_EVENTS,
	RELOAD_TYPE_GLOBAL,
	RELOAD_TYPE_GLOBALEVENTS,
	RELOAD_TYPE_ITEMS,
	RELOAD_TYPE_MONSTERS,
	RELOAD_TYPE_MOUNTS,
	RELOAD_TYPE_MOVEMENTS,
	RELOAD_TYPE_NPCS,
	RELOAD_TYPE_QUESTS,
	RELOAD_TYPE_SCRIPTS,
	RELOAD_TYPE_SPELLS,
	RELOAD_TYPE_TALKACTIONS,
	RELOAD_TYPE_WEAPONS,
	RELOAD_TYPE_AURAS, // dopisane na koncu, zeby nie przesuwac starszych wartosci
};

// System armoru: armor redukuje obrazenia procentowo, nie przez odejmowanie.
// 1 punkt armoru = 0.01% redukcji (0.0001), czyli 100 armoru = 1%.
static constexpr double ARMOR_REDUCTION_PER_POINT = 0.0001;
// Gorny limit redukcji pochodzacej z samego armoru, zeby duze wartosci
// nie dawaly pelnej nietykalnosci. 0.80 = maksymalnie 80% (sufit przy 8000 armoru).
static constexpr double ARMOR_REDUCTION_MAX = 0.80;

// Unik jak w PoE: celnosc atakujacego kontra unik broniacego.
//
//   szansa_trafienia = acc / (acc + (evasion / 4) ^ 0.8)
//
// Liczby sa z oryginalu, razem z sufitem i podloga - dzieki temu ani pelny unik nie
// daje nietykalnosci, ani zerowy nie gwarantuje trafienia.
static constexpr double EVASION_DIVISOR = 4.0;
static constexpr double EVASION_EXPONENT = 0.8;
static constexpr double HIT_CHANCE_MAX = 0.95;
static constexpr double HIT_CHANCE_MIN = 0.05;

// Celnosc gracza: baza plus Dexterity, do tego przedmioty i drzewko.
static constexpr int32_t ACCURACY_BASE = 200;
static constexpr int32_t ACCURACY_PER_DEXTERITY = 2;

// Potwory nie maja wlasnej celnosci w XML-ach, wiec wszystkie bija z ta sama.
// Ich unik bierze sie z dotychczasowego, martwego atrybutu "defense" - patrz
// Monster::getEvasion.
static constexpr int32_t MONSTER_BASE_ACCURACY = 400;

// Sufit szansy na blok. Blok zeruje caly cios, wiec bez sufitu wystarczyloby
// nazbierac 100% i stac sie nietykalnym.
static constexpr int32_t BLOCK_CHANCE_MAX = 75;

// Sufit sumy konwersji obrazen fizycznych na zywioly. 100% znaczy, ze cios fizyczny
// znika do zera - wiecej nie ma sensu i tylko zabieraloby obrazenia.
static constexpr int32_t CONVERSION_MAX = 100;

// Sufit odpornosci pochodzacych z drzewka Fate. Odpornosci w drzewku sumuja sie do
// kilkuset procent, wiec bez tego dalo by sie wyklikac pelna nietykalnosc na zywiol -
// a zadna inna mechanika tego nie ogranicza. Tyle samo, ile wynosi sufit w PoE.
// Odpornosci z ekwipunku licza sie osobno i tego limitu nie dotykaja.
static constexpr int16_t FATE_RESISTANCE_MAX = 75;

// Obrazenia fizyczne bronia liczone jak w PoE:
//
//   trafienie = losowa_z_przedzialu(min, max) * (1 + increased / 100) * mnoznik_wokacji
//
// Bron ma wlasny przedzial obrazen (attackmin/attackmax w items.xml), a nie jedna liczbe.
// Losowanie jest ROWNOMIERNE - nie ma juz tibiowego "od zera do maksimum", wiec slabe
// trafienie to dolny koniec widelek, a nie zero.
//
// Procenty "increased" sumuja sie addytywnie (staty gracza + afiksy) i mnoza dopiero
// wylosowana wartosc. Mnozniki wokacji dzialaja osobno, jak "more" w PoE.
//
// Skalowanie ze statow: w PoE 5 Strength daje +1% increased melee physical damage.
// Ten sam wzor stosujemy do Dexterity dla broni dystansowej - u nas Dexterity opisuje
// wprost "raises the damage of ranged weapons" (data/lib/core/skillpoints.lua).
static constexpr int32_t STRENGTH_PER_DAMAGE_PERCENT = 5;
static constexpr int32_t DEXTERITY_PER_DAMAGE_PERCENT = 5;
// Dolny sufit mnoznika, zeby ujemne "increased" nie odwrocilo obrazen.
static constexpr int32_t DAMAGE_INCREASE_MIN_PERCENT = -100;
// Przedzial walki gola reka - ten sam po stronie zadawania obrazen (Weapon::useFist)
// i po stronie okna statystyk (Player::getAttackValue), zeby okno nie klamalo.
static constexpr int32_t UNARMED_DAMAGE_MIN = 1;
static constexpr int32_t UNARMED_DAMAGE_MAX = 7;

// Special skille (szansa i wielkosc krytyka, life/mana leech) maja JEDNA jednostke:
// setne procenta, czyli 10000 = 100%. W tej skali sa zapisane wartosci w items.xml
// (criticalhitchance 1000 = 10%, lifeleechamount 1800 = 18%). Drzewko Fate opisuje
// bonusy w pelnych procentach, wiec przelicza je na granicy (CREED.specialScale
// w data/lib/core/creed.lua). Do klienta ida pelne procenty (ProtocolGame::AddPlayerSkills).
// Wczesniej kazda sciezka w combat.cpp dzielila po swojemu (100 albo 10000) i szansa
// byla porownywana z 1-100, wiec przedmiot z chance 1000 dawal pewnego krytyka.
static constexpr int32_t SPECIAL_SKILL_FULL = 10000;

static constexpr int32_t CHANNEL_GUILD = 0x00;
static constexpr int32_t CHANNEL_PARTY = 0x01;
static constexpr int32_t CHANNEL_PRIVATE = 0xFFFF;

//Reserved player storage key ranges;
//[10000000 - 20000000];
static constexpr int32_t PSTRG_RESERVED_RANGE_START = 10000000;
static constexpr int32_t PSTRG_RESERVED_RANGE_SIZE = 10000000;

#define IS_IN_KEYRANGE(key, range) (key >= PSTRG_##range##_START && ((key - PSTRG_##range##_START) <= PSTRG_##range##_SIZE))

#endif // FS_CONST_H
