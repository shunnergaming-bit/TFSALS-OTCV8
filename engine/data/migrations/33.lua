function onUpdateDatabase()
 print("Updating database to version 34 (market history snapshots)")
 return db.query("ALTER TABLE `market_history` ADD COLUMN IF NOT EXISTS `attributes` MEDIUMBLOB DEFAULT NULL")
end
