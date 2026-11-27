-- Note: The library of storages must be loaded previously to the other libraries.
dofile('data/lib/core/storages.lua')
-- jednorazowe przeniesienie starych numerow storage (audyt 26.11.2026); wolane przez moduly przy pierwszym uzyciu
dofile('data/lib/core/storage_migration.lua')

dofile('data/lib/core/achievements.lua')
dofile('data/lib/core/actionids.lua')
dofile('data/lib/core/combat.lua')
dofile('data/lib/core/constants.lua')
dofile('data/lib/core/container.lua')
dofile('data/lib/core/creature.lua')
dofile('data/lib/core/game.lua')
dofile('data/lib/core/item.lua')
dofile('data/lib/core/itemtype.lua')
dofile('data/lib/core/packet_handler.lua')
dofile('data/lib/core/party.lua')
dofile('data/lib/core/player.lua')
dofile('data/lib/core/spell_damage.lua')
dofile('data/lib/core/position.lua')
dofile('data/lib/core/skillpoints.lua')
dofile('data/lib/core/casting.lua')
dofile('data/lib/core/particles.lua')
-- Aury (czary przelaczane) rysuja sie czastkami, wiec musza isc po particles.lua.
dofile('data/lib/core/auras.lua')
dofile('data/lib/core/creed.lua')
-- Drzewko Maraudera jest za duze, zeby trzymac je razem z reszta - osobny plik.
dofile('data/lib/core/creed_marauder.lua')
dofile('data/lib/core/fate.lua')
CREED.initializeFate()
-- Rzadkosc musi byc przed scrap.lua: loot rozdaje ja przy dropie.
dofile('data/lib/core/rarity_affixes.lua')
dofile('data/lib/core/rarity.lua')
-- Mikstury (flaszki): afiksy z grupy "flask" czyta RARITY, dymek i skrypt akcji biora staty stad.
dofile('data/lib/core/potions.lua')
-- Sockety i gemy korzystaja z RARITY (tagi przedmiotow, "mods"); scrap.lua losuje je przy dropie.
dofile('data/lib/core/sockets.lua')
-- Korupcja (corrupted flame) korzysta z RARITY i SOCKETS.
dofile('data/lib/core/corruption.lua')
dofile('data/lib/core/dungeon.lua')
dofile('data/lib/core/scrap.lua')
dofile('data/lib/core/teleport.lua')
dofile('data/lib/core/tile.lua')
dofile('data/lib/core/vocation.lua')

dofile('data/lib/core/titles.lua')
dofile('data/lib/core/spelltree.lua')
dofile('data/lib/core/runeeffects.lua')
dofile('data/lib/core/rune_override.lua')
dofile('data/lib/core/groundfx.lua')
dofile('data/lib/core/banners.lua')
-- Czary profesji: wspolna baza (nauka z drzewka, pasywy, haki), totemy i moduly profesji
-- lib/core/spells_<profesja>.lua - wczytuje je PROFESSION_SPELLS.loadModules (notes/28-czary-profesji.md).
-- Deszcz zatrutych strzal (Rain of Toxic Arrows Pathfindera, czar testowy Toxic Arrow).
dofile('data/lib/core/toxic_arrows.lua')
dofile('data/lib/core/meteor_shower.lua')
dofile('data/lib/core/rocket_bomb.lua')
-- Kula Pustki (Void Orb Spell, Void Gaze): rejestruje aury dopiero ze skryptow czarow.
dofile('data/lib/core/void_orb.lua')
dofile('data/lib/core/profession_spells.lua')
dofile('data/lib/core/totems.lua')
dofile('data/lib/core/dark_totem.lua')
PROFESSION_SPELLS.loadModules()
dofile('data/lib/core/rarity_effects.lua')
dofile('data/lib/core/text_effects.lua')
dofile('data/lib/core/loot_beam.lua')
-- Pety (latajace stworki przy postaci, opcode 76); przed sklepem, bo oferta ma rodzaj "pet".
dofile('data/lib/core/pets.lua')
-- Sklep w grze (okno Shop, opcode 201). Oferte (shop_offers.lua) wczytuje sam, pod pcall;
-- z RUNE_EFFECTS i ZnoteShop.deliverItems korzysta dopiero przy zakupie.
dofile('data/lib/core/shop.lua')
dofile('data/lib/core/wolf_guard.lua')
dofile('data/lib/core/gate_guards.lua')
-- Blokady przejsc a czary przenoszace postac (po wolf_guard i gate_guards - czyta ich kratki).
dofile('data/lib/core/gates.lua')
dofile('data/lib/core/collect_missions.lua')
-- Czary testowe tylko dla kont testowych i GM (sprawdza Player:onSpellCheck).
dofile('data/lib/core/test_spells.lua')

-- Pierwsze wczytanie (start serwera) niczego nie przelicza - graczy jeszcze nie ma.
-- Przy /reload global biblioteki wykonuja sie ponownie i drzewko trzeba nalozyc od
-- nowa na tych, ktorzy sa w grze (patrz komentarz przy CREED w creed.lua).
if rawget(_G, "CORE_LIBRARIES_LOADED") then
	CREED.reapplyAll()
end
CORE_LIBRARIES_LOADED = true
