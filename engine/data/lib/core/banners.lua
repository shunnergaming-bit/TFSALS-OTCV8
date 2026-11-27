-- Sztandary (notes/24-efekty-runiczne.md): czary Warlorda (War, Iron, Dread Banner) i Championa
-- (Banner of Valor). Gracz rzuca czar, wskazuje kratke celownikiem (GROUND_FX.requestAim), na
-- kratce staje choragiew (przedmiot z custom-items), a wokol niej przez BANNERS.duration dziala
-- strefa: znaczniki na ziemi pod postaciami i efekt co sekunde.
--
-- Sila zalezy od punktow czaru w drzewku (SPELL_TREE, 1-10). Liczby ponizej sa PIERWSZA wersja
-- do strojenia - wszystkie w jednym miejscu, w BANNERS.kinds.
--
-- Sojusznik = rzucajacy i gracze z jego druzyny (party). Dread Banner dziala tylko na potwory.

local H = 349 -- efekty z paczki HoneyClient: numer Honey + 349 (notes/23-efekty-honey.md)

local previous = rawget(_G, "BANNERS")

BANNERS = {
	duration = 20000,     -- ms zycia sztandaru
	tick = 1000,          -- co ile ms dziala strefa
	endingTime = 4000,    -- ostatnie ms: inny znacznik strefy (zaraz zniknie)
	cooldown = 30000,     -- ms do nastepnego rzucenia tego samego sztandaru (liczone od postawienia)
	mana = 40,
	aimSize = 7,          -- srednica pierscienia celownika w kratkach
	gmPoints = 5,         -- sila dla konta z dostepem (GM), ktore nie ma punktow w drzewku
	guardSubId = 2400,    -- subId warunkow sztandarow (kolejne numery na rodzaj)

	effects = {
		impact = 537 + H,      -- uderzenie przy postawieniu (2x2)
		ground = 538 + H,      -- blysk na ziemi przy postawieniu (2x2)
		zone = 1104 + H,       -- znacznik kratki strefy (3x3, rysowany kratke nizej/w prawo)
		zoneEnding = 1103 + H, -- to samo w ostatnich sekundach
		walkBottom = 1102 + H, -- pod sojusznikiem stojacym w strefie
		walkTop = 1099 + H,    -- nad nim (jednorazowy)
	},

	-- per punkt: wartosc = base + perPoint * punkty
	-- color: mnoznik barwy znacznikow strefy. Sprite znacznika jest zloty, wiec barwa tylko go
	-- przyciemnia w wybranych kanalach (bialy = zloty oryginal; czystego niebieskiego nie da).
	kinds = {
		war = {
			spell = "War Banner", spellId = 210, item = 60234, color = "#ff8a66", subId = 2401,
			critChance = {base = 4, perPoint = 1.6},  -- % szansy na trafienie krytyczne
			critDamage = {base = 10, perPoint = 4},   -- % obrazen krytycznych
		},
		iron = {
			spell = "Iron Banner", spellId = 211, item = 60235, color = "#c9d6e8", subId = 2402,
			damageTaken = {base = 6, perPoint = 1.4}, -- % mniej otrzymywanych obrazen
		},
		valor = {
			spell = "Banner of Valor", spellId = 212, item = 60236, color = "#ffffff", subId = 2403,
			heal = {base = 0.5, perPoint = 0.25},     -- % maksymalnego zycia na tick
		},
		dread = {
			spell = "Dread Banner", spellId = 213, item = 60237, color = "#b06cff", subId = 2404,
			slow = {base = 10, perPoint = 3},         -- % wolniejsze potwory w strefie
		},
	},
}

-- [klucz "idGracza:rodzaj"] = stan postawionego sztandaru; przezywa /reload libow
BANNERS.active = type(previous) == "table" and previous.active or {}
-- [id gracza] = {untilMs = , percent = } - oslona Iron Banner, czyta ja creaturescript IronBannerGuard
BANNERS.guard = type(previous) == "table" and previous.guard or {}

