-- Czary z czasem rzucania (cast time).
--
-- Gracz wypowiada slowa, przez chwile stoi z pierscieniem ladowania nad glowa
-- (nazwa czaru i pasek postepu w kliencie) i dopiero potem leci efekt czaru. Ruch przerywa
-- ladowanie - czar trzeba wystac w miejscu, jak w Path of Exile.
--
-- Silnik zdejmuje mane, dusze i naklada cooldowny JUZ przy rzuceniu (Spell::postCastSpell
-- odpala sie zaraz po onCastSpell), wiec przy przerwaniu oddajemy je recznie. Koszty
-- czytamy z samego czaru (klasa Spell w Lua), zeby nie przepisywac liczb z spells.xml.
--
-- Uzycie w skrypcie czaru:
--
--   function onCastSpell(creature, variant)
--     local player = creature:getPlayer()
--     if not player then
--       return combat:execute(creature, variant)
--     end
--     return CASTING.start(player, CAST, variant, function(caster, var)
--       return combat:execute(caster, var)
--     end)
--   end
--
-- Klient: modules/game_castbar, opcode 66. Pasek widza wszyscy, ktorzy castujacego
-- widza na ekranie - pakiet leci do obserwatorow, a nie tylko do niego, i niesie id
-- stwora. Zajete opcody: 60 skillpoints, 61 itemtooltip, 62 creed, 63 lootlabels,
-- 64 energy shield, 65 rarity, 66 casting.

-- /reload global wykonuje ten plik ponownie. Tabela aktywnych castow musi to
-- przezyc: tick juz zaplanowanego ladowania szuka stanu w CASTING.active, wiec po
-- podmianie na pusta tabele czar przepadal bez efektu i bez zwrotu kosztu.
local previousCasting = rawget(_G, "CASTING")

CASTING = {
	opcode = 66,
	-- Co ile ms sprawdzamy, czy ladowanie ma prawo trwac dalej. Silnik nie ma haka
	-- "gracz zrobil krok", wiec ruch wylapujemy porownaniem pozycji.
	tick = 100,
	-- Ile ms minimum trwa ladowanie - ponizej tego nie ma sensu zawracac glowy
	-- klientowi i czar idzie od razu.
	minTime = 100,
	-- Ile kratek wokol castujacego dostaje pakiet - pasek widza wszyscy, ktorzy go
	-- widza na ekranie. Widok klienta to 32x22 kratki, wiec z zapasem (te same
	-- liczby, co przy dymkach przedmiotow w extended_opcode.lua).
	viewRangeX = 17,
	viewRangeY = 12,
	interruptMessage = "Your spell was interrupted.",
	busyMessage = "You are already casting a spell.",
	lostTargetMessage = "You lost your target.",
}

-- [playerId] = {name, endsAt, position, cast, target, spell, ...}
CASTING.active = type(previousCasting) == "table" and previousCasting.active or {}

-- Koszty i cooldowny czaru z spells.xml, czytane raz na nazwe. Przy starcie serwera
-- czary sa juz wczytane, ale skrypt czaru wykonuje sie takze w trakcie parsowania -
-- dlatego pytamy dopiero przy pierwszym rzuceniu.
local spellInfoCache = {}

local function spellInfo(name)
	if not name then
		return nil
	end

	local cached = spellInfoCache[name]
	if cached ~= nil then
		return cached or nil
	end

	local spell = Spell(name)
	if not spell then
		-- Bez tego wpisu przerwanie ladowania nie odda many ani cooldownu, wiec lepiej
		-- to widziec w logu niz zgadywac, czemu czar "gubi" mane.
		print(string.format("[casting] nie znam czaru \"%s\" - sprawdz nazwe w spells.xml", name))
		spellInfoCache[name] = false
		return nil
	end

	local group, secondaryGroup = spell:group()
	local info = {
		id = spell:id(),
		group = group,
		secondaryGroup = secondaryGroup,
		mana = spell:mana(),
		manaPercent = spell:manaPercent(),
		soul = spell:soul(),
		range = spell:range()
	}
	spellInfoCache[name] = info
	return info
end

