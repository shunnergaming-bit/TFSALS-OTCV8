-- Kula Pustki: wspolne dzialanie czarow "Void Orb Spell" (testowy, spells/scripts/attack/void_orb.lua)
-- i Void Gaze Occultisty (spells/scripts/witch/void_gaze.lua).
--
-- Czar przelaczany na AURAS (lib/core/auras.lua): postac dostaje efekt runiczny 65 "Singularity"
-- (czarna kula z dyskiem nad glowa) i co TICK ms z czarnego srodka kuli leca pociski w najblizsze
-- potwory w zasiegu RANGE kratek - po jednym na potwora, najwyzej MAX_BOLTS naraz. Te same slowa
-- gasza czar. W strefie ochronnej kula tylko wisi. Stan tylko w pamieci, gasnie przy wylogowaniu
-- i smierci. Pocisk to efekt czastek "void_orb_bolt" (opcode 70) - zwykly missile z Tibia.dat lata
-- tylko ze srodka kratki, a tu ma wyjsc dokladnie z kuli. Opis: notes/08-czary.md.

VOID_ORB = VOID_ORB or {}
VOID_ORB.auras = VOID_ORB.auras or {}   -- [nazwa aury] = {percent = liczba albo function(player)}

local RUNE_EFFECT = 65          -- "Singularity" w RUNE_EFFECTS (lib/core/runeeffects.lua)
local RANGE = 6                 -- kratki od gracza
local MAX_BOLTS = 8             -- ile pociskow naraz: po jednym w kazdego z najblizszych potworow
local TICK = 1000               -- ms miedzy strzalami
local TRAVEL_PER_TILE = 70      -- ms lotu pocisku na kratke
local TRAVEL_MIN = 180
local DAMAGE_TYPE = COMBAT_DEATHDAMAGE
local MAX_CHASE = RANGE + 3     -- cel, ktory w trakcie lotu uciekl dalej, nie obrywa
local HIT_EFFECT = 3088         -- efekt z Tibia.dat na trafionym potworze (wybor usera; podglad: /effect 3088)

-- Srodek czarnej kuli wzgledem srodka kratki gracza, w pikselach mapy: warstwa "void-core"
-- efektu 65 ma przesuniecie (-32, -32) od srodka sprite'a, a sprite jest rysowany 8 px
-- w lewo i w gore od srodka kratki. Zmiana polozenia kuli w runeeffects.lua = zmiana tutaj.
local ORB_OFFSET = {x = -40, y = -40}
-- Srodek sprite'a celu (to samo przesuniecie 8 px).
local TARGET_OFFSET = {x = -8, y = -8}

local function distance(a, b)
	return math.max(math.abs(a.x - b.x), math.abs(a.y - b.y))
end

-- Potwory (nie przywolania graczy) w zasiegu, na tym samym pietrze, w linii strzalu i poza
-- strefa ochronna - od najblizszego, najwyzej MAX_BOLTS. Zwraca liste {creature, range}.
local function enemiesInRange(player)
	local origin = player:getPosition()
	local found = {}
	for _, creature in ipairs(Game.getSpectators(origin, false, false, RANGE, RANGE, RANGE, RANGE) or {}) do
		if PROFESSION_SPELLS.isEnemy(player, creature) and creature:getHealth() > 0 then
			local position = creature:getPosition()
			local tile = Tile(position)
			local range = distance(origin, position)
			if position.z == origin.z and range <= RANGE
				and not (tile and tile:hasFlag(TILESTATE_PROTECTIONZONE))
				and origin:isSightClear(position) then
				found[#found + 1] = {creature = creature, range = range, id = creature:getId()}
			end
		end
	end
	-- przy rownej odleglosci decyduje id, zeby wybor nie skakal miedzy strzalami
	table.sort(found, function(a, b)
		if a.range ~= b.range then
			return a.range < b.range
		end
		return a.id < b.id
	end)
	for index = #found, MAX_BOLTS + 1, -1 do
		found[index] = nil
	end
	return found
end

local function hit(playerId, targetId, name)
	local player = Player(playerId)
	local target = Creature(targetId)
	local config = VOID_ORB.auras[name]
	if not player or not config or not target or target:getHealth() <= 0 then
		return
	end
	local position = target:getPosition()
	local origin = player:getPosition()
	if position.z ~= origin.z or distance(origin, position) > MAX_CHASE then
		return
	end
	local tile = Tile(position)
	if tile and tile:hasFlag(TILESTATE_PROTECTIONZONE) then
		return
	end

	position:sendMagicEffect(HIT_EFFECT)
	local minimum, maximum = SPELL_DAMAGE.values(player, "intelligence", "death")
	local factor = (type(config.percent) == "function" and config.percent(player) or config.percent) / 100
	minimum = math.min(-1, math.floor(minimum * factor))
	maximum = math.min(minimum, math.floor(maximum * factor))
	-- ostatni argument (hideHitEffect): bez domyslnych czarnych chmurek obrazen death - zostaje tylko HIT_EFFECT
	doTargetCombat(playerId, target, DAMAGE_TYPE, minimum, maximum, CONST_ME_NONE, ORIGIN_SPELL, false, false, false, true)
end

local function shoot(player, name)
	local origin = player:getPosition()
	local playerId = player:getId()
	for _, entry in ipairs(enemiesInRange(player)) do
		local target = entry.creature
		local travel = math.max(TRAVEL_MIN, entry.range * TRAVEL_PER_TILE)
		PARTICLES.playPath(origin, target:getPosition(), travel, "void_orb_bolt", {
			duration = travel,
			fromCreature = player, fromOffset = ORB_OFFSET,
			toCreature = target, toOffset = TARGET_OFFSET,
		})
		addEvent(hit, travel, playerId, entry.id, name)
	end
end

-- Kula to efekt runiczny w outficie (pole runeEffect aury, lib/core/rune_override.lua): wlasny wybor gracza
-- (storage 71000) zostaje nietkniety i wraca po zgaszeniu czaru.

-- Rejestruje czar-kule. config: name (nazwa aury w AURAS), messageOn, messageOff,
-- percent - obrazenia pocisku w % wspolnej formuly czarow (lib/core/spell_damage.lua, intelligence,
-- death); liczba albo function(player), liczona przy kazdym trafieniu.
function VOID_ORB.register(config)
	local name = config.name
	VOID_ORB.auras[name] = {percent = config.percent}
	AURAS.register({
		name = name,
		tick = TICK,
		mana = 0,
		messageOn = config.messageOn,
		messageOff = config.messageOff,
		runeEffect = RUNE_EFFECT,
		onTick = function(player)
			-- zmiana outfitu w oknie Outfits zdejmuje nieodblokowany efekt - kula wraca przy strzale
			shoot(player, name)
			return true
		end
	})
end
