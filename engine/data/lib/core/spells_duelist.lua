-- Czary Duelista (notes/28-czary-duelist.md): Slayer 701-712, Gladiator 801-812, Champion 901-912.
--
--   Slayer:    Wounded (wrog ponizej 40% zycia), dobicie (cull) ponizej progu, leech zycia, overkill
--              przechodzi na najblizszego wroga, trofea Headhunt.
--   Gladiator: blok z czarow - DODATKOWY rzut w haku otrzymanych obrazen (blok z ekwipunku i Fate rzuca
--              silnik i nie zglasza go do Lua), kontry po bloku, stosy Crowd's Favor, pierscien Colosseum.
--   Champion:  prowokacja (doChallengeCreature + znacznik w Lua), Valour z trafien w sprowokowanych,
--              Heroic Leap (celownik GROUND_FX), Living Legend.
--
-- Wspolna baza (lib/core/profession_spells.lua) wola haki onDealDamage / onTakeDamage / onKill
-- i refresh; skrypty czarow (data/spells/scripts/duelist/*.lua) wolaja DUELIST.cast(player, id, variant).
-- Banner of Valor (908) zostaje sztandarem z banners.lua (czeka na decyzje usera) - tu go nie ma.
-- Stan zyje w pamieci procesu (po wylogowaniu, smierci i restarcie przepada), tak jak AURAS.
--
-- Test: cd ~/tfs1098/server && lua5.4 tests/duelist_spells.lua. Silnik: LuaJIT (Lua 5.1).

-- /reload global wykonuje ten plik ponownie - stan graczy musi przezyc podmiane tabeli.
local previous = rawget(_G, "DUELIST")

DUELIST = {
	key = "duelist",
	-- Duelist i jego podklasy (vocations.xml).
	vocations = {[3] = true, [16] = true, [17] = true, [18] = true},

	-- Czary aktywne: id w drzewku -> nazwa w spells.xml (spellid = 10000 + id, blok spells/blocks/duelist.xml).
	spells = {
		[701] = "Slash", [702] = "Blood Leech", [703] = "Culling Strike", [704] = "Sever",
		[705] = "Vital Drain", [710] = "Massacre", [712] = "Death Dealer",
		[801] = "Riposte", [802] = "Parry", [803] = "Sand Toss", [804] = "Dragnet", [805] = "Arena Stance",
		[807] = "Shield Toss", [808] = "Blade Wall", [809] = "Salute the Crowd", [810] = "Colosseum",
		[812] = "Undefeated",
		[901] = "Valiant Strike", [902] = "Fortitude", [903] = "Taunt", [904] = "Impale",
		[905] = "Goading Presence", [907] = "Heroic Leap", [910] = "Crowning Blow", [912] = "Living Legend",
	},
	-- Pasywy: bez wpisu w spells.xml, dzialaja od 1 punktu (haki i ticker ponizej).
	passives = {
		[706] = "Merciless", [707] = "Overkill", [708] = "Endless Hunger", [709] = "Headhunt", [711] = "Bloodbound",
		[806] = "Counterattack", [811] = "Perfect Guard",
		[906] = "Unyielding", [909] = "Conqueror", [911] = "Renown",
	},

	-- Skalowanie z punktow: wartosc = base + perPoint * punkty (pary z rozpiski, "Liczby").
	-- damage = % obrazen broni (SPELL_DAMAGE.range ze Strength), czasy w sekundach, reszta w %.
	values = {
		[701] = {damage = {100, 5}, missing = {2, 0.2}},      -- Slash: + za kazde 10% brakujacego zycia celu
		[702] = {leech = {1, 0.2}},                           -- Blood Leech (aura)
		[703] = {damage = {80, 4}, cull = {8, 0.5}},          -- Culling Strike: prog dobicia
		[704] = {damage = {110, 5}, cleave = {50, 5}},        -- Sever: przebicie na sasiadow rannego
		[705] = {damage = {60, 3}, heal = {30, 3}},           -- Vital Drain: % zadanych obrazen
		[706] = {wounded = {40, 1.5}, slow = {10, 3}},        -- Merciless
		[707] = {carry = {25, 3}},                            -- Overkill
		[708] = {life = {1, 0.2}, mana = {0.5, 0.1}},         -- Endless Hunger
		[709] = {cull = {0.5, 0.15}, leech = {0.2, 0.1}},     -- Headhunt: za trofeum
		[710] = {damage = {140, 10}},                         -- Massacre (skoki: rules.massacre)
		[711] = {regain = {0, 2.5}},                          -- Bloodbound
		[712] = {duration = {8, 0.5}, leech = {5, 0.5}},      -- Death Dealer
		[801] = {damage = {100, 5}, afterBlock = {30, 3}},    -- Riposte
		[802] = {block = {20, 2}},                            -- Parry
		[803] = {damage = {40, 2}, blind = {2, 0.2}},         -- Sand Toss
		[804] = {damage = {80, 4}, net = {2, 0.2}},           -- Dragnet
		[805] = {block = {2, 1}},                             -- Arena Stance (aura)
		[806] = {damage = {50, 5}},                           -- Counterattack
		[807] = {damage = {60, 3}},                           -- Shield Toss: za kazde trafienie
		[808] = {duration = {2, 0.2}},                        -- Blade Wall
		[809] = {damage = {30, 3}},                           -- Salute the Crowd: za wlocznie
		[810] = {duration = {6, 0.5}, bonus = {10, 1}},       -- Colosseum
		[811] = {cap = {0, 1}, heal = {0.1, 0.05}},           -- Perfect Guard
		[812] = {duration = {4, 0.5}, damage = {50, 5}},      -- Undefeated
		[901] = {damage = {105, 5}, taunt = {3, 0.3}},        -- Valiant Strike
		[902] = {heal = {5, 0.5}, perTaunted = {1, 0.1}},     -- Fortitude
		[903] = {taunt = {3, 0.3}},                           -- Taunt
		[904] = {damage = {110, 5}},                          -- Impale
		[905] = {reserve = {26, -1}},                         -- Goading Presence: rezerwacja many
		[906] = {chance = {0, 10}},                           -- Unyielding
		[907] = {damage = {100, 5}, taunt = {2, 0.2}},        -- Heroic Leap
		[909] = {taunt = {2, 0.2}},                           -- Conqueror (Valour: rules.conqueror)
		[910] = {damage = {125, 5}, perValour = {1, 0.1}},    -- Crowning Blow
		[911] = {maxValour = {0, 1}, taunt = {0, 5}},         -- Renown
		[912] = {duration = {10, 1}},                         -- Living Legend
	},

	-- Czas rzucania (ms, lib/core/casting.lua): ruch przerywa i oddaje koszty.
	castTimes = {[705] = 400, [710] = 500, [810] = 800, [910] = 500},
	-- Aury za rezerwacje % maksymalnej many (Goading Presence: values[905].reserve, zalezy od punktow).
	reservations = {[702] = 20, [805] = 25},
	-- Koszt many z spells.xml, ktory czar oddaje (Culling Strike po dobiciu, Riposte po bloku).
	-- Test pilnuje, zeby zgadzal sie z blokiem w spells/blocks/duelist.xml.
	refundMana = {[703] = 12, [801] = 10},

	rules = {
		woundedBelow = 40,                -- % zycia: ranny (Merciless podnosi prog)
		bossCullFactor = 0.5,             -- bossy maja polowe progu dobicia
		deathDealerCullFactor = 2,
		overkill = {range = 2, carries = 2, deathDealerCarries = 8, delayMs = 150},
		massacre = {range = 3, jumps = 3, delayMs = 250},
		mercilessSlowMs = 2000,           -- spowolnienie rannego po trafieniu (odswiezane kolejnymi)
		trophies = {max = 3, durationMs = 60000},
		vitalDrainHealCap = 15,           -- % maks. zycia
		bloodbound = {windowMs = 2000, ticks = 4},

		blockCap = 75,                    -- kopia BLOCK_CHANCE_MAX z server/src/const.h
		parryCap = 90,
		parryMs = 3000,
		riposteWindowMs = 3000,
		blindBlock = 20,                  -- +% bloku przeciw oslepionym (Sand Toss)
		netSlow = 40,
		arenaSlow = 10,                   -- % szybkosci ruchu w Arena Stance
		bladeWallSlow = 30,
		counterCooldownMs = 1000,
		shieldToss = {range = 5, noBlockMs = 1000, returnMs = 400},
		sandToss = {length = 3},
		salute = {range = 4, blindMs = 2000},
		colosseum = {radius = 2, itemId = 1515}, -- marble pillar: solid, nie blokuje pociskow
		favor = {max = 10, durationMs = 10000, blockPerStack = 1, damagePerStack = 3, parryGain = 2},

		valour = {max = 20, perHit = 1, perKill = 3, damagePerPoint = 1, healPerPoint = 2,
			decayDelayMs = 6000, decayIntervalMs = 1000},
		tauntRange = 2,                   -- Taunt; 3 kratki przy 10 punktach
		fortitude = {range = 3, maxTaunted = 5},
		goading = {intervalMs = 3000, tauntMs = 3000},
		unyielding = {adjacent = 2},
		conqueror = {range = 2},
		heroicLeap = {range = 5, mana = 35, cooldownMs = 10000},
		crowningBlow = {range = 3, valourPerKill = 2},
		renownRange = 3,
		livingLegend = {range = 3, tauntMs = 2000},
		tickMs = 1000,
	},

	-- CONDITION_PARAM_SUBID warunkow na potworach (kontrakt: 20000 + id czaru).
	subIds = {mercilessSlow = 20706, netSlow = 20804},
}

local function emptyState()
	return {
		favor = {},       -- [gracz] = {stacks, expires}
		valour = {},      -- [gracz] = {amount, last} - zanik liczony leniwie od "last"
		trophies = {},    -- [gracz] = {koniec1, koniec2, ...}
		lastBlock = {},   -- [gracz] = ms ostatniego bloku z czarow (Riposte)
		lastCounter = {}, -- [gracz] = ms ostatniej kontry (Counterattack raz na sekunde)
		lastLeech = {},   -- [gracz] = ms ostatniego leechu (Bloodbound)
		regen = {},       -- [gracz] = {{perTick, left}, ...} (Bloodbound)
		buffs = {},       -- [gracz] = {parry = koniec, bladeWall = ..., undefeated, deathDealer, livingLegend, noBlock}
		speed = {},       -- [gracz] = {[klucz] = zmiana szybkosci} (Arena Stance, Blade Wall)
		colosseum = {},   -- [gracz] = {x, y, z, expires, pillars = {{x, y, z}, ...}}
		ticker = {},      -- [gracz] = id zdarzenia
		taunt = {},       -- [potwor] = {owner, expires}
		blind = {},       -- [potwor] = koniec
		net = {},         -- [potwor] = {owner, expires}
		culled = {},      -- [potwor] = true (Endless Hunger liczy dobite razy 3)
	}
end

DUELIST.state = type(previous) == "table" and previous.state or emptyState()

local function now()
	return os.mtime()
end

local function state()
	return DUELIST.state
end

local function tell(player, text)
	player:sendTextMessage(MESSAGE_STATUS_SMALL, text)
end

local function effect(position, kind)
	if position and kind then
		position:sendMagicEffect(kind)
	end
end

-- Napis z TEXT_EFFECTS (paczka RA, notes/27), a bez niej zwykly efekt.
local function textEffect(position, key, fallback)
	local text = TEXT_EFFECTS and TEXT_EFFECTS[key]
	effect(position, text or fallback)
end

local function later(callback, delay, ...)
	return addEvent(callback, math.max(0, math.floor(delay)), ...)
end

local function alive(creature)
	return creature ~= nil and not (creature.isRemoved and creature:isRemoved()) and creature:getHealth() > 0
end

local function chebyshev(a, b)
	return math.max(math.abs(a.x - b.x), math.abs(a.y - b.y))
end

local function key(x, y)
	return x .. ":" .. y
end

-- ------------------------------------------------------------------
-- Punkty i liczby
-- ------------------------------------------------------------------

function DUELIST.isDuelist(player)
	local vocation = player and player:getVocation()
	return vocation ~= nil and DUELIST.vocations[vocation:getId()] == true
end

-- Surowe punkty 0..10 (pasyw dziala od 1).
function DUELIST.points(player, spellId)
	local points = PROFESSION_SPELLS and PROFESSION_SPELLS.points(player, spellId) or 0
	return math.max(0, math.min(SPELL_TREE and SPELL_TREE.maxPoints or 10, points))
end

function DUELIST.has(player, spellId)
	return DUELIST.points(player, spellId) >= 1
end

-- Czar aktywny liczy sie zawsze z >= 1 punktem (bez punktu sie nie rzuci - bramka w onSpellCheck).
function DUELIST.value(player, spellId, field, points)
	local pair = DUELIST.values[spellId][field]
	points = points or DUELIST.points(player, spellId)
	if DUELIST.spells[spellId] then
		points = math.max(1, points)
	end
	return pair[1] + pair[2] * points
end

-- Czas w ms z pola w sekundach (zaokraglony - 2.2 * 1000 to w liczbach zmiennoprzecinkowych 2200.0000000000005).
function DUELIST.ms(player, spellId, field, points)
	return math.floor(DUELIST.value(player, spellId, field, points) * 1000 + 0.5)
end

-- Przedzial obrazen (wartosci DODATNIE): bron + Strength razy percent %, plus stala dokladka.
function DUELIST.damageRange(player, percent, flat)
	local minimum, maximum = SPELL_DAMAGE.range(player, "strength", "physical")
	flat = math.floor(flat or 0)
	return math.floor(minimum * percent / 100) + flat, math.floor(maximum * percent / 100) + flat
end

-- ------------------------------------------------------------------
-- Cele i geometria
-- ------------------------------------------------------------------

local DIRECTIONS = {
	[DIRECTION_NORTH or 0] = {0, -1}, [DIRECTION_EAST or 1] = {1, 0},
	[DIRECTION_SOUTH or 2] = {0, 1}, [DIRECTION_WEST or 3] = {-1, 0},
	[DIRECTION_SOUTHWEST or 4] = {-1, 1}, [DIRECTION_SOUTHEAST or 5] = {1, 1},
	[DIRECTION_NORTHWEST or 6] = {-1, -1}, [DIRECTION_NORTHEAST or 7] = {1, -1},
}

function DUELIST.directionVector(direction)
	local v = DIRECTIONS[direction] or {0, 1}
	return v[1], v[2]
end

function DUELIST.isEnemy(player, creature)
	return PROFESSION_SPELLS.isEnemy(player, creature, false) and alive(creature)
end

-- Wrogowie (potwory, bez graczy) w promieniu wokol pozycji, zywi i w linii wzroku od tej pozycji.
function DUELIST.enemiesNear(player, position, range, exclude)
	local result = {}
	for _, creature in ipairs(PROFESSION_SPELLS.enemiesAround(player, position, range, range, false)) do
		if alive(creature) and not (exclude and exclude[creature:getId()]) then
			local p = creature:getPosition()
			if p.z == position.z and chebyshev(p, position) <= range
					and (chebyshev(p, position) == 0 or position:isSightClear(p, true)) then
				result[#result + 1] = creature
			end
		end
	end
	return result
end

function DUELIST.nearestEnemy(player, position, range, exclude)
	local best, bestDistance
	for _, creature in ipairs(DUELIST.enemiesNear(player, position, range, exclude)) do
		local distance = chebyshev(creature:getPosition(), position)
		if distance > 0 and (not best or distance < bestDistance) then
			best, bestDistance = creature, distance
		end
	end
	return best
end

-- Wrogowie stojacy na podanych kratkach (lista {x, y}), widoczni z pozycji gracza.
function DUELIST.enemiesOn(player, tiles)
	local wanted = {}
	local reach = 0
	local origin = player:getPosition()
	for _, t in ipairs(tiles) do
		wanted[key(t.x, t.y)] = true
		reach = math.max(reach, chebyshev(t, origin))
	end
	local result = {}
	for _, creature in ipairs(DUELIST.enemiesNear(player, origin, reach)) do
		local p = creature:getPosition()
		if wanted[key(p.x, p.y)] then
			result[#result + 1] = creature
		end
	end
	return result
end

-- Kratki linii od gracza w kierunku (dx, dy), do `length`; konczy sie na kratce, ktora blokuje pociski.
function DUELIST.lineTiles(origin, dx, dy, length)
	local tiles = {}
	for step = 1, length do
		local position = Position(origin.x + dx * step, origin.y + dy * step, origin.z)
		local tile = Tile(position)
		if not tile or (CONST_PROP_BLOCKPROJECTILE and tile:hasProperty(CONST_PROP_BLOCKPROJECTILE)) then
			break
		end
		tiles[#tiles + 1] = position
	end
	return tiles
end

-- Stozek przed graczem: rzad 1 = 1 kratka, rzad 2 = 3, rzad 3 = 5 (kierunki proste).
function DUELIST.coneTiles(origin, dx, dy, length)
	local tiles = {}
	local px, py = -dy, dx -- prostopadle
	for step = 1, length do
		for side = -(step - 1), step - 1 do
			local position = Position(origin.x + dx * step + px * side, origin.y + dy * step + py * side, origin.z)
			if origin:isSightClear(position, true) then
				tiles[#tiles + 1] = position
			end
		end
	end
	return tiles
end

function DUELIST.ringTiles(center, radius)
	local tiles = {}
	for dy = -radius, radius do
		for dx = -radius, radius do
			if math.max(math.abs(dx), math.abs(dy)) == radius then
				tiles[#tiles + 1] = Position(center.x + dx, center.y + dy, center.z)
			end
		end
	end
	return tiles
end

function DUELIST.isBoss(creature)
	local monsterType = creature and creature.getType and creature:getType()
	return monsterType ~= nil and monsterType.isBoss ~= nil and monsterType:isBoss() == true
end

local function targetOf(player, variant)
	local number = variant and variant.getNumber and variant:getNumber()
	local creature = number and number ~= 0 and Creature(number) or nil
	return creature or player:getTarget()
end

-- ------------------------------------------------------------------
-- Trafienie z kontekstem (hak onDealDamage czyta DUELIST.current)
-- ------------------------------------------------------------------

-- Zadaje obrazenia fizyczne (DODATNIE min/max) z kontekstem czaru: opts.cull, opts.chain (Massacre
-- zbiera overkill sam), opts.carry (glebokosc przeniesienia overkill), opts.effect, opts.spellId.
-- Zwraca kontekst: dealt (zadane), killed, overkill, culled.
function DUELIST.hit(player, target, minimum, maximum, opts)
	opts = opts or {}
	local context = {
		playerId = player:getId(), targetId = target:getId(), spellId = opts.spellId,
		cull = opts.cull, chain = opts.chain, carry = opts.carry or 0, dealt = 0,
	}
	local outer = DUELIST.current
	DUELIST.current = context
	local ok, err = pcall(doTargetCombat, player:getId(), target, COMBAT_PHYSICALDAMAGE,
		-math.max(0, minimum), -math.max(0, maximum), opts.effect or CONST_ME_HITAREA, ORIGIN_SPELL, true)
	DUELIST.current = outer
	if not ok then
		print("[DUELIST] doTargetCombat: " .. tostring(err))
	end
	return context
end

function DUELIST.strike(player, target, spellId, percent, opts)
	opts = opts or {}
	opts.spellId = opts.spellId or spellId
	local minimum, maximum = DUELIST.damageRange(player, percent, opts.flat)
	return DUELIST.hit(player, target, minimum, maximum, opts)
end

-- ------------------------------------------------------------------
-- Slayer: rani, dobicie, leech, overkill, trofea
-- ------------------------------------------------------------------

function DUELIST.woundedBelow(player)
	if DUELIST.has(player, 706) then
		return DUELIST.value(player, 706, "wounded")
	end
	return DUELIST.rules.woundedBelow
end

-- health = zycie celu do sprawdzenia (domyslnie obecne).
function DUELIST.isWounded(player, target, health)
	health = health or target:getHealth()
	return health * 100 < DUELIST.woundedBelow(player) * math.max(1, target:getMaxHealth())
end

function DUELIST.trophiesOf(player)
	local list = state().trophies[player:getId()]
	if not list then
		return 0
	end
	local t, kept = now(), {}
	for _, expires in ipairs(list) do
		if expires > t then
			kept[#kept + 1] = expires
		end
	end
	state().trophies[player:getId()] = #kept > 0 and kept or nil
	return #kept
end

function DUELIST.addTrophy(player)
	local count = DUELIST.trophiesOf(player)
	local list = state().trophies[player:getId()] or {}
	table.sort(list)
	if count >= DUELIST.rules.trophies.max then
		table.remove(list, 1) -- najstarsze trofeum ustepuje nowemu
	end
	list[#list + 1] = now() + DUELIST.rules.trophies.durationMs
	state().trophies[player:getId()] = list
	tell(player, string.format("Headhunt: %d/%d trophies.", #list, DUELIST.rules.trophies.max))
	return #list
end

function DUELIST.buffActive(player, name)
	local buffs = state().buffs[player:getId()]
	local expires = buffs and buffs[name]
	if not expires then
		return false
	end
	if expires <= now() then
		buffs[name] = nil
		return false
	end
	return true
end

function DUELIST.setBuff(player, name, durationMs)
	local buffs = state().buffs[player:getId()] or {}
	buffs[name] = now() + durationMs
	state().buffs[player:getId()] = buffs
end

-- Prog dobicia w % maksymalnego zycia celu.
function DUELIST.cullThreshold(player, target)
	local threshold = DUELIST.value(player, 703, "cull", math.max(1, DUELIST.points(player, 703)))
	if DUELIST.has(player, 709) then
		threshold = threshold + DUELIST.trophiesOf(player) * DUELIST.value(player, 709, "cull")
	end
	if DUELIST.isBoss(target) then
		threshold = threshold * DUELIST.rules.bossCullFactor
	end
	if DUELIST.buffActive(player, "deathDealer") then
		threshold = threshold * DUELIST.rules.deathDealerCullFactor
	end
	return threshold
end

-- Leech w %: z obrazen fizycznych (Blood Leech) i ze wszystkich (trofea, Death Dealer).
function DUELIST.leechPercents(player)
	local physical, all = 0, 0
	if AURAS and AURAS.isActive(player, "Blood Leech") then
		physical = DUELIST.value(player, 702, "leech")
	end
	if DUELIST.has(player, 709) then
		all = all + DUELIST.trophiesOf(player) * DUELIST.value(player, 709, "leech")
	end
	if DUELIST.buffActive(player, "deathDealer") then
		all = all + DUELIST.value(player, 712, "leech")
	end
	return physical, all
end

function DUELIST.leech(player, dealt, physicalDealt)
	local physical, all = DUELIST.leechPercents(player)
	local amount = math.floor(physicalDealt * physical / 100 + dealt * all / 100)
	if amount < 1 then
		return 0
	end
	state().lastLeech[player:getId()] = now()
	if player:getHealth() < player:getMaxHealth() then
		player:addHealth(amount)
	end
	return amount
end

-- Overkill: czesc nadwyzki ponad zycie zabitego leci na najblizszego wroga w 2 kratkach.
function DUELIST.carryOverkill(player, target, overkill, depth)
	local deathDealer = DUELIST.buffActive(player, "deathDealer")
	if not deathDealer and not DUELIST.has(player, 707) then
		return false
	end
	local limit = deathDealer and DUELIST.rules.overkill.deathDealerCarries or DUELIST.rules.overkill.carries
	if depth >= limit then
		return false
	end
	local percent = deathDealer and 100 or DUELIST.value(player, 707, "carry")
	local amount = math.floor(overkill * percent / 100)
	if amount < 1 then
		return false
	end
	local p = target:getPosition()
	later(DUELIST.carryEvent, DUELIST.rules.overkill.delayMs, player:getId(), target:getId(), p.x, p.y, p.z, amount, depth + 1)
	return true
end

function DUELIST.carryEvent(playerId, fromId, x, y, z, amount, depth)
	local player = Player(playerId)
	if not player then
		return
	end
	local from = Position(x, y, z)
	local victim = DUELIST.nearestEnemy(player, from, DUELIST.rules.overkill.range, {[fromId] = true})
	if not victim then
		return
	end
	from:sendDistanceEffect(victim:getPosition(), CONST_ANI_WHIRLWINDSWORD)
	textEffect(from, "overkill", CONST_ME_EXPLOSIONHIT)
	DUELIST.hit(player, victim, amount, amount, {spellId = 707, carry = depth, effect = CONST_ME_EXPLOSIONHIT})
end

-- ------------------------------------------------------------------
-- Gladiator: blok, Crowd's Favor, kontry
-- ------------------------------------------------------------------

function DUELIST.favorOf(player)
	local entry = state().favor[player:getId()]
	if not entry then
		return 0
	end
	if entry.expires <= now() then
		state().favor[player:getId()] = nil
		return 0
	end
	return entry.stacks
end

-- Nowy stos odswieza czas wszystkich.
function DUELIST.addFavor(player, count, quiet)
	local before = DUELIST.favorOf(player)
	local stacks = math.min(DUELIST.rules.favor.max, before + math.max(0, count))
	if stacks <= 0 then
		return 0
	end
	state().favor[player:getId()] = {stacks = stacks, expires = now() + DUELIST.rules.favor.durationMs}
	if not quiet and stacks ~= before then
		tell(player, string.format("Crowd's Favor: %d/%d.", stacks, DUELIST.rules.favor.max))
	end
	return stacks
end

function DUELIST.consumeFavor(player)
	local stacks = DUELIST.favorOf(player)
	state().favor[player:getId()] = nil
	return stacks
end

local function marked(list, creature)
	local id = creature and creature:getId()
	local entry = id and list[id]
	if not entry then
		return nil
	end
	local expires = type(entry) == "table" and entry.expires or entry
	if expires <= now() then
		list[id] = nil
		return nil
	end
	return entry
end

function DUELIST.isBlinded(creature)
	return marked(state().blind, creature) ~= nil
end

function DUELIST.blind(player, creature, durationMs)
	state().blind[creature:getId()] = now() + durationMs
	textEffect(creature:getPosition(), "dazzled", CONST_ME_YELLOWSMOKE)
end

function DUELIST.isNettedBy(player, creature)
	local entry = marked(state().net, creature)
	return entry ~= nil and entry.owner == player:getId()
end

-- Spowolnienie potwora: paraliz silnika z wlasnym subId (rozne zrodla sie nie nadpisuja).
function DUELIST.slowCreature(creature, subId, percent, durationMs)
	local condition = Condition(CONDITION_PARALYZE)
	condition:setParameter(CONDITION_PARAM_SUBID, subId)
	condition:setParameter(CONDITION_PARAM_TICKS, durationMs)
	condition:setFormula(-percent / 100, 0, -percent / 100, 0)
	creature:addCondition(condition)
end

-- Wlasne spowolnienie postaci (Arena Stance, Blade Wall): changeSpeed, zapamietane, zeby oddac dokladnie.
-- Paraliz silnika odpadal: zdejmuja go czary leczace (dispel), a Unyielding go usuwa.
function DUELIST.slowSelf(player, name, percent)
	DUELIST.restoreSpeed(player, name)
	local delta = -math.floor(player:getBaseSpeed() * percent / 100)
	if delta == 0 then
		return
	end
	player:changeSpeed(delta)
	local speeds = state().speed[player:getId()] or {}
	speeds[name] = delta
	state().speed[player:getId()] = speeds
end

function DUELIST.restoreSpeed(player, name)
	local speeds = state().speed[player:getId()]
	local delta = speeds and speeds[name]
	if delta then
		player:changeSpeed(-delta)
		speeds[name] = nil
	end
end

function DUELIST.blockCap(player)
	local cap = DUELIST.rules.blockCap
	if DUELIST.has(player, 811) then
		cap = cap + DUELIST.value(player, 811, "cap")
	end
	if DUELIST.buffActive(player, "parry") then
		cap = math.max(cap, DUELIST.rules.parryCap)
	end
	return cap
end

-- Szansa (0..100) DODATKOWEGO rzutu na blok w haku. Silnik rzucil juz swoja szanse (ekwipunek
-- i Fate, player:getBlockChance()) i nie trafil - liczymy tak, zeby laczna szansa wyszla
-- min(sufit, silnik + premia z czarow). Czary silnik zawsze przepuszcza, wiec tam rzut jest jedyny.
function DUELIST.blockChance(player, attacker, origin)
	local melee, ranged, spell = origin == ORIGIN_MELEE, origin == ORIGIN_RANGED, origin == ORIGIN_SPELL
	if not (melee or ranged or spell) or not attacker then
		return 0
	end
	if DUELIST.buffActive(player, "noBlock") then
		return 0
	end
	if melee or ranged then
		if DUELIST.buffActive(player, "undefeated") then
			return 100
		end
		if ranged and DUELIST.buffActive(player, "bladeWall") then
			return 100
		end
		if DUELIST.isNettedBy(player, attacker) then
			return 100
		end
	end
	local arena = AURAS and AURAS.isActive(player, "Arena Stance")
	local bonus = DUELIST.favorOf(player) * DUELIST.rules.favor.blockPerStack
	if DUELIST.buffActive(player, "parry") then
		bonus = bonus + DUELIST.value(player, 802, "block")
	end
	if arena then
		bonus = bonus + DUELIST.value(player, 805, "block")
	end
	if DUELIST.isBlinded(attacker) then
		bonus = bonus + DUELIST.rules.blindBlock
	end
	local engine = player.getBlockChance and player:getBlockChance() or 0
	local total = math.min(DUELIST.blockCap(player), engine + bonus)
	if spell then
		-- Arena Stance: czary z polowa szansy na blok
		return arena and total / 2 or 0
	end
	if total <= engine or engine >= 100 then
		return 0
	end
	return (total - engine) * 100 / (100 - engine)
end

function DUELIST.rollBlock(player, attacker, origin)
	local chance = DUELIST.blockChance(player, attacker, origin)
	return chance > 0 and (chance >= 100 or math.random(10000) <= chance * 100)
end

-- Mnoznik obrazen kontr (Riposte, Counterattack, Undefeated): stosy Favor i Colosseum.
function DUELIST.counterFactor(player)
	local factor = 1 + DUELIST.favorOf(player) * DUELIST.rules.favor.damagePerStack / 100
	if DUELIST.insideColosseum(player) then
		factor = factor * (1 + DUELIST.value(player, 810, "bonus") / 100)
	end
	return factor
end

function DUELIST.counterEvent(playerId, attackerId, spellId, percent)
	local player = Player(playerId)
	local attacker = Creature(attackerId)
	if not player or not alive(attacker) then
		return
	end
	local origin = player:getPosition()
	local p = attacker:getPosition()
	if p.z ~= origin.z or chebyshev(p, origin) > 7 or not origin:isSightClear(p, true) then
		return
	end
	if chebyshev(p, origin) > 1 then
		origin:sendDistanceEffect(p, CONST_ANI_WHIRLWINDSWORD)
	end
	textEffect(origin, "riposte", CONST_ME_BLOCKHIT)
	DUELIST.strike(player, attacker, spellId, percent * DUELIST.counterFactor(player), {effect = CONST_ME_HITAREA})
end

-- Gracz zablokowal cios (rzut z czarow): Favor, Perfect Guard, Counterattack, Undefeated.
function DUELIST.onBlock(player, attacker, origin)
	local t = now()
	local playerId = player:getId()
	state().lastBlock[playerId] = t
	local parry = DUELIST.buffActive(player, "parry")
	textEffect(player:getPosition(), parry and "parry" or "block", CONST_ME_BLOCKHIT)
	DUELIST.addFavor(player, parry and DUELIST.rules.favor.parryGain or 1, true)
	if DUELIST.has(player, 811) then
		local heal = math.floor(player:getMaxHealth() * DUELIST.value(player, 811, "heal") / 100)
		if heal > 0 then
			DUELIST.heal(player, heal)
		end
	end
	local attackerId = attacker:getId()
	if origin == ORIGIN_MELEE and DUELIST.has(player, 806)
			and t - (state().lastCounter[playerId] or -math.huge) >= DUELIST.rules.counterCooldownMs then
		state().lastCounter[playerId] = t
		later(DUELIST.counterEvent, 0, playerId, attackerId, 806, DUELIST.value(player, 806, "damage"))
	end
	if (origin == ORIGIN_MELEE or origin == ORIGIN_RANGED) and DUELIST.buffActive(player, "undefeated") then
		later(DUELIST.counterEvent, 0, playerId, attackerId, 812, DUELIST.value(player, 812, "damage"))
	end
end

-- ------------------------------------------------------------------
-- Colosseum
-- ------------------------------------------------------------------

local function pillarAllowed(position)
	local tile = Tile(position)
	if not tile or not tile:getGround() then
		return false
	end
	if tile:hasProperty(CONST_PROP_BLOCKSOLID) or tile:getHouse() or tile:getCreatureCount() > 0 then
		return false
	end
	for _, flag in ipairs({TILESTATE_PROTECTIONZONE, TILESTATE_FLOORCHANGE, TILESTATE_TELEPORT,
			TILESTATE_DEPOT, TILESTATE_MAILBOX, TILESTATE_BED}) do
		if flag and tile:hasFlag(flag) then
			return false
		end
	end
	return true
end

function DUELIST.removeColosseum(playerId)
	local arena = state().colosseum[playerId]
	if not arena then
		return false
	end
	state().colosseum[playerId] = nil
	local itemId = DUELIST.rules.colosseum.itemId
	for _, p in ipairs(arena.pillars) do
		local position = Position(p.x, p.y, p.z)
		local tile = Tile(position)
		local item = tile and tile:getItemById(itemId)
		if item then
			item:remove()
			effect(position, CONST_ME_POFF)
		end
	end
	return true
end

function DUELIST.placeColosseum(player)
	local playerId = player:getId()
	DUELIST.removeColosseum(playerId)
	local center = player:getPosition()
	local arena = {x = center.x, y = center.y, z = center.z, pillars = {},
		expires = now() + DUELIST.ms(player, 810, "duration")}
	for _, position in ipairs(DUELIST.ringTiles(center, DUELIST.rules.colosseum.radius)) do
		if pillarAllowed(position) then
			local item = Game.createItem(DUELIST.rules.colosseum.itemId, 1, position)
			if item then
				arena.pillars[#arena.pillars + 1] = {x = position.x, y = position.y, z = position.z}
				effect(position, CONST_ME_STONES)
			end
		end
	end
	state().colosseum[playerId] = arena
	DUELIST.ensureTicker(player)
	return arena
end

function DUELIST.insideColosseum(player)
	local arena = state().colosseum[player:getId()]
	if not arena or arena.expires <= now() then
		return false
	end
	local p = player:getPosition()
	return p.z == arena.z and math.max(math.abs(p.x - arena.x), math.abs(p.y - arena.y)) < DUELIST.rules.colosseum.radius
end

-- ------------------------------------------------------------------
-- Champion: prowokacja i Valour
-- ------------------------------------------------------------------

function DUELIST.isTauntedBy(player, creature)
	local entry = marked(state().taunt, creature)
	return entry ~= nil and entry.owner == player:getId()
end

function DUELIST.maxValour(player)
	local maximum = DUELIST.rules.valour.max
	if DUELIST.has(player, 911) then
		maximum = maximum + math.floor(DUELIST.value(player, 911, "maxValour"))
	end
	return maximum
end

-- Valour traci 1 punkt na sekunde po 6 s bez trafienia sprowokowanego (leniwie od "last").
function DUELIST.valourOf(player)
	local maximum = DUELIST.maxValour(player)
	if DUELIST.buffActive(player, "livingLegend") then
		return maximum
	end
	local entry = state().valour[player:getId()]
	if not entry then
		return 0
	end
	local rules = DUELIST.rules.valour
	local idle = now() - entry.last
	local amount = entry.amount
	if idle > rules.decayDelayMs then
		amount = amount - (math.floor((idle - rules.decayDelayMs) / rules.decayIntervalMs) + 1)
	end
	amount = math.max(0, math.min(maximum, amount))
	if amount == 0 then
		state().valour[player:getId()] = nil
	end
	return amount
end

function DUELIST.addValour(player, count, quiet)
	count = math.floor(count)
	if count <= 0 then
		return DUELIST.valourOf(player)
	end
	local before = DUELIST.valourOf(player)
	local amount = math.min(DUELIST.maxValour(player), before + count)
	state().valour[player:getId()] = {amount = amount, last = now()}
	if not quiet and amount ~= before then
		tell(player, string.format("Valour: %d/%d.", amount, DUELIST.maxValour(player)))
	end
	DUELIST.ensureTicker(player)
	return amount
end

-- Premie z Valour sa podwojone w Living Legend.
function DUELIST.valourBonus(player, perPoint)
	local factor = DUELIST.buffActive(player, "livingLegend") and 2 or 1
	return DUELIST.valourOf(player) * perPoint * factor / 100
end

-- Leczenie Duelista: +2% za punkt Valour (tylko leczenie z czarow Duelista - patrz Stan wdrozenia).
function DUELIST.heal(player, amount)
	amount = math.floor(amount * (1 + DUELIST.valourBonus(player, DUELIST.rules.valour.healPerPoint)))
	if amount > 0 then
		player:addHealth(amount)
	end
	return amount
end

-- Czas prowokacji: Renown wydluza ja przy maksymalnym Valour.
function DUELIST.tauntDuration(player, ms)
	if DUELIST.has(player, 911) and DUELIST.valourOf(player) >= DUELIST.maxValour(player) then
		ms = ms * (1 + DUELIST.value(player, 911, "taunt") / 100)
	end
	return math.floor(ms)
end

-- Prowokacja: silnik (doChallengeCreature) przestawia cel potwora i trzyma go 8 s; Lua pamieta,
-- kto i do kiedy go sprowokowal (Valour, Fortitude, Unyielding, Conqueror). Graczy nie prowokuje.
function DUELIST.taunt(player, creature, ms)
	if not DUELIST.isEnemy(player, creature) then
		return false
	end
	local monsterType = creature.getType and creature:getType()
	if monsterType and monsterType.isChallengeable and not monsterType:isChallengeable() then
		return false
	end
	ms = DUELIST.tauntDuration(player, ms)
	local entry = state().taunt[creature:getId()]
	local expires = now() + ms
	if entry and entry.owner == player:getId() and entry.expires > expires then
		expires = entry.expires
	end
	state().taunt[creature:getId()] = {owner = player:getId(), expires = expires}
	doChallengeCreature(player, creature)
	effect(creature:getPosition(), CONST_ME_SOUND_RED)
	DUELIST.ensureTicker(player)
	return true
end

function DUELIST.tauntAround(player, position, range, ms, exclude)
	local count = 0
	for _, creature in ipairs(DUELIST.enemiesNear(player, position, range, exclude)) do
		if DUELIST.taunt(player, creature, ms) then
			count = count + 1
		end
	end
	return count
end

function DUELIST.tauntedNear(player, range)
	local count = 0
	for _, creature in ipairs(DUELIST.enemiesNear(player, player:getPosition(), range)) do
		if DUELIST.isTauntedBy(player, creature) then
			count = count + 1
		end
	end
	return count
end

-- Czy gracz ma jeszcze jakiegos sprowokowanego potwora (sprzata wygasle wpisy po drodze).
function DUELIST.hasTaunted(playerId)
	local t, found = now(), false
	for creatureId, entry in pairs(state().taunt) do
		if entry.expires <= t then
			state().taunt[creatureId] = nil
		elseif entry.owner == playerId then
			found = true
		end
	end
	return found
end

function DUELIST.unyieldingActive(player)
	return DUELIST.has(player, 906) and DUELIST.tauntedNear(player, 1) >= DUELIST.rules.unyielding.adjacent
end

-- ------------------------------------------------------------------
-- Ticker: Colosseum (Favor co sekunde), Blade Wall, Living Legend, Bloodbound, Unyielding, Renown
-- ------------------------------------------------------------------

local function tickRegen(player)
	local list = state().regen[player:getId()]
	if not list then
		return false
	end
	local total, kept = 0, {}
	for _, entry in ipairs(list) do
		total = total + entry.perTick
		entry.left = entry.left - 1
		if entry.left > 0 then
			kept[#kept + 1] = entry
		end
	end
	if total >= 1 and player:getHealth() < player:getMaxHealth() then
		player:addHealth(math.floor(total))
	end
	state().regen[player:getId()] = #kept > 0 and kept or nil
	return #kept > 0
end

function DUELIST.tick(playerId)
	state().ticker[playerId] = nil
	local player = Player(playerId)
	if not player then
		return
	end
	local busy = false
	local t = now()

	local arena = state().colosseum[playerId]
	if arena then
		if arena.expires <= t then
			DUELIST.removeColosseum(playerId)
		else
			busy = true
			if DUELIST.insideColosseum(player) then
				DUELIST.addFavor(player, 1, true)
			end
		end
	end

	local speeds = state().speed[playerId]
	if speeds and speeds.bladeWall then
		if DUELIST.buffActive(player, "bladeWall") then
			busy = true
		else
			DUELIST.restoreSpeed(player, "bladeWall")
		end
	end

	if DUELIST.buffActive(player, "livingLegend") then
		busy = true
		state().valour[playerId] = {amount = DUELIST.maxValour(player), last = t}
		DUELIST.tauntAround(player, player:getPosition(), DUELIST.rules.livingLegend.range, DUELIST.rules.livingLegend.tauntMs)
	end

	if tickRegen(player) then
		busy = true
	end

	if DUELIST.hasTaunted(playerId) then
		busy = true
		if DUELIST.unyieldingActive(player) then
			player:removeCondition(CONDITION_PARALYZE)
		end
		-- Renown: Valour nie zanika, dopoki sprowokowany wrog jest w 3 kratkach
		local entry = state().valour[playerId]
		if entry and DUELIST.has(player, 911) and DUELIST.tauntedNear(player, DUELIST.rules.renownRange) > 0 then
			entry.amount = DUELIST.valourOf(player)
			entry.last = t
		end
	end
	if state().valour[playerId] and DUELIST.valourOf(player) > 0 then
		busy = true
	end

	if busy then
		state().ticker[playerId] = later(DUELIST.tick, DUELIST.rules.tickMs, playerId)
	end
end

function DUELIST.ensureTicker(player)
	local playerId = player:getId()
	if not state().ticker[playerId] then
		state().ticker[playerId] = later(DUELIST.tick, DUELIST.rules.tickMs, playerId)
	end
end

-- ------------------------------------------------------------------
-- Haki wspolnej bazy
-- ------------------------------------------------------------------

function DUELIST.onDealDamage(player, target, primary, primaryType, secondary, secondaryType, origin, source)
	if origin == ORIGIN_CONDITION or (source and source:getId() ~= player:getId()) then
		return primary, primaryType, secondary, secondaryType
	end
	local context = DUELIST.current
	if context and (context.playerId ~= player:getId() or context.targetId ~= target:getId()) then
		context = nil
	end
	local enemy = PROFESSION_SPELLS.isEnemy(player, target, false)
	local health = target:getHealth()
	local maxHealth = math.max(1, target:getMaxHealth())

	-- Valour: wiecej obrazen przeciw sprowokowanym
	local taunted = enemy and DUELIST.isTauntedBy(player, target)
	if taunted then
		local factor = 1 + DUELIST.valourBonus(player, DUELIST.rules.valour.damagePerPoint)
		primary, secondary = primary * factor, secondary * factor
	end
	primary, secondary = math.floor(primary), math.floor(secondary)
	local total = primary + secondary

	-- dobicie: zostaloby nie wiecej niz prog -> cios zabiera reszte
	if enemy and total < health and ((context and context.cull) or DUELIST.buffActive(player, "deathDealer")) then
		local remaining = health - total
		if remaining * 100 <= DUELIST.cullThreshold(player, target) * maxHealth then
			primary = primary + remaining
			total = health
			state().culled[target:getId()] = true
			if context then
				context.culled = true
			end
			effect(target:getPosition(), CONST_ME_MORTAREA)
		end
	end

	local dealt = math.min(total, health)
	if context then
		context.dealt = context.dealt + dealt
	end
	if total >= health and health > 0 then
		if context then
			context.killed = true
			context.overkill = total - health
		end
		if enemy and total > health and not (context and context.chain) then
			DUELIST.carryOverkill(player, target, total - health, context and context.carry or 0)
		end
	end

	-- leech (fizyczny udzial z Blood Leech, calosc z trofeow i Death Dealer)
	if dealt > 0 then
		local physical = (primaryType == COMBAT_PHYSICALDAMAGE and primary or 0)
			+ (secondaryType == COMBAT_PHYSICALDAMAGE and secondary or 0)
		DUELIST.leech(player, dealt, total > 0 and dealt * physical / total or 0)
	end

	-- Valour z trafien w sprowokowanych (+ szansa Unyielding)
	if taunted then
		local gain = DUELIST.rules.valour.perHit
		if DUELIST.unyieldingActive(player) and math.random(100) <= DUELIST.value(player, 906, "chance") then
			gain = gain + 1
		end
		DUELIST.addValour(player, gain, true)
	end

	-- Merciless: ranny wrog zwalnia
	if enemy and total < health and DUELIST.has(player, 706) and DUELIST.isWounded(player, target, health - total) then
		DUELIST.slowCreature(target, DUELIST.subIds.mercilessSlow, DUELIST.value(player, 706, "slow"), DUELIST.rules.mercilessSlowMs)
	end
	return primary, primaryType, secondary, secondaryType
end

function DUELIST.onTakeDamage(player, attacker, primary, primaryType, secondary, secondaryType, origin)
	if not attacker or attacker:getId() == player:getId() or origin == ORIGIN_CONDITION or primary + secondary <= 0 then
		return primary, primaryType, secondary, secondaryType
	end
	if DUELIST.rollBlock(player, attacker, origin) then
		DUELIST.onBlock(player, attacker, origin)
		return 0, primaryType, 0, secondaryType
	end
	DUELIST.bloodbound(player, primary + secondary)
	return primary, primaryType, secondary, secondaryType
end

-- Bloodbound: po leechu w ostatnich 2 s czesc otrzymanych obrazen wraca w 4 ratach co sekunde.
function DUELIST.bloodbound(player, damage)
	if not DUELIST.has(player, 711) then
		return 0
	end
	local last = state().lastLeech[player:getId()]
	if not last or now() - last > DUELIST.rules.bloodbound.windowMs then
		return 0
	end
	local amount = damage * DUELIST.value(player, 711, "regain") / 100
	if amount <= 0 then
		return 0
	end
	local ticks = DUELIST.rules.bloodbound.ticks
	local list = state().regen[player:getId()] or {}
	list[#list + 1] = {perTick = amount / ticks, left = ticks}
	state().regen[player:getId()] = list
	DUELIST.ensureTicker(player)
	return amount
end

function DUELIST.onKill(player, target)
	if not target then
		return
	end
	local targetId = target:getId()
	local culled = state().culled[targetId]
	state().culled[targetId] = nil
	state().blind[targetId] = nil
	state().net[targetId] = nil

	-- Endless Hunger: zycie i mana za zabojstwo, dobite razy 3
	if DUELIST.has(player, 708) then
		local factor = culled and 3 or 1
		DUELIST.heal(player, player:getMaxHealth() * DUELIST.value(player, 708, "life") * factor / 100)
		local mana = math.floor(player:getMaxMana() * DUELIST.value(player, 708, "mana") * factor / 100)
		if mana > 0 then
			player:addMana(mana)
		end
	end

	-- Headhunt: boss, gracz albo potwor z wiekszym maks. zyciem niz gracz
	if DUELIST.has(player, 709) and (DUELIST.isBoss(target) or target:isPlayer()
			or target:getMaxHealth() > player:getMaxHealth()) then
		DUELIST.addTrophy(player)
	end

	-- Champion: zabicie sprowokowanego
	local entry = state().taunt[targetId]
	if entry and entry.owner == player:getId() and entry.expires > now() then
		state().taunt[targetId] = nil
		local gain = DUELIST.rules.valour.perKill
		if DUELIST.has(player, 909) then
			local points = DUELIST.points(player, 909)
			gain = gain + 2 + math.floor(points / 5)
			DUELIST.tauntAround(player, target:getPosition(), DUELIST.rules.conqueror.range,
				DUELIST.ms(player, 909, "taunt"), {[targetId] = true})
		end
		DUELIST.addValour(player, gain)
	end
end

-- Pasywy dzialaja przez haki i ticker; refresh poprawia tylko rezerwacje zalezne od punktow.
function DUELIST.refresh(player)
	if AURAS and AURAS.isActive(player, "Goading Presence") then
		PROFESSION_SPELLS.reserveMana(player, 905, DUELIST.goadingReserve(player))
	end
end

function DUELIST.forget(playerId)
	DUELIST.removeColosseum(playerId)
	local s = state()
	if s.ticker[playerId] then
		stopEvent(s.ticker[playerId])
	end
	for _, list in ipairs({s.favor, s.valour, s.trophies, s.lastBlock, s.lastCounter, s.lastLeech,
			s.regen, s.buffs, s.speed, s.ticker}) do
		list[playerId] = nil
	end
	for _, list in ipairs({s.taunt, s.net}) do
		for creatureId, entry in pairs(list) do
			if entry.owner == playerId then
				list[creatureId] = nil
			end
		end
	end
end

-- ------------------------------------------------------------------
-- Aury (rejestrowane w skryptach czarow, tu ich dzialanie)
-- ------------------------------------------------------------------

function DUELIST.goadingReserve(player)
	return math.max(1, math.floor(DUELIST.value(player, 905, "reserve")))
end

function DUELIST.goadingRange(player)
	local points = math.max(1, DUELIST.points(player, 905))
	if points >= 10 then
		return 3
	end
	return points >= 5 and 2 or 1
end

DUELIST.bloodLeechRuneEffect = 20 -- "Blood Moon" w RUNE_EFFECTS (lib/core/runeeffects.lua)

DUELIST.auras = {
	["Blood Leech"] = {
		name = "Blood Leech", tick = 1000, mana = 0,
		runeEffect = DUELIST.bloodLeechRuneEffect, -- prosba usera 24.11.2026
		messageOn = "Your blade thirsts for blood.", messageOff = "Your Blood Leech fades.",
		onStart = function(player)
			PROFESSION_SPELLS.reserveMana(player, 702, DUELIST.reservations[702])
			effect(player:getPosition(), CONST_ME_DRAWBLOOD)
		end,
		onStop = function(player)
			PROFESSION_SPELLS.releaseMana(player, 702)
		end,
		onTick = function() return true end,
	},
	["Arena Stance"] = {
		runeEffect = 13, -- "Astral Seal", prosba usera 24.11.2026
		name = "Arena Stance", tick = 1000, mana = 0,
		messageOn = "You take up your Arena Stance.", messageOff = "You leave your Arena Stance.",
		onStart = function(player)
			PROFESSION_SPELLS.reserveMana(player, 805, DUELIST.reservations[805])
			DUELIST.slowSelf(player, "arenaStance", DUELIST.rules.arenaSlow)
			effect(player:getPosition(), CONST_ME_BLOCKHIT)
		end,
		onStop = function(player)
			PROFESSION_SPELLS.releaseMana(player, 805)
			DUELIST.restoreSpeed(player, "arenaStance")
		end,
		onTick = function() return true end,
	},
	["Goading Presence"] = {
		runeEffect = 59, -- "Sword of Damocles", prosba usera 24.11.2026
		name = "Goading Presence", tick = 3000, mana = 0,
		messageOn = "Your presence goads your enemies.", messageOff = "Your Goading Presence fades.",
		onStart = function(player)
			PROFESSION_SPELLS.reserveMana(player, 905, DUELIST.goadingReserve(player))
		end,
		onStop = function(player)
			PROFESSION_SPELLS.releaseMana(player, 905)
		end,
		onTick = function(player)
			DUELIST.tauntAround(player, player:getPosition(), DUELIST.goadingRange(player), DUELIST.rules.goading.tauntMs)
			return true
		end,
	},
}

-- ------------------------------------------------------------------
-- Czary aktywne (DUELIST.cast z data/spells/scripts/duelist/*.lua)
-- ------------------------------------------------------------------

local casts = {}
DUELIST.casts = casts

-- Po Spell::postCastSpell (silnik zdejmuje mane i naklada cooldown zaraz po onCastSpell):
-- oddanie many i/lub zdjecie cooldownu czaru.
function DUELIST.refundEvent(playerId, spellId, mana, resetCooldown)
	local player = Player(playerId)
	if not player then
		return
	end
	if mana and mana > 0 then
		player:addMana(mana)
	end
	if resetCooldown then
		player:removeCondition(CONDITION_SPELLCOOLDOWN, CONDITIONID_DEFAULT, PROFESSION_SPELLS.spellIdOf(spellId))
	end
end

function DUELIST.cast(player, spellId, variant)
	local fn = casts[spellId]
	if not fn then
		return false
	end
	local time = DUELIST.castTimes[spellId]
	if time and CASTING and CASTING.start then
		return CASTING.start(player, {spell = DUELIST.spells[spellId], time = time}, variant, function(caster, var)
			return fn(caster, var)
		end)
	end
	return fn(player, variant)
end

local function needEnemy(player, target)
	if not target or not alive(target) then
		player:sendCancelMessage("You need a target.")
		return false
	end
	return true
end

-- Slayer -----------------------------------------------------------

-- 701 Slash: +Y% za kazde 10% brakujacego zycia celu.
casts[701] = function(player, variant)
	local target = targetOf(player, variant)
	if not needEnemy(player, target) then
		return false
	end
	local missing = 100 - target:getHealth() * 100 / math.max(1, target:getMaxHealth())
	local percent = DUELIST.value(player, 701, "damage") + DUELIST.value(player, 701, "missing") * math.floor(missing / 10)
	DUELIST.strike(player, target, 701, percent, {effect = CONST_ME_DRAWBLOOD})
	return true
end

-- 702 Blood Leech: aura.
casts[702] = function(player)
	return AURAS.toggle(player, "Blood Leech")
end

-- 703 Culling Strike: dobija; dobicie oddaje mane i zdejmuje cooldown.
casts[703] = function(player, variant)
	local target = targetOf(player, variant)
	if not needEnemy(player, target) then
		return false
	end
	local context = DUELIST.strike(player, target, 703, DUELIST.value(player, 703, "damage"),
		{cull = true, effect = CONST_ME_EXPLOSIONHIT})
	if context.culled then
		tell(player, "Culled!")
		later(DUELIST.refundEvent, 0, player:getId(), 703, DUELIST.refundMana[703], true)
	end
	return true
end

-- 704 Sever: ranny cel -> przebicie na wszystkich wrogow obok niego.
casts[704] = function(player, variant)
	local target = targetOf(player, variant)
	if not needEnemy(player, target) then
		return false
	end
	local center = target:getPosition()
	local targetId = target:getId()
	local context = DUELIST.strike(player, target, 704, DUELIST.value(player, 704, "damage"), {effect = CONST_ME_DRAWBLOOD})
	if context.killed or DUELIST.isWounded(player, target) then
		local percent = DUELIST.value(player, 704, "cleave")
		for _, creature in ipairs(DUELIST.enemiesNear(player, center, 1, {[targetId] = true})) do
			DUELIST.strike(player, creature, 704, percent, {effect = CONST_ME_HITAREA})
		end
	end
	return true
end

-- 705 Vital Drain: 3x3 wokol, leczy % zadanych obrazen (najwyzej 15% maks. zycia).
casts[705] = function(player)
	local origin = player:getPosition()
	local percent = DUELIST.value(player, 705, "damage")
	local dealt = 0
	for _, creature in ipairs(DUELIST.enemiesNear(player, origin, 1)) do
		creature:getPosition():sendDistanceEffect(origin, CONST_ANI_REDSTAR)
		dealt = dealt + DUELIST.strike(player, creature, 705, percent, {effect = CONST_ME_DRAWBLOOD}).dealt
	end
	effect(origin, CONST_ME_MAGIC_RED)
	local heal = math.min(dealt * DUELIST.value(player, 705, "heal") / 100,
		player:getMaxHealth() * DUELIST.rules.vitalDrainHealCap / 100)
	if heal >= 1 then
		DUELIST.heal(player, heal)
	end
	return true
end

-- 710 Massacre: gdy cel zginie, ostrze skacze na najblizszego wroga w 3 kratkach (te same obrazenia
-- plus caly overkill). 3 skoki, +1 przy 5 i 10 punktach.
function DUELIST.massacreJumps(player)
	return DUELIST.rules.massacre.jumps + math.floor(math.max(1, DUELIST.points(player, 710)) / 5)
end

function DUELIST.massacreEvent(playerId, x, y, z, left, overkill, visited)
	local player = Player(playerId)
	if not player or left <= 0 then
		return
	end
	local from = Position(x, y, z)
	local victim = DUELIST.nearestEnemy(player, from, DUELIST.rules.massacre.range, visited)
	if not victim then
		return
	end
	from:sendDistanceEffect(victim:getPosition(), CONST_ANI_WHIRLWINDSWORD)
	visited[victim:getId()] = true
	local p = victim:getPosition()
	local context = DUELIST.strike(player, victim, 710, DUELIST.value(player, 710, "damage"),
		{cull = true, chain = true, flat = overkill, effect = CONST_ME_DRAWBLOOD})
	if context.killed and left > 1 then
		later(DUELIST.massacreEvent, DUELIST.rules.massacre.delayMs, playerId, p.x, p.y, p.z, left - 1, context.overkill or 0, visited)
	end
end

casts[710] = function(player, variant)
	local target = targetOf(player, variant)
	if not needEnemy(player, target) then
		return false
	end
	local p = target:getPosition()
	local targetId = target:getId()
	local context = DUELIST.strike(player, target, 710, DUELIST.value(player, 710, "damage"),
		{cull = true, chain = true, effect = CONST_ME_DRAWBLOOD})
	if context.killed then
		later(DUELIST.massacreEvent, DUELIST.rules.massacre.delayMs, player:getId(), p.x, p.y, p.z,
			DUELIST.massacreJumps(player), context.overkill or 0, {[targetId] = true})
	end
	return true
end

-- 712 Death Dealer: kazde trafienie dobija przy podwojnym progu, overkill bez limitu, leech.
casts[712] = function(player)
	local seconds = DUELIST.value(player, 712, "duration")
	DUELIST.setBuff(player, "deathDealer", DUELIST.ms(player, 712, "duration"))
	effect(player:getPosition(), CONST_ME_MORTAREA)
	tell(player, string.format("Death Dealer: every hit culls for %.1f seconds.", seconds))
	return true
end

-- Gladiator --------------------------------------------------------

-- 801 Riposte: po bloku w ostatnich 3 s mocniej, bez many i +1 Favor (okno zuzywa sie).
casts[801] = function(player, variant)
	local target = targetOf(player, variant)
	if not needEnemy(player, target) then
		return false
	end
	local playerId = player:getId()
	local percent = DUELIST.value(player, 801, "damage")
	local last = state().lastBlock[playerId]
	local empowered = last ~= nil and now() - last <= DUELIST.rules.riposteWindowMs
	if empowered then
		state().lastBlock[playerId] = nil
		percent = percent * (1 + DUELIST.value(player, 801, "afterBlock") / 100)
		textEffect(player:getPosition(), "riposte", CONST_ME_BLOCKHIT)
	end
	DUELIST.strike(player, target, 801, percent * DUELIST.counterFactor(player), {effect = CONST_ME_HITAREA})
	if empowered then
		DUELIST.addFavor(player, 1)
		later(DUELIST.refundEvent, 0, playerId, 801, DUELIST.refundMana[801], false)
	end
	return true
end

-- 802 Parry: 3 s wiecej bloku (sufit 90%), blok w czasie Parry daje 2 Favor.
casts[802] = function(player)
	DUELIST.setBuff(player, "parry", DUELIST.rules.parryMs)
	textEffect(player:getPosition(), "parry", CONST_ME_BLOCKHIT)
	return true
end

-- 803 Sand Toss: stozek 3 kratki, obrazenia i oslepienie.
casts[803] = function(player)
	local origin = player:getPosition()
	local dx, dy = DUELIST.directionVector(player:getDirection())
	local tiles = DUELIST.coneTiles(origin, dx, dy, DUELIST.rules.sandToss.length)
	for _, position in ipairs(tiles) do
		effect(position, CONST_ME_SMALLCLOUDS)
	end
	local percent = DUELIST.value(player, 803, "damage")
	local blind = DUELIST.ms(player, 803, "blind")
	for _, creature in ipairs(DUELIST.enemiesOn(player, tiles)) do
		DUELIST.strike(player, creature, 803, percent, {effect = CONST_ME_YELLOWSMOKE})
		if alive(creature) then
			DUELIST.blind(player, creature, blind)
		end
	end
	return true
end

-- 804 Dragnet: cel do 4 kratek - obrazenia i siec (spowolnienie, kazdy jego cios zablokowany).
casts[804] = function(player, variant)
	local target = targetOf(player, variant)
	if not needEnemy(player, target) then
		return false
	end
	player:getPosition():sendDistanceEffect(target:getPosition(), CONST_ANI_SMALLSTONE)
	DUELIST.strike(player, target, 804, DUELIST.value(player, 804, "damage"), {effect = CONST_ME_BLOCKHIT})
	if alive(target) and DUELIST.isEnemy(player, target) then
		local ms = DUELIST.ms(player, 804, "net")
		state().net[target:getId()] = {owner = player:getId(), expires = now() + ms}
		DUELIST.slowCreature(target, DUELIST.subIds.netSlow, DUELIST.rules.netSlow, ms)
		effect(target:getPosition(), CONST_ME_STUN)
	end
	return true
end

-- 805 Arena Stance: aura.
casts[805] = function(player)
	return AURAS.toggle(player, "Arena Stance")
end

-- 807 Shield Toss: linia do 5 kratek, kazdy wrog dostaje dwa razy (tam i z powrotem); bez bloku 1 s.
function DUELIST.shieldReturnEvent(playerId, ids, x, y, z, percent)
	local player = Player(playerId)
	if not player then
		return
	end
	local from = Position(x, y, z)
	from:sendDistanceEffect(player:getPosition(), CONST_ANI_WHIRLWINDSWORD)
	for _, id in ipairs(ids) do
		local creature = Creature(id)
		if alive(creature) then
			DUELIST.strike(player, creature, 807, percent, {effect = CONST_ME_BLOCKHIT})
		end
	end
end

casts[807] = function(player)
	local origin = player:getPosition()
	local dx, dy = DUELIST.directionVector(player:getDirection())
	local tiles = DUELIST.lineTiles(origin, dx, dy, DUELIST.rules.shieldToss.range)
	if #tiles == 0 then
		player:sendCancelMessage("There is no room to throw.")
		return false
	end
	local last = tiles[#tiles]
	origin:sendDistanceEffect(last, CONST_ANI_WHIRLWINDSWORD)
	local percent = DUELIST.value(player, 807, "damage")
	local ids = {}
	for _, creature in ipairs(DUELIST.enemiesOn(player, tiles)) do
		ids[#ids + 1] = creature:getId()
		DUELIST.strike(player, creature, 807, percent, {effect = CONST_ME_BLOCKHIT})
	end
	DUELIST.setBuff(player, "noBlock", DUELIST.rules.shieldToss.noBlockMs)
	later(DUELIST.shieldReturnEvent, DUELIST.rules.shieldToss.returnMs, player:getId(), ids, last.x, last.y, last.z, percent)
	return true
end

-- 808 Blade Wall: X s blokuje kazdy atak z dystansu, -30% szybkosci ruchu.
casts[808] = function(player)
	local seconds = DUELIST.value(player, 808, "duration")
	DUELIST.setBuff(player, "bladeWall", DUELIST.ms(player, 808, "duration"))
	DUELIST.slowSelf(player, "bladeWall", DUELIST.rules.bladeWallSlow)
	DUELIST.ensureTicker(player)
	effect(player:getPosition(), CONST_ME_BLOCKHIT)
	tell(player, string.format("Blade Wall: you block every ranged attack for %.1f seconds.", seconds))
	return true
end

-- 809 Salute the Crowd: zuzywa Favor - wlocznia na stos w losowego wroga do 4 kratek.
casts[809] = function(player)
	local stacks = DUELIST.favorOf(player)
	if stacks <= 0 then
		player:sendCancelMessage("The crowd has nothing to give you - you have no Crowd's Favor.")
		return false
	end
	local origin = player:getPosition()
	local enemies = DUELIST.enemiesNear(player, origin, DUELIST.rules.salute.range)
	if #enemies == 0 then
		player:sendCancelMessage("There are no enemies in range.")
		return false
	end
	DUELIST.consumeFavor(player)
	local percent = DUELIST.value(player, 809, "damage")
	for _ = 1, stacks do
		local alivePool = {}
		for _, creature in ipairs(enemies) do
			if alive(creature) then
				alivePool[#alivePool + 1] = creature
			end
		end
		if #alivePool == 0 then
			break
		end
		local creature = alivePool[math.random(#alivePool)]
		origin:sendDistanceEffect(creature:getPosition(), CONST_ANI_SPEAR)
		DUELIST.strike(player, creature, 809, percent, {effect = CONST_ME_HITAREA})
		if alive(creature) then
			DUELIST.blind(player, creature, DUELIST.rules.salute.blindMs)
		end
	end
	return true
end

-- 810 Colosseum: pierscien kolumn (promien 2) na X s; w srodku +1 Favor/s i mocniejsze kontry.
casts[810] = function(player)
	local arena = DUELIST.placeColosseum(player)
	tell(player, string.format("Colosseum: %d pillars rise around you.", #arena.pillars))
	return true
end

-- 812 Undefeated: X s blokuje kazdy cios wrecz i z dystansu, kazdy blok to riposta; maks. Favor.
casts[812] = function(player)
	local seconds = DUELIST.value(player, 812, "duration")
	DUELIST.setBuff(player, "undefeated", DUELIST.ms(player, 812, "duration"))
	DUELIST.addFavor(player, DUELIST.rules.favor.max)
	effect(player:getPosition(), CONST_ME_HOLYAREA)
	tell(player, string.format("Undefeated for %.1f seconds!", seconds))
	return true
end

-- Champion ---------------------------------------------------------

-- 901 Valiant Strike: cios i prowokacja celu.
casts[901] = function(player, variant)
	local target = targetOf(player, variant)
	if not needEnemy(player, target) then
		return false
	end
	-- najpierw prowokacja: to trafienie juz liczy sie do Valour
	DUELIST.taunt(player, target, DUELIST.ms(player, 901, "taunt"))
	DUELIST.strike(player, target, 901, DUELIST.value(player, 901, "damage"), {effect = CONST_ME_HITAREA})
	return true
end

-- 902 Fortitude: leczenie X% + Y% za sprowokowanego w 3 kratkach (najwyzej 5).
casts[902] = function(player)
	local taunted = math.min(DUELIST.rules.fortitude.maxTaunted, DUELIST.tauntedNear(player, DUELIST.rules.fortitude.range))
	local percent = DUELIST.value(player, 902, "heal") + DUELIST.value(player, 902, "perTaunted") * taunted
	DUELIST.heal(player, player:getMaxHealth() * percent / 100)
	effect(player:getPosition(), CONST_ME_MAGIC_GREEN)
	return true
end

-- 903 Taunt: wrogowie w 2 kratkach (3 przy 10 punktach).
casts[903] = function(player)
	local range = DUELIST.rules.tauntRange + (DUELIST.points(player, 903) >= 10 and 1 or 0)
	local count = DUELIST.tauntAround(player, player:getPosition(), range, DUELIST.ms(player, 903, "taunt"))
	effect(player:getPosition(), CONST_ME_SOUND_RED)
	if count == 0 then
		tell(player, "No enemy answers your challenge.")
	end
	return true
end

-- 904 Impale: linia 3 kratek przez cel; sprowokowani daja +1 Valour wiecej.
casts[904] = function(player, variant)
	local target = targetOf(player, variant)
	if not needEnemy(player, target) then
		return false
	end
	local origin, p = player:getPosition(), target:getPosition()
	local dx = p.x > origin.x and 1 or (p.x < origin.x and -1 or 0)
	local dy = p.y > origin.y and 1 or (p.y < origin.y and -1 or 0)
	if dx == 0 and dy == 0 then
		dx, dy = DUELIST.directionVector(player:getDirection())
	end
	local tiles = DUELIST.lineTiles(origin, dx, dy, 3)
	local percent = DUELIST.value(player, 904, "damage")
	for _, creature in ipairs(DUELIST.enemiesOn(player, tiles)) do
		local taunted = DUELIST.isTauntedBy(player, creature)
		DUELIST.strike(player, creature, 904, percent, {effect = CONST_ME_DRAWBLOOD})
		if taunted then
			DUELIST.addValour(player, 1, true)
		end
	end
	return true
end

-- 905 Goading Presence: aura.
casts[905] = function(player)
	return AURAS.toggle(player, "Goading Presence")
end

-- 907 Heroic Leap: celownik (GROUND_FX), skok do 5 kratek, ladowanie 3x3 + prowokacja.
-- Mana i cooldown dopiero przy skoku (jak sztandary) - w spells.xml mana 0.
function DUELIST.leapAllowed(player, position)
	local origin = player:getPosition()
	if position.z ~= origin.z or chebyshev(position, origin) > DUELIST.rules.heroicLeap.range then
		return false, "That spot is too far away."
	end
	local tile = Tile(position)
	if not tile or not tile:getGround() or tile:hasProperty(CONST_PROP_BLOCKSOLID) or tile:getCreatureCount() > 0 then
		return false, "You cannot land there."
	end
	if tile:getHouse() or tile:hasFlag(TILESTATE_PROTECTIONZONE) or tile:hasFlag(TILESTATE_FLOORCHANGE)
			or tile:hasFlag(TILESTATE_TELEPORT) then
		return false, "You cannot land there."
	end
	local here = player:getTile()
	if here and here:hasFlag(TILESTATE_PROTECTIONZONE) then
		return false, "You cannot leap out of a protection zone."
	end
	if not origin:isSightClear(position, true) then
		return false, "You cannot see that spot."
	end
	return true
end

function DUELIST.leap(player, position)
	local ok, reason = DUELIST.leapAllowed(player, position)
	if not ok then
		player:sendCancelMessage(reason)
		return false
	end
	local free = player:getGroup() and player:getGroup():getAccess()
	local mana = DUELIST.rules.heroicLeap.mana
	if not free and player:getMana() < mana then
		player:sendCancelMessage("You do not have enough mana.")
		return false
	end
	local origin = player:getPosition()
	if player:teleportTo(position) == false then
		player:sendCancelMessage("You cannot land there.")
		return false
	end
	effect(origin, CONST_ME_POFF)
	origin:sendDistanceEffect(position, CONST_ANI_WHIRLWINDSWORD)
	effect(position, CONST_ME_GROUNDSHAKER)
	if not free then
		player:addMana(-mana)
		player:addManaSpent(mana)
	end
	if not DUELIST.buffActive(player, "livingLegend") then
		-- CONDITIONID_DEFAULT jak cooldowny silnika - inaczej Living Legend (i casting.lua) go nie zdejmie
		local cooldown = Condition(CONDITION_SPELLCOOLDOWN, CONDITIONID_DEFAULT)
		cooldown:setParameter(CONDITION_PARAM_SUBID, PROFESSION_SPELLS.spellIdOf(907))
		cooldown:setParameter(CONDITION_PARAM_TICKS, DUELIST.rules.heroicLeap.cooldownMs)
		player:addCondition(cooldown)
	end
	local percent = DUELIST.value(player, 907, "damage")
	local taunt = DUELIST.ms(player, 907, "taunt")
	for _, creature in ipairs(DUELIST.enemiesNear(player, position, 1)) do
		DUELIST.taunt(player, creature, taunt)
		DUELIST.strike(player, creature, 907, percent, {effect = CONST_ME_HITAREA})
	end
	return true
end

casts[907] = function(player)
	local free = player:getGroup() and player:getGroup():getAccess()
	if not free and player:getMana() < DUELIST.rules.heroicLeap.mana then
		player:sendCancelMessage("You do not have enough mana.")
		player:getPosition():sendMagicEffect(CONST_ME_POFF)
		return false
	end
	if not GROUND_FX or not GROUND_FX.requestAim then
		return false
	end
	GROUND_FX.requestAim(player, DUELIST.spells[907], DUELIST.rules.heroicLeap.range * 2 + 1, function(caster, position)
		DUELIST.leap(caster, position)
	end)
	return true
end

-- 910 Crowning Blow: cel + sprowokowani w 3 kratkach; +Y% za punkt Valour; zabicie = +2 Valour.
casts[910] = function(player, variant)
	local target = targetOf(player, variant)
	if not needEnemy(player, target) then
		return false
	end
	local victims = {target}
	local seen = {[target:getId()] = true}
	for _, creature in ipairs(DUELIST.enemiesNear(player, player:getPosition(), DUELIST.rules.crowningBlow.range, seen)) do
		if DUELIST.isTauntedBy(player, creature) then
			victims[#victims + 1] = creature
		end
	end
	local percent = DUELIST.value(player, 910, "damage") + DUELIST.value(player, 910, "perValour") * DUELIST.valourOf(player)
	for _, creature in ipairs(victims) do
		local context = DUELIST.strike(player, creature, 910, percent, {effect = CONST_ME_HOLYDAMAGE})
		if context.killed then
			DUELIST.addValour(player, DUELIST.rules.crowningBlow.valourPerKill)
		end
	end
	return true
end

-- 912 Living Legend: co sekunde prowokacja w 3 kratkach, maks. Valour bez zaniku, podwojne premie,
-- Heroic Leap bez cooldownu.
casts[912] = function(player)
	local seconds = DUELIST.value(player, 912, "duration")
	DUELIST.setBuff(player, "livingLegend", DUELIST.ms(player, 912, "duration"))
	state().valour[player:getId()] = {amount = DUELIST.maxValour(player), last = now()}
	player:removeCondition(CONDITION_SPELLCOOLDOWN, CONDITIONID_DEFAULT, PROFESSION_SPELLS.spellIdOf(907))
	DUELIST.tauntAround(player, player:getPosition(), DUELIST.rules.livingLegend.range, DUELIST.rules.livingLegend.tauntMs)
	DUELIST.ensureTicker(player)
	effect(player:getPosition(), CONST_ME_FIREWORK_YELLOW)
	tell(player, string.format("You are a Living Legend for %d seconds!", seconds))
	return true
end

-- ------------------------------------------------------------------
-- Rejestracja we wspolnej bazie
-- ------------------------------------------------------------------

if PROFESSION_SPELLS and PROFESSION_SPELLS.register then
	PROFESSION_SPELLS.register({
		key = DUELIST.key,
		vocations = DUELIST.vocations,
		refresh = function(player) DUELIST.refresh(player) end,
		onDealDamage = function(...) return DUELIST.onDealDamage(...) end,
		onTakeDamage = function(...) return DUELIST.onTakeDamage(...) end,
		onKill = function(player, target) DUELIST.onKill(player, target) end,
		forget = function(playerId) DUELIST.forget(playerId) end,
	})
end
