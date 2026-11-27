function onUpdateDatabase()
 print("Updating database to version 36 (in-game shop history)")
 -- Historia zakupow sklepu w grze (data/lib/core/shop.lua, notes/26-sklep.md). Stan wiersza
 -- jest dowodem pobrania punktow: 0 rezerwacja, 1 punkty pobrane, 2 wydane, 3 zwrot.
 return db.query([[
  CREATE TABLE IF NOT EXISTS `shop_history` (
   `id` int NOT NULL AUTO_INCREMENT,
   `account_id` int NOT NULL,
   `player_id` int NOT NULL,
   `offer` varchar(64) NOT NULL,
   `title` varchar(100) NOT NULL,
   `cost` int NOT NULL,
   `state` tinyint NOT NULL DEFAULT 0,
   `time` int NOT NULL DEFAULT 0,
   PRIMARY KEY (`id`),
   KEY `account_state` (`account_id`, `state`, `id`)
  ) ENGINE=InnoDB DEFAULT CHARSET=utf8
 ]])
end