-- Kratki strefy wzgledem sztandaru: kolo o promieniu 3 (37 kratek), jak w kliencie-wzorze.
local ZONE = {}
for dy = -3, 3 do
	for dx = -3, 3 do
		if math.abs(dx) + math.abs(dy) <= 4 then
			ZONE[#ZONE + 1] = {dx, dy}
		end
	end
end

local function value(scale, points)
	return scale.base + scale.perPoint * points
end

local function now()
	return os.mtime()
end

-- Punkty czaru w drzewku gracza (0-10). GM bez punktow dostaje BANNERS.gmPoints, zeby dalo sie testowac.
function BANNERS.points(player, kind)
	local points = 0
	local trees = SPELL_TREE and SPELL_TREE.treesFor(player)
	for _, tree in ipairs(trees or {}) do
		for _, node in ipairs(tree.nodes) do
			if node.name == kind.spell then
				points = SPELL_TREE.points(player, node)
			end
		end
	end
	if points == 0 and player:getGroup():getAccess() then
		points = BANNERS.gmPoints
	end
	return math.min(10, points)
end

local function isAlly(owner, creature)
	if not creature:isPlayer() then
		return false
	end
	if creature:getId() == owner:getId() then
		return true
	end
	local party = owner:getParty()
	return party ~= nil and creature:getParty() == party
end

-- Kratki strefy, na ktorych jest podloga i ktore widac od sztandaru (strefa nie przechodzi przez sciany).
-- Kratki strefy ochronnej wypadaja (prosba usera 24.11.2026): nie ma na nich znacznika i strefa tam nie dziala.
local function zoneTiles(center)
	local tiles = {}
	for _, offset in ipairs(ZONE) do
		local position = Position(center.x + offset[1], center.y + offset[2], center.z)
		local tile = Tile(position)
		if tile and tile:getGround() and not tile:hasFlag(TILESTATE_PROTECTIONZONE) and (offset[1] == 0 and offset[2] == 0 or center:isSightClear(position)) then
			tiles[#tiles + 1] = position
		end
	end
	return tiles
end

-- Znacznik 3x3 jest zakotwiczony w prawym dolnym rogu, wiec zeby wypadl na srodku kratki,
-- klient dostaje kratke o jeden w prawo i w dol (tak samo robi klient-wzor).
local function shifted(positions)
	local list = {}
	for index, position in ipairs(positions) do
		list[index] = Position(position.x + 1, position.y + 1, position.z)
	end
	return list
end

local function removeBannerItem(state)
	local tile = Tile(Position(state.x, state.y, state.z))
	local item = tile and tile:getItemById(state.kind.item)
	if item then
		item:remove()
	end
end

local function finish(key)
	local state = BANNERS.active[key]
	if not state then
		return
	end
	BANNERS.active[key] = nil
	local center = Position(state.x, state.y, state.z)
	local viewers = GROUND_FX.viewers(center)
	GROUND_FX.clear(viewers, state.owner, shifted(state.tiles))
	GROUND_FX.clear(viewers, state.owner + 1, state.walked)
	removeBannerItem(state)
	center:sendMagicEffect(CONST_ME_POFF)
end

local function applyTo(owner, creature, state, points)
	local kind = state.kind
	if kind.critChance and isAlly(owner, creature) then
		-- special skille sa w setnych procenta (SPECIAL_SKILL_FULL = 10000)
		local condition = Condition(CONDITION_ATTRIBUTES)
		condition:setParameter(CONDITION_PARAM_SUBID, kind.subId)
		condition:setParameter(CONDITION_PARAM_TICKS, BANNERS.tick * 2)
		condition:setParameter(CONDITION_PARAM_SPECIALSKILL_CRITICALHITCHANCE, math.floor(value(kind.critChance, points) * 100))
		condition:setParameter(CONDITION_PARAM_SPECIALSKILL_CRITICALHITAMOUNT, math.floor(value(kind.critDamage, points) * 100))
		creature:addCondition(condition)
		return true
	elseif kind.damageTaken and isAlly(owner, creature) then
		BANNERS.guard[creature:getId()] = {untilMs = now() + BANNERS.tick * 2, percent = value(kind.damageTaken, points)}
		return true
	elseif kind.heal and isAlly(owner, creature) then
		local amount = math.max(1, math.floor(creature:getMaxHealth() * value(kind.heal, points) / 100))
		if creature:getHealth() < creature:getMaxHealth() then
			creature:addHealth(amount)
		end
		return true
	elseif kind.slow and creature:isMonster() and not creature:getMaster() then
		local delta = math.floor(creature:getBaseSpeed() * value(kind.slow, points) / 100)
		if delta > 0 then
			local condition = Condition(CONDITION_PARALYZE)
			condition:setParameter(CONDITION_PARAM_SUBID, kind.subId)
			condition:setParameter(CONDITION_PARAM_TICKS, BANNERS.tick * 2)
			condition:setParameter(CONDITION_PARAM_SPEED, -delta)
			creature:addCondition(condition)
		end
		return false -- znacznik "pod stopami" tylko dla sojusznikow
	end
	return false
end

-- addEvent dostaje sam klucz (napis), stan siedzi w BANNERS.active
local function tick(key)
	local state = BANNERS.active[key]
	if not state then
		return
	end
	local owner = Player(state.ownerId)
	local left = state.endsAt - now()
	if not owner or left <= 0 then
		finish(key)
		return
	end

	local center = Position(state.x, state.y, state.z)
	local viewers = GROUND_FX.viewers(center)
	local kind = state.kind
	local points = state.points

	-- znaczniki strefy: co tick od nowa, zeby animacja pulsowala i zeby nowi widzowie je dostali
	-- zwykly znacznik mieni sie w kolko; gasnacy gra raz na tick i znika - strefa "mruga" przed koncem
	local ending = left <= BANNERS.endingTime
	GROUND_FX.replace(viewers, state.owner, ending and BANNERS.effects.zoneEnding or BANNERS.effects.zone,
		shifted(state.tiles), {color = kind.color, deep = true, loop = not ending, offsetX = -1, offsetY = -1})

	local standing = {}
	for _, position in ipairs(state.tiles) do
		local tile = Tile(position)
		for _, creature in ipairs(tile and tile:getCreatures() or {}) do
			if applyTo(owner, creature, state, points) then
				standing[#standing + 1] = position
			end
		end
	end

	-- pod sojusznikami w strefie: znacznik na ziemi (po poprzednim sprzatamy) i blysk nad nimi
	GROUND_FX.clear(viewers, state.owner + 1, state.walked)
	state.walked = shifted(standing)
	GROUND_FX.replace(viewers, state.owner + 1, BANNERS.effects.walkBottom, state.walked, {color = kind.color, deep = false})
	GROUND_FX.effect(viewers, BANNERS.effects.walkTop, state.walked, {color = kind.color})

	addEvent(tick, BANNERS.tick, key)
end

local function place(player, position, kind)
	if player:getMana() < BANNERS.mana and not player:getGroup():getAccess() then
		player:sendCancelMessage(RETURNVALUE_NOTENOUGHMANA)
		position:sendMagicEffect(CONST_ME_POFF)
		return
	end
	local points = BANNERS.points(player, kind)
	if points <= 0 then
		return
	end

	local key = player:getId() .. ":" .. kind.spell
	finish(key) -- poprzedni sztandar tego rodzaju znika

	local item = Game.createItem(kind.item, 1, position)
	if not item then
		player:sendCancelMessage("You cannot place it there.")
		return
	end
	item:decay() -- siatka bezpieczenstwa: items.xml ma duration + decayTo 0

	if not player:getGroup():getAccess() then
		player:addMana(-BANNERS.mana)
	end
	-- cooldown liczony od postawienia: warunek silnika blokuje ponowne rzucenie tego czaru
	local cooldown = Condition(CONDITION_SPELLCOOLDOWN)
	cooldown:setParameter(CONDITION_PARAM_SUBID, kind.spellId)
	cooldown:setParameter(CONDITION_PARAM_TICKS, BANNERS.cooldown)
	player:addCondition(cooldown)

	local state = {
		kind = kind, ownerId = player:getId(), points = points,
		x = position.x, y = position.y, z = position.z,
		endsAt = now() + BANNERS.duration,
		owner = GROUND_FX.newOwner(2), -- owner = znaczniki strefy, owner + 1 = pod stopami
		tiles = zoneTiles(position),
		walked = {},
	}
	BANNERS.active[key] = state

	local viewers = GROUND_FX.viewers(position)
	GROUND_FX.effect(viewers, BANNERS.effects.ground, {position}, {color = kind.color})
	GROUND_FX.effect(viewers, BANNERS.effects.impact, {position}, {color = kind.color})
	tick(key)
end

-- Wolane ze skryptu czaru. Zwraca false, gdy czaru nie da sie rzucic (silnik nie nalozy wtedy kosztu).
function BANNERS.cast(player, kindName)
	local kind = BANNERS.kinds[kindName]
	if not kind or not GROUND_FX then
		return false
	end
	if BANNERS.points(player, kind) <= 0 then
		player:sendCancelMessage("You have not learned this spell yet.")
		player:getPosition():sendMagicEffect(CONST_ME_POFF)
		return false
	end
	GROUND_FX.requestAim(player, kind.spell, BANNERS.aimSize, function(caster, position)
		place(caster, position, kind)
	end)
	return true
end

-- Ile procent mniej obrazen dostaje teraz gracz (0 = bez oslony). Czyta creaturescript IronBannerGuard.
function BANNERS.guardPercent(creatureId)
	local guard = BANNERS.guard[creatureId]
	if not guard then
		return 0
	end
	if guard.untilMs < now() then
		BANNERS.guard[creatureId] = nil
		return 0
	end
	return guard.percent
end