-- Kazdy, kto widzi castujacego, widzi tez jego pasek. Kto podszedl w trakcie
-- ladowania, dostaje "start" z POZOSTALYM czasem przy najblizszym ticku - dlatego
-- pamietamy, komu juz wyslalismy (state.viewers), i tym samym wiemy, kogo na koncu
-- powiadomic o przerwaniu.
local function broadcastStart(player, state)
	local remaining = state.endsAt - os.mtime()
	if remaining <= 0 then
		return
	end

	local spectators = Game.getSpectators(player:getPosition(), false, true,
		CASTING.viewRangeX, CASTING.viewRangeX, CASTING.viewRangeY, CASTING.viewRangeY)

	-- Pasek dostaje tylko ten, kto rzucajacego widzi: gracz ukryty Smoke Bombem albo GM-duch
	-- zdradzalby inaczej, ze stoi obok i co rzuca (audyt 26.11.2026, znalezisko 03-02). Widz, ktory
	-- zobaczy go w trakcie ladowania, dostanie "start" przy najblizszym ticku - nie jest zapamietany.
	local casterId = player:getId()
	local message = nil
	for _, spectator in ipairs(spectators) do
		local viewerId = spectator:getId()
		if not state.viewers[viewerId] and (viewerId == casterId or spectator:canSeeCreature(player)) then
			state.viewers[viewerId] = true
			message = message or json.encode({action = "start", id = state.creatureId,
				name = state.name, time = remaining, text = state.text})
			spectator:sendExtendedOpcode(CASTING.opcode, message)
		end
	end
end

local function broadcastEnd(state, action)
	local message = json.encode({action = action, id = state.creatureId})
	for viewerId in pairs(state.viewers) do
		local viewer = Player(viewerId)
		if viewer then
			viewer:sendExtendedOpcode(CASTING.opcode, message)
		end
	end
	state.viewers = {}
end

-- Wariant czaru (cel, pozycja albo nazwa gracza) jest userdata, a userdata nie wolno
-- przekazywac do addEvent - rozkladamy go wiec na proste dane i skladamy z powrotem
-- dopiero przy rzuceniu.
local function packVariant(variant)
	if not variant then
		return {kind = "none"}
	end

	local number = variant:getNumber()
	if number and number ~= 0 then
		return {kind = "number", value = number}
	end

	local text = variant:getString()
	if text and text ~= "" then
		return {kind = "string", value = text}
	end

	local position = variant:getPosition()
	if position and position.x and position.x ~= 0 then
		return {kind = "position", value = position}
	end

	return {kind = "none"}
end

-- Zwraca wariant do wykonania albo nil, gdy cel przestal byc poprawny (odszedl,
-- zginal, schowal sie za sciana). Pozycje kierunkowa liczymy na nowo, wiec obrot
-- w trakcie ladowania zmienia strone, w ktora poleci czar.
local function unpackVariant(player, state)
	local target = state.target

	if target.kind == "number" then
		local creature = Creature(target.value)
		if not creature or creature:isRemoved() or creature:getHealth() <= 0 then
			return nil
		end

		local from = player:getPosition()
		local to = creature:getPosition()
		if from.z ~= to.z then
			return nil
		end
		if state.range and state.range > 0 and getDistanceBetween(from, to) > state.range then
			return nil
		end
		if not from:isSightClear(to) then
			return nil
		end
		return Variant(target.value)
	end

	if target.kind == "position" then
		if state.followDirection then
			local position = player:getPosition()
			position:getNextPosition(player:getDirection())
			return Variant(position)
		end
		return Variant(target.value)
	end

	if target.kind == "string" then
		return Variant(target.value)
	end

	return Variant(player:getId())
end

-- Oddaje to, co silnik zdjal w chwili rzucenia. Punktow many na magic level
-- (addManaSpent) nie cofamy - to swiadome uproszczenie.
local function refund(player, state)
	local info = state.spell
	if not info then
		return
	end

	local mana = state.manaCost or 0
	if mana > 0 then
		player:addMana(mana)
	end

	if (info.soul or 0) > 0 then
		player:addSoul(info.soul)
	end

	if info.id and info.id > 0 then
		player:removeCondition(CONDITION_SPELLCOOLDOWN, CONDITIONID_DEFAULT, info.id)
	end
	if info.group and info.group > 0 then
		player:removeCondition(CONDITION_SPELLGROUPCOOLDOWN, CONDITIONID_DEFAULT, info.group)
	end
	if info.secondaryGroup and info.secondaryGroup > 0 then
		player:removeCondition(CONDITION_SPELLGROUPCOOLDOWN, CONDITIONID_DEFAULT, info.secondaryGroup)
	end
end

function CASTING.isCasting(player)
	return CASTING.active[player:getId()] ~= nil
end

-- Nazwa ladowanego czaru albo nil.
function CASTING.getSpellName(player)
	local state = CASTING.active[player:getId()]
	return state and state.name
end

-- Zapomina o ladowaniu bez oddawania kosztow i bez pakietu - dla gracza, ktorego
-- juz nie ma (wylogowanie, smierc).
function CASTING.clear(playerId)
	local state = CASTING.active[playerId]
	if not state then
		return false
	end

	CASTING.active[playerId] = nil
	if state.event then
		stopEvent(state.event)
	end
	return true
end

