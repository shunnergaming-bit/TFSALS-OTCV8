function onUpdateDatabase()
 print("Updating database to version 37 (accounts.premium_points for the in-game shop)")
 -- Waluta sklepu w grze (data/lib/core/shop.lua). Na produkcji kolumne dodal instalator strony;
 -- baza postawiona z samego schema.sql jej nie miala i sklep konczyl kazde zapytanie bledem SQL
 -- (audyt 26.11.2026, znalezisko 16-06). IF NOT EXISTS: tam, gdzie kolumna juz jest, nic sie
 -- nie zmienia. Wynik ALTER decyduje o zaliczeniu migracji (jak w 32.lua).
 return db.query("ALTER TABLE `accounts` ADD COLUMN IF NOT EXISTS `premium_points` int NOT NULL DEFAULT 0")
end
