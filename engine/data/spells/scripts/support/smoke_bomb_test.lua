-- Smoke Bomb (czar testowy, dostepny dla wszystkich; prosba usera 23.11.2026).
--
-- Slowa "smoke bomb test" - samo "smoke bomb" jest zajete przez czar profesji Shadow (spellid 11308).
-- Bomba wybucha pod nogami rzucajacego: efekt 1922 (wybuch), potem przez ok. 12 s chmura 1924,
-- na koniec 1923 (rozwianie). Kazdy gracz stojacy w chmurze (3x3 kratki) jest niewidzialny dla
-- innych graczy i dla potworow; po wyjsciu z chmury albo po jej rozwianiu znow go widac.
--
-- Niewidzialnosc to player:setStealthMode (silnik, opis przy Player::isInGhostMode w player.h):
-- gracz znika z ekranow innych graczy i potwory go nie widza, ale nadal obrywa (np. od fal).
-- Konta z dostepem (GM) widza ukrytych jak duchy.
--
-- Efekty maja 5x5 kratek ze srodkiem chmury 2 kratki w lewo i w gore od kratki efektu - stad
-- ANCHOR. 1922 ma 3 klatki, 1924 i 1923 po 7 klatek, wszystko po 100 ms.

local RADIUS = 1                -- chmura 3x3 (obrazek ma ok. 3,7 kratki srednicy)
local ANCHOR = 2
local BURST_EFFECT, BURST_TIME = 1922, 300
local CLOUD_EFFECT, CLOUD_TIME = 1924, 700
local FADE_EFFECT = 1923
local CLOUD_LOOPS = 17          -- 17 x 700 ms = 11,9 s chmury
local LIFETIME = BURST_TIME + CLOUD_LOOPS * CLOUD_TIME   -- ms od wybuchu do rozwiania (12,2 s)
local TICK = 200                -- ms: co ile sprawdzamy, kto stoi w chmurze
local DROP_RANGE = 9            -- potwory w tym zasiegu gubia ukrytego gracza jako cel

-- Stan musi przezyc /reload (skrypt wykonuje sie wtedy od nowa): inaczej gracz ukryty w chwili
-- przeladowania zostalby niewidzialny do wylogowania.
local previous = rawget(_G, "SMOKE_BOMB")
SMOKE_BOMB = {
	bombs = type(previous) == "table" and previous.bombs or {},     -- {x, y, z, left = ms}
	hidden = type(previous) == "table" and previous.hidden or {},   -- [id gracza] = true
	ticking = type(previous) == "table" and previous.ticking or false,
}

local function effectAt(center, effect)
	Position(center.x + ANCHOR, center.y + ANCHOR, center.z):sendMagicEffect(effect)
end

local function hide(player)
	if not player.setStealthMode then
		return false -- stary silnik bez trybu ukrycia
	end
	player:setStealthMode(true)
	-- potwor, ktory juz gonil gracza, gubi go od razu (nowego celu w ukrytym nie wybierze sam silnik)
	local playerId = player:getId()
	for _, creature in ipairs(Game.getSpectators(player:getPosition(), false, false, DROP_RANGE, DROP_RANGE, DROP_RANGE, DROP_RANGE) or {}) do
		if creature:isMonster() then
			local target = creature:getTarget()
			if target and target:getId() == playerId then
				creature:removeTarget(player)
				creature:setTarget(nil)
				creature:searchTarget()
			end
		end
	end
	player:sendTextMessage(MESSAGE_STATUS_SMALL, "You vanish in the smoke.")
	return true
end

local function reveal(player)
	if player.setStealthMode then
		player:setStealthMode(false)
	end
	player:sendTextMessage(MESSAGE_STATUS_SMALL, "You are visible again.")
end

-- Ukrywa graczy stojacych w ktorejkolwiek chmurze i odkrywa tych, ktorzy z niej wyszli.
local function sync()
	local inside = {}
	for _, bomb in ipairs(SMOKE_BOMB.bombs) do
		local center = Position(bomb.x, bomb.y, bomb.z)
		for _, player in ipairs(Game.getSpectators(center, false, true, RADIUS, RADIUS, RADIUS, RADIUS) or {}) do
			local position = player:getPosition()
			if position.z == bomb.z and player:getHealth() > 0
				and math.max(math.abs(position.x - bomb.x), math.abs(position.y - bomb.y)) <= RADIUS then
				inside[player:getId()] = player
			end
		end
	end
	for playerId, player in pairs(inside) do
		if not SMOKE_BOMB.hidden[playerId] and hide(player) then
			SMOKE_BOMB.hidden[playerId] = true
		end
	end
	for playerId in pairs(SMOKE_BOMB.hidden) do
		if not inside[playerId] then
			SMOKE_BOMB.hidden[playerId] = nil
			local player = Player(playerId)
			if player then
				reveal(player)
			end
		end
	end
end

local function tick()
	local bombs = SMOKE_BOMB.bombs
	for index = #bombs, 1, -1 do
		bombs[index].left = bombs[index].left - TICK
		if bombs[index].left <= 0 then
			table.remove(bombs, index)
		end
	end
	sync()
	if #bombs > 0 then
		addEvent(tick, TICK)
	else
		SMOKE_BOMB.ticking = false
	end
end

local function cloud(center, effect)
	effectAt(center, effect)
end

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	local position = player:getPosition()
	local center = {x = position.x, y = position.y, z = position.z}

	effectAt(center, BURST_EFFECT)
	for loop = 0, CLOUD_LOOPS - 1 do
		addEvent(cloud, BURST_TIME + loop * CLOUD_TIME, center, CLOUD_EFFECT)
	end
	addEvent(cloud, LIFETIME, center, FADE_EFFECT)

	SMOKE_BOMB.bombs[#SMOKE_BOMB.bombs + 1] = {x = center.x, y = center.y, z = center.z, left = LIFETIME}
	sync()
	if not SMOKE_BOMB.ticking then
		SMOKE_BOMB.ticking = true
		addEvent(tick, TICK)
	end
	return true
end