-- Przerywa ladowanie i oddaje koszty. "message" nil = bez komunikatu.
function CASTING.interrupt(player, message)
	local playerId = player:getId()
	local state = CASTING.active[playerId]
	if not state then
		return false
	end

	CASTING.clear(playerId)
	refund(player, state)
	broadcastEnd(state, "cancel")

	if message then
		player:sendTextMessage(MESSAGE_STATUS_SMALL, message)
	end
	player:getPosition():sendMagicEffect(CONST_ME_POFF)
	return true
end

local function finish(player, state)
	local variant = unpackVariant(player, state)
	if not variant then
		refund(player, state)
		broadcastEnd(state, "cancel")
		player:sendTextMessage(MESSAGE_STATUS_SMALL, CASTING.lostTargetMessage)
		player:getPosition():sendMagicEffect(CONST_ME_POFF)
		return
	end

	broadcastEnd(state, "finish")
	if not state.cast(player, variant) then
		refund(player, state)
	end
end

local function tick(playerId)
	local state = CASTING.active[playerId]
	if not state then
		return
	end

	local player = Player(playerId)
	if not player then
		-- gracz wyszedl z gry w trakcie ladowania
		CASTING.active[playerId] = nil
		return
	end
	if player:getHealth() <= 0 then
		CASTING.clear(playerId)
		broadcastEnd(state, "cancel")
		return
	end

	if state.interruptOnMove then
		local position = player:getPosition()
		local start = state.position
		if position.x ~= start.x or position.y ~= start.y or position.z ~= start.z then
			CASTING.interrupt(player, CASTING.interruptMessage)
			return
		end
	end

	if os.mtime() >= state.endsAt then
		CASTING.active[playerId] = nil
		finish(player, state)
		return
	end

	broadcastStart(player, state)
	state.event = addEvent(tick, CASTING.tick, playerId)
end

-- Rozpoczyna ladowanie. Zwraca to, co ma oddac onCastSpell: true = czar "poszedl"
-- (silnik zdejmuje koszty i naklada cooldown), false = nic sie nie stalo.
--
-- config:
--   spell            nazwa czaru z spells.xml - stad koszty do oddania przy przerwaniu
--   time             czas ladowania w ms
--   text             napis nad postacia (domyslnie nazwa czaru)
--   interruptOnMove  czy krok przerywa ladowanie (domyslnie tak)
--   followDirection  czy przy czarze bez celu liczyc kierunek na nowo (domyslnie tak)
--   range            zasieg sprawdzany przy koncu ladowania (domyslnie zasieg czaru)
function CASTING.start(player, config, variant, cast)
	local playerId = player:getId()
	if CASTING.active[playerId] then
		player:sendTextMessage(MESSAGE_STATUS_SMALL, CASTING.busyMessage)
		return false
	end

	local info = spellInfo(config.spell)
	local time = config.time or 0
	-- Cast speed z drzewka skraca ladowanie tak, jak "increased" w PoE: dzieli czas,
	-- a nie odejmuje od niego. +100% to dwa razy krotszy cast.
	local faster = CREED and CREED.modsOf and math.floor(CREED.modsOf(player).castSpeed or 0) or 0
	if faster > 0 then
		time = math.floor(time * 100 / (100 + faster))
	end
	if time < CASTING.minTime then
		-- czas ladowania praktycznie zerowy: nie ma czego pokazywac
		return cast(player, variant)
	end

	local state = {
		name = config.spell or config.text,
		text = config.text,
		creatureId = playerId,
		viewers = {},
		spell = info,
		-- Zwrot musi odpowiadac kosztowi z chwili rzucenia, nawet po zmianie
		-- maksymalnej many (np. rozdaniu punktow Spirit podczas ladowania).
		manaCost = info and ((info.mana or 0) > 0 and info.mana
			or math.floor(player:getMaxMana() * (info.manaPercent or 0) / 100)) or 0,
		cast = cast,
		target = packVariant(variant),
		position = player:getPosition(),
		endsAt = os.mtime() + time,
		range = config.range or (info and info.range) or 0,
		interruptOnMove = config.interruptOnMove ~= false,
		followDirection = config.followDirection ~= false
	}

	CASTING.active[playerId] = state
	state.event = addEvent(tick, CASTING.tick, playerId)

	broadcastStart(player, state)
	return true
end

-- Mounting shares the Energy Strike cast lifecycle: movement/death/logout cancel it.
function CASTING.mount(player)
    local tile = player:getTile()
    if not tile or tile:hasFlag(TILESTATE_PROTECTIONZONE) then
        player:sendCancelMessage(RETURNVALUE_ACTIONNOTPERMITTEDINPROTECTIONZONE)
        return false
    end
    if player:getOutfit().lookMount ~= 0 then return false end
    return CASTING.start(player, {time = 1600, text = "Mount"}, nil, function(caster)
        -- Native completion rechecks PZ, ownership, premium and outfit conditions.
        return caster:completeMount()
    end)
end
