--[[
Reserved storage ranges:
- 300000 to 301000+ reserved for achievements
- 20000 to 21000+ reserved for achievement progress
- 10000000 to 20000000 reserved for outfits and mounts on source
- 70000 to 70999 reserved for outfit auras on source (PSTRG_AURA_* in server/src/const.h):
  70000 = id of the worn aura, 70000 + id (1..999) = aura unlocked
- 71000 to 71999 reserved for rune effects (PSTRG_RUNE_EFFECT_* in server/src/const.h, lib/core/runeeffects.lua):
  71000 = id of the worn rune effect, 71000 + id (1..999) = rune effect unlocked
- 72000 to 72999 reserved for pets (lib/core/pets.lua):
  72000 = id of the worn pet, 72000 + id (1..999) = pet unlocked
- 73000 to 73099 reserved for pet settings (lib/core/pets.lua):
  73000 = autoloot enabled, 73001 = autoloot minimum rarity, 73002 = autoloot item kinds (bit mask)
- 40000 to 47115 reserved for Fate nodes (lib/core/creed.lua: CREED.nodeStorageBase + node id;
  ids from lib/core/fate.lua end at 7115)
- 47116 to 49999 RETIRED: spell trees used 47000 + spell id until 26.11.2026 and overlapped the Fate
  nodes above (audit finding 04-01). Values are moved at login by lib/core/storage_migration.lua,
  but a character that has not logged in since still holds them. Do not reuse these numbers, and
  do not give a Fate node an id above 7115 without reading that file first.
- 74000 to 76999 reserved for spell trees (lib/core/spelltree.lua):
  74000 = chosen tree (1..3), 74000 + spell id (101..2712) = points in the spell
- 77000 to 77099 reserved for the Ranger companion (lib/core/spells_ranger.lua):
  77000 = growth, 77001 = called. Until 26.11.2026 these were 72400/72401, inside the pet range (finding 09-04).

The machine-readable copy of this list is PlayerStorageRanges below; tests/storage_ranges.lua checks
that no two ranges overlap and that every module constant sits inside its own range.
]]--

AccountStorageKeys = {
}

GlobalStorageKeys = {
	cobraBastionFlask = 30000,
}

PlayerStorageKeys = {
	-- Aury outfitu: zakres 70000..70999 obsluguje silnik (player:addAura/removeAura/hasAura).
	-- Skrypty moga czytac, ale pisac tylko przez API - patrz notes/22-aury-i-sztandary.md.
	outfitAuraCurrent = 70000,
	annihilatorReward = 30015,
	delayLargeSeaShell = 30019,
	firstRod = 30020,
	delayWallMirror = 30021,
	madSheepSummon = 30023,
	crateUsable = 30024,
	afflictedOutfit = 30026,
	afflictedPlagueMask = 30027,
	afflictedPlagueBell = 30028,
	nailCaseUseCount = 30031,
	swampDigging = 30032,
	insectoidCell = 30033,
	-- empty: 30034
	mutatedPumpkin = 30035,
	skillPoints = 30040,
	skillPointsLevel = 30041,
	creedPoints = 30042,      -- pula "passive" drzewka Creed
	creedPointsLevel = 30043,
	creedTalentPoints = 30049,      -- pula "talent" (galezie podklas)
	creedTalentPointsLevel = 30050,
	creedFateMigration = 30051, -- one-time legacy passive -> talent accounting
	creedPointsSpent = 30052,       -- ile punktow "passive" faktycznie wydano (zwrot przy resecie)
	creedTalentPointsSpent = 30053, -- to samo dla puli "talent"
	respawnFullVitals = 30054,      -- po smierci: nastepne logowanie oddaje pelne hp/mane
	scrap = 30044,
	spirit = 30045,
	vitality = 30048,
	skillPointsRefund = 30046,
	skillPointsRebase = 30047,
	wolfGuardState = 30060,         -- misja straznika (lib/core/wolf_guard.lua): 1 = przyjeta, 2 = ukonczona
	wolfGuardKills = 30061,         -- ile wilkow zabito w ramach misji
	gateGuardHadwin = 30062,        -- straznik Hadwin (lib/core/gate_guards.lua): 1 = wolno przejsc
	collectMoonFlowerState = 30063, -- misja zbierania (lib/core/collect_missions.lua): 1 = przyjeta, 2 = ukonczona
	collectMoonFlowerCount = 30064, -- ile sztuk juz oddano
	collectLeavesState = 30065,     -- druga misja Selene (some leaves): 1 = przyjeta, 2 = ukonczona
	collectLeavesCount = 30066,
	firstLoginPending = 30067,      -- pierwsze logowanie (first_items.lua, login.lua): 0 = przedmioty i powitanie do wydania, 1 = wydane
	storageMigration2026 = 30068,   -- lib/core/storage_migration.lua: 1 = numery drzewek czarow i towarzysza Rangera przeniesione
	achievementsBase = 300000,
	achievementsCounter = 20000,
}

-- Rejestr zakresow storage gracza (audyt 26.11.2026, znalezisko 17-03). Kazdy modul, ktory trzyma
-- numery poza PlayerStorageKeys, ma tu swoj wiersz: {nazwa, pierwszy, ostatni, wlasciciel}.
-- Nowy zakres dopisuje sie TUTAJ, zanim powstanie kod - tests/storage_ranges.lua nie przepusci
-- dwoch zakresow, ktore sie przecinaja (tak powstala kolizja Fate i drzewek czarow).
PlayerStorageRanges = {
	{"tutorial quests", 1001, 1003, "creaturescripts/scripts/login.lua, scripts/movements/tutorial_quests.lua"},
	{"report cooldown (Znote)", 6708, 6708, "scripts/znote/report_talkaction.lua"},
	{"outfit sync (Znote)", 10000, 11999, "scripts/znote/sync_outfit.lua: 10000 + looktype"},
	{"achievement progress", 20000, 21999, "lib/core/achievements.lua"},
	{"named keys", 30000, 30999, "PlayerStorageKeys w tym pliku"},
	{"Fate nodes", 40000, 47115, "lib/core/creed.lua: CREED.nodeStorageBase + id"},
	{"retired: old spell trees", 47116, 49999, "nie uzywac; wartosci przenosi lib/core/storage_migration.lua"},
	{"Znote", 54073, 54073, "scripts/znote"},
	{"dungeon", 56068, 56068, "lib/core/dungeon.lua"},
	{"player title", 56090, 56090, "lib/core/titles.lua"},
	{"outfit auras", 70000, 70999, "server/src/const.h: PSTRG_AURA_*"},
	{"rune effects", 71000, 71999, "server/src/const.h, lib/core/runeeffects.lua"},
	{"pets", 72000, 72999, "lib/core/pets.lua"},
	{"pet settings", 73000, 73099, "lib/core/pets.lua"},
	{"spell trees", 74000, 76999, "lib/core/spelltree.lua"},
	{"ranger companion", 77000, 77099, "lib/core/spells_ranger.lua"},
	{"achievements", 300000, 301999, "lib/core/achievements.lua"},
	{"outfits and mounts (source)", 10000000, 20000000, "server/src"},
}
