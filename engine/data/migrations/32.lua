function onUpdateDatabase()
 print("Updating database to version 33 (market item attributes)")
 -- Wynik ALTER decyduje o zaliczeniu migracji: po `return true` menedzer podbijal
 -- wersje bazy takze wtedy, gdy kolumna nie powstala, i nigdy tego nie ponawial.
 return db.query("ALTER TABLE `market_offers` ADD COLUMN IF NOT EXISTS `attributes` MEDIUMBLOB DEFAULT NULL")
end
