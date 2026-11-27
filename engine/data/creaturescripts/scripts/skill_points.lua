-- Punkty statystyk za level. syncSkillPoints dosypuje wszystko, za co gracz jeszcze
-- ich nie dostal, wiec dziala tak samo dla nowych postaci jak i dla tych sprzed
-- wprowadzenia systemu (przy pierwszym logowaniu dostana punkty za dotychczasowe levele).
-- refundRetiredSkillPoints oddaje punkty wlozone w staty, ktore wypadly juz z puli
-- (patrz SKILL_POINTS.retiredSkills) - raz na postac.

function onLogin(player)
	-- Przesuniecie bazy statow z 10 na 0 - raz na postac, przed reszta rachunkow.
	player:rebaseSkillPoints()
	player:syncSkillPoints()

	local refunded = player:refundRetiredSkillPoints()
	if refunded > 0 then
		player:sendTextMessage(MESSAGE_STATUS_CONSOLE_BLUE,
			string.format("You get back %d skill points from stats that left the pool.", refunded))
	end

	-- hp/mana z bazy, zanim odtwarzane bonusy przytna je do posrednich maksimow.
	-- Binding przychodzi z binarium - stare binarium po prostu pomija zwrot.
	local savedHealth, savedMana
	if player.getLoginVitals then
		savedHealth, savedMana = player:getLoginVitals()
	end

	-- Vitality i Spirit dosypuja hp/mane warunkiem, ktory nie przezywa wylogowania.
	player:applySkillPointBonuses()

	player:syncCreedPoints()
	-- Bonusy z drzewka zyja jako jeden condition, odtwarzany przy kazdym wejsciu.
	player:applyCreed()
	CREED.restoreLoginVitals(player, savedHealth, savedMana)

	local free = player:getSkillPoints()
	if free > 0 then
		player:sendTextMessage(MESSAGE_STATUS_CONSOLE_BLUE,
			string.format("You have %d free skill points. Type !points to spend them.", free))
	end
	return true
end

function onAdvance(player, skill, oldLevel, newLevel)
	if skill ~= SKILL_LEVEL then
		return true
	end

	local gained = player:syncSkillPoints()
	if gained > 0 then
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE,
			string.format("You gain %d skill points (%d free in total).", gained, player:getSkillPoints()))
	end

	player:syncCreedPoints()
	-- Awans podniosl bazowe hp/mane, a procenty z drzewka licza sie od bazy.
	player:refreshCreedVitals()

	player:sendSkillPointsState()
	-- Za level rosna tylko punkty, wiec sam postep - drzewko klient ma juz u siebie.
	player:sendCreedUpdate()
	return true
end
