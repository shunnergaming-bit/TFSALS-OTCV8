-- Czary testowe (audyt 26.11.2026, znalezisko 07-01).
--
-- W spells.xml jest kilkanascie czarow do testow: bez wokacji, od 1 poziomu, bez many. Kazdy gracz
-- mogl je rzucic - "level up" dawal poziom co 2 sekundy, "smoke bomb test" chowal przed potworami.
-- Od teraz rzuci je tylko konto z dostepem (GM/God) albo konto z listy TEST_SPELLS.accounts.
-- Sprawdza to Player:onSpellCheck (events/scripts/player.lua), czyli zanim zejdzie mana i cooldown.
--
-- Nowy czar testowy: dopisz jego spellid tutaj. Czar, ktory przestaje byc testowy (trafia do
-- drzewka profesji), dostaje nowy spellid 10000 + id w drzewku i stad znika.

TEST_SPELLS = {
	message = "This spell is available only on test accounts.",

	-- accounts.id kont testowych. 3 = konto "test" (postacie "Test <profesja>", bez GM).
	accounts = {
		[3] = true,
	},

	-- spellid -> nazwa (nazwa tylko dla czytelnosci)
	spells = {
		[88] = "Energy Strike",       -- stary czar Tibii zostawiony bez wokacji
		[200] = "Holy Aura",
		[201] = "Level Up",
		[202] = "Void Orb Spell",
		[203] = "Dark Meteor",
		[204] = "Meteor Shower Test",
		[205] = "Hammer of Judgement",
		[206] = "Smoke Bomb Test",
		[207] = "Toxic Arrow Test",
		[208] = "Tornado",
		[209] = "Rocket Bomb Test",
		[214] = "Dark Totem Test",
	},
}

function TEST_SPELLS.isTestSpell(spell)
	local id = spell and spell.id and spell:id()
	return id ~= nil and TEST_SPELLS.spells[id] ~= nil
end

function TEST_SPELLS.isTester(player)
	if player:getGroup():getAccess() then
		return true
	end
	return TEST_SPELLS.accounts[player:getAccountId()] == true
end

-- false = gracz nie moze rzucic tego czaru (komunikat juz poszedl).
function TEST_SPELLS.mayCast(player, spell)
	if not TEST_SPELLS.isTestSpell(spell) or TEST_SPELLS.isTester(player) then
		return true
	end
	player:sendTextMessage(MESSAGE_STATUS_SMALL, TEST_SPELLS.message)
	return false
end
