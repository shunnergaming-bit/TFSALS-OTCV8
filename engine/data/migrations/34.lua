function onUpdateDatabase()
 print("Updating database to version 35 (salted password hashes)")
 -- Skrot PBKDF2 ("pbkdf2-sha256$iteracje$sol$skrot") ma ok. 120 znakow; stare SHA-1 mialo 40.
 return db.query("ALTER TABLE `accounts` MODIFY `password` VARCHAR(255) NOT NULL")
end
