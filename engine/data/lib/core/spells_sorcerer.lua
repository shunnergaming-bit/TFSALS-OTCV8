-- Czary Sorcerera (notes/28-czary-sorcerer.md): logika wszystkich 36 czarow trzech drzewek.
--
--   Elementalist (1901-1912): Rezonans i reakcje (Overload, Magma, Fulgurite), golemy z buffem dla gracza,
--                             aura Elemental Ward (rezerwacja many, leczy z reakcji).
--   Stormweaver (2001-2012):  Static na wrogach (spowalnia), blyskawice lancuchowe, chmury burzowe nad graczem
--                             (stale z aury Thunderhead, czasowe z Ball Lightning i Thunderstorm).
--   Infernalist (2101-2112):  magia krwi (czary kosztuja zycie, nigdy nie zabijaja), pakty (jeden naraz),
--                             impy i demon; ogien bez Ignite.
--
-- Skrypty czarow (data/spells/scripts/sorcerer/*.lua) sa cienkie - wolaja SORCERER.onCast(id, ...),
-- a logika siedzi tu (SORCERER.actions[id]), zeby test tests/sorcerer_spells.lua mogl ja sprawdzic
-- na atrapie silnika. Pasywy (Cascade, Golemsmith, Eye of the Storm, Hellblood) nie maja
-- wpisu w spells.xml - czytaja je czary, a Hellblood naklada SORCERER.refresh.
--
-- Przywolania (golemy, impy, demon) to potwory z data/scripts/monsters/sorcerer_summons.lua: chodza za
-- graczem i za jego celem, ale bija skryptem (SORCERER.pulse co 0.5 s), nie atakiem potwora - inaczej
-- ich ciosy nie zostawialyby Rezonansu i nie skalowalyby sie z rozdzka gracza.
--
-- Stan zyje w pamieci procesu: wylogowanie, smierc i restart go kasuja (PROFESSION_SPELLS.forget).
-- Silnik: LuaJIT (Lua 5.1). Uproszczenia wzgledem rozpiski: tabela "Stan wdrozenia" w notatce.

local previous = rawget(_G, "SORCERER")

SORCERER = {
	key = "sorcerer",
	-- Sorcerer i jego podklasy (vocations.xml)
	vocations = {[7] = true, [28] = true, [29] = true, [30] = true},

	-- id czaru w drzewku -> nazwa (dokladnie jak w SPELL_TREE.trees; spellid = 10000 + id)
	spells = {
		[1901] = "Prismatic Bolt", [1902] = "Elemental Ward", [1903] = "Flame Golem", [1904] = "Earthen Wave",
		[1905] = "Stone Golem", [1906] = "Cascade", [1907] = "Lightning Golem", [1908] = "Prismatic Shield",
		[1909] = "Confluence", [1910] = "Golem Onslaught", [1911] = "Golemsmith", [1912] = "Elemental Avatar",
		[2001] = "Spark", [2002] = "Static Field", [2003] = "Chain Lightning", [2004] = "Thunderhead",
		[2005] = "Storm Shield", [2006] = "Ball Lightning", [2007] = "Lightning Nova", [2008] = "Eye of the Storm",
		[2009] = "Thunderstorm", [2010] = "Tempest", [2011] = "Summon Lightning Golem", [2012] = "Storm Incarnate",
		[2101] = "Fireball", [2102] = "Ember Skin", [2103] = "Flame Wall", [2104] = "Summon Imp",
		[2105] = "Infernal Shield", [2106] = "Meteor", [2107] = "Demonic Pact", [2108] = "Pact of Embers",
		[2109] = "Meteor Shower", [2110] = "Summon Demon", [2111] = "Hellblood", [2112] = "Archfiend",
	},
	-- Pasywy: bez wpisu w spells.xml, dzialaja od 1 punktu.
	passives = {[1906] = true, [1911] = true, [2008] = true, [2111] = true},

	-- Skalowanie z punktow: wartosc = base + perPoint * punkty (pary {base, perPoint} z rozpiski).
	values = {
		[1901] = {damage = {110, 5}},                                                  -- Prismatic Bolt
		[1902] = {heal = {0.4, 0.2}, mana = {0.4, 0.1}},                               -- Elemental Ward (aura)
		[1903] = {life = {30, 3}, damage = {40, 4}, spellDamage = {5, 0.5}},           -- Flame Golem
		[1904] = {damage = {100, 5}},                                                  -- Earthen Wave
		[1905] = {life = {40, 4}, damage = {30, 3}, armour = {10, 1}, playerLife = {5, 0.5}}, -- Stone Golem
		[1906] = {reaction = {0, 3}},                                                  -- Cascade (pasyw)
		[1907] = {life = {30, 3}, damage = {50, 5}, castSpeed = {5, 0.5}, moveSpeed = {3, 0.3}}, -- Lightning Golem
		[1908] = {layer = {4, 0.4}},                                                   -- Prismatic Shield
		[1909] = {damage = {20, 2}},                                                   -- Confluence
		[1910] = {damage = {100, 10}},                                                 -- Golem Onslaught
		[1911] = {golemLife = {0, 10}, golemBuff = {0, 5}},                            -- Golemsmith (pasyw)
		[1912] = {duration = {10, 1}, reaction = {20, 2}},                             -- Elemental Avatar
		[2001] = {damage = {105, 5}, chance = {10, 5}},                                -- Spark
		[2002] = {moveSpeed = {10, 1}},                                                -- Static Field
		[2003] = {damage = {100, 5}},                                                  -- Chain Lightning
		[2004] = {damage = {50, 5}},                                                   -- Thunderhead (aura)
		[2005] = {barrier = {10, 1}, discharge = {80, 8}},                             -- Storm Shield
		[2006] = {damage = {30, 3}},                                                   -- Ball Lightning
		[2007] = {damage = {85, 5}, perStack = {10, 1}},                               -- Lightning Nova
		[2008] = {reduction = {0, 2}},                                                 -- Eye of the Storm (pasyw)
		[2009] = {cloudDamage = {10, 1}},                                              -- Thunderstorm
		[2010] = {damage = {100, 10}},                                                 -- Tempest
		[2011] = {life = {30, 3}, damage = {50, 5}},                                   -- Summon Lightning Golem (dawniej pasyw Stormcaller)
		[2012] = {duration = {10, 1}, damage = {40, 4}},                               -- Storm Incarnate
		[2101] = {damage = {110, 5}, splash = {40, 4}},                                -- Fireball
		[2102] = {fireResist = {10, 1}, refund = {20, 5}},                             -- Ember Skin
		[2103] = {damage = {20, 2}, fireball = {20, 2}},                               -- Flame Wall
		[2104] = {life = {20, 2}, damage = {30, 3}},                                   -- Summon Imp
		[2105] = {shield = {15, 2}},                                                   -- Infernal Shield
		[2106] = {damage = {140, 10}},                                                 -- Meteor
		[2107] = {damage = {10, 1}, debt = {100, -4}},                                 -- Demonic Pact
		[2108] = {regen = {0.2, 0.1}, damage = {10, 1}},                               -- Pact of Embers (aura)
		[2109] = {damage = {30, 3}},                                                   -- Meteor Shower (na meteor)
		[2110] = {life = {50, 5}, damage = {80, 8}},                                   -- Summon Demon
		[2111] = {life = {0, 2}, cost = {0, 1.5}},                                     -- Hellblood (pasyw)
		[2112] = {duration = {10, 1}, fireDamage = {20, 2}},                           -- Archfiend
	},

	-- Czas rzucania w ms (lib/core/casting.lua; ruch przerywa). Lightning Golem go skraca.
	castMs = {
		[1901] = 400, [1903] = 1000, [1904] = 500, [1905] = 1000, [1907] = 1000, [1909] = 800,
		[2003] = 400, [2006] = 400, [2007] = 500, [2010] = 600, [2011] = 1000,
		[2101] = 500, [2103] = 500, [2104] = 600, [2106] = 800, [2110] = 1500,
	},
	-- Magia krwi: koszt w % maksymalnego zycia (stale, nie skaluja sie z punktami).
	lifeCost = {
		[2101] = 3, [2102] = 4, [2103] = 5, [2104] = 6, [2105] = 8, [2106] = 8,
		[2109] = 12, [2110] = 20, [2112] = 25,
	},
	-- Czary z celownikiem: w spells.xml mana="0" i cooldown 1 s na spam; prawdziwy koszt i cooldown
	-- schodza dopiero po kliknieciu i ladowaniu (wzor: PRIEST.payMana / PRIEST.cooldown).
	aimed = {
		[1909] = {mana = 50, cooldown = 12000, size = 5},  -- Confluence 5x5
		[2010] = {mana = 30, cooldown = 10000, size = 3},  -- Tempest 3x3 za chmure
		[2103] = {cooldown = 8000, size = 5},              -- Flame Wall, sciana 5 kratek
		[2106] = {cooldown = 10000, size = 3},             -- Meteor 3x3
		[2109] = {cooldown = 12000, size = 10},            -- Meteor Shower 10x10 (METEOR_SHOWER.size)
	},
	-- Aury: rezerwacja w % maksymalnej many (Pact of Embers: zycia).
	reserve = {[1902] = 15, [2004] = 20, [2108] = 15},

	elements = {
		fire = {combat = COMBAT_FIREDAMAGE, effect = CONST_ME_HITBYFIRE, missile = CONST_ANI_FIRE, area = CONST_ME_FIREAREA},
		lightning = {combat = COMBAT_ENERGYDAMAGE, effect = CONST_ME_ENERGYHIT, missile = CONST_ANI_ENERGY, area = CONST_ME_ENERGYAREA},
		-- Ziemia = COMBAT_EARTHDAMAGE (w TFS ten sam typ co trucizna). Do SPELL_DAMAGE idzie klucz "earth",
		-- ktorego elementMods nie zna - liczy sie tylko spellIncrease, nie poisonIncrease Pathfindera.
		earth = {combat = COMBAT_EARTHDAMAGE, effect = CONST_ME_STONES, missile = CONST_ANI_SMALLSTONE, area = CONST_ME_STONES},
		physical = {combat = COMBAT_PHYSICALDAMAGE, effect = CONST_ME_HITAREA, missile = CONST_ANI_LARGEROCK, area = CONST_ME_EXPLOSIONAREA},
	},
	cycle = {"fire", "lightning", "earth"}, -- Prismatic Bolt i Confluence

	-- Elementalist
	resonance = {durationMs = 5000, lockMs = 500},
	reactionOf = {
		fire = {lightning = "overload", earth = "magma"},
		lightning = {fire = "overload", earth = "fulgurite"},
		earth = {fire = "magma", lightning = "fulgurite"},
	},
	thirdElement = {overload = "earth", magma = "lightning", fulgurite = "fire"}, -- Cascade
	avatarOrder = {"overload", "magma", "fulgurite"},
	overload = {percent = 60, radius = 1},
	magma = {percent = 20, slow = 30, ticks = 3, intervalMs = 1000, radius = 1},
	fulgurite = {slow = 60, durationMs = 3000, bonus = 50},
	ward = {intervalMs = 1000},
	golemBase = 2, -- Golemsmith +1
	onslaught = {durationMs = 6000, gapMs = 300},
	prismaticShield = {durationMs = 12000, maxLayers = 3},
	confluence = {ticks = 8, intervalMs = 500, radius = 2},
	earthenWave = {length = 4, halfWidth = 1},

	-- Stormweaver
	static = {max = 5, durationMs = 6000, slowPerStack = 3},
	clouds = {intervalMs = 2000, stormIntervalMs = 1000, range = 4, reformMs = 4000, extraMax = 2, extraMs = 10000,
		runeEffect = 15}, -- "Storm Cage" (lib/core/runeeffects.lua) na postaci, dopoki trwa aura Thunderhead
	staticField = {durationMs = 12000, tilesPerCharge = 3, maxCharges = 3, keepMs = 6000},
	chainRule = {range = 3, staticReach = 2, falloff = 10},
	stormShield = {durationMs = 10000, radius = 2, static = 3},
	ballLightning = {steps = 6, stepMs = 500, radius = 1},
	nova = {radius = 2},
	thunderstorm = {durationMs = 10000, jumps = 1},
	tempest = {radius = 1, static = 2, gapMs = 250},
	incarnate = {clouds = 2, range = 5, jumps = 2},

	-- Infernalist
	fireballRule = {radius = 1, hellfireRadius = 2},
	emberSkin = {durationMs = 12000, refundTicks = 4, refundMs = 1000},
	flameWall = {durationMs = 6000, halfWidth = 2, intervalMs = 1000},
	impLimit = 2,
	demonCostReduction = 30,
	infernalShield = {durationMs = 10000},
	meteor = {delayMs = 1200, radius = 1},
	demonicPact = {durationMs = 15000},
	archfiend = {impEveryMs = 3000, maxExtraImps = 4},

	-- Przywolania: jeden typ potwora na rodzaj (sorcerer_summons.lua), nazwe i wyglad ustawia summon().
	summonKinds = {
		flame = {monster = "Sorcery Golem", name = "Flame Golem", outfit = 491, spell = 1903, element = "fire",
			reach = 1, intervalMs = 1500, effect = CONST_ME_FIREAREA},
		stone = {monster = "Sorcery Golem", name = "Stone Golem", outfit = 67, spell = 1905, element = "earth",
			reach = 1, intervalMs = 1500, effect = CONST_ME_STONES},
		lightning = {monster = "Sorcery Golem", name = "Lightning Golem", outfit = 508, spell = 1907, element = "lightning",
			reach = 4, intervalMs = 1500, effect = CONST_ME_ENERGYAREA},
		-- Golem Stormweavera: nie liczy sie do limitu golemow Elementalisty i nie daje ich buffow.
		storm = {monster = "Sorcery Golem", name = "Lightning Golem", outfit = 8460, spell = 2011, element = "lightning",
			reach = 2, intervalMs = 1500, effect = CONST_ME_ENERGYAREA},
		imp = {monster = "Sorcery Imp", name = "Imp", outfit = 40, spell = 2104, element = "fire",
			reach = 5, intervalMs = 2000, effect = CONST_ME_FIREAREA},
		-- outfit 1931 (plonacy stwor z lawy, prosba usera 25.11.2026). Na probe wracal do 35 przy zawieszaniu klienta
		-- logujacego postac obok demona - z 35 zawieszal sie tak samo, wiec wyglad nie byl przyczyna (notes/28-czary-sorcerer.md).
		demon = {monster = "Sorcery Demon", name = "Pact Demon", outfit = 1931, spell = 2110, element = "fire",
			reach = 4, intervalMs = 2000, effect = CONST_ME_MORTAREA},
	},
	-- Golem blyskawic Stormweavera (Summon Lightning Golem, 2011; prosba usera 25.11.2026): bije fala
	-- w strone celu. Efekty kierunkowe z Tibia.dat (5x5 kratek, fala wychodzi ze srodka sprite'a, wiec
	-- efekt idzie na kratke golema przesunieta o effectAnchor). Fala rani pas `width` x `depth` przed golemem.
	stormGolem = {effects = {north = 2839, east = 2840, south = 2841, west = 2842}, effectAnchor = 2,
		depth = 2, halfWidth = 1,
		-- Wyglad na czas ataku (wybor usera: 8460 stoi, 8459 atakuje); po attackMs (dlugosc efektu fali) wraca.
		attackOutfit = 8459, attackMs = 600},
	-- Zapowiedz demona (prosba usera 25.11.2026): efekt 2929 z Tibia.dat na kratce, na ktorej demon
	-- wyjdzie. Sprite ma 5x5 kratek i jest rysowany od prawego dolnego rogu, wiec idzie na kratke
	-- przesunieta o effectAnchor; demon pojawia sie po delayMs - w klatce najwiekszego wybuchu (25. z 38).
	demonPortal = {effect = 2929, effectAnchor = 2, delayMs = 2500, durationMs = 30000},
	golemKinds = {"flame", "stone", "lightning"},

	-- Podtypy warunkow (CONDITION_PARAM_SUBID, schemat z PROFESSION_SPELLS.subIdBase).
	subIds = {
		staticSlow = 22001, magmaSlow = 21901, fulguriteSlow = 31901,   -- na wrogach (paraliz)
		staticField = 12002, stoneLife = 21905, lightningHaste = 21907,  -- na graczu
		hellblood = 12111, embersReserve = 42108,
	},

	armourReductionMax = 80, -- kopia ARMOR_REDUCTION_MAX (server/src/const.h), jak u Maraudera
	pulseMs = 500,
	sweepMs = 10000,
	notEnoughLife = "You do not have enough life.",
	notEnoughMana = "You do not have enough mana.",
}

-- /reload global wykonuje ten plik ponownie - stan graczy i wrogow musi przezyc podmiane tabeli.
SORCERER.state = type(previous) == "table" and previous.state or {
	resonance = {}, -- [id celu] = {element, expires, owner, lock}
	fulgurite = {}, -- [id celu] = {expires, owner, bonus}
	static = {},    -- [id celu] = {stacks, expires}
	players = {},   -- [id gracza] = stan gracza (SORCERER.of)
	lastSweep = 0,
}
SORCERER.actions = {}

local function now()
	return os.mtime()
end

local function state()
	return SORCERER.state
end

local function tell(player, text)
	player:sendTextMessage(MESSAGE_STATUS_SMALL, text)
end

local function fail(player, text)
	player:sendCancelMessage(text)
	player:getPosition():sendMagicEffect(CONST_ME_POFF)
	return false
end

-- Zaokraglenie w dol odporne na blad zmiennoprzecinkowy (1.1 * 100 = 110.00000000000001).
local EPSILON = 1e-7
local function floor(x)
	return math.floor(x + EPSILON)
end

-- percent % z wartosci, w dol.
local function percentOf(total, percent)
	return floor(total * percent / 100)
end
SORCERER.percentOf = percentOf

local function distance(a, b)
	return math.max(math.abs(a.x - b.x), math.abs(a.y - b.y))
end

local function inProtectionZone(creature)
	local tile = creature:getTile()
	return tile ~= nil and tile:hasFlag(TILESTATE_PROTECTIONZONE)
end

-- Stwor nadal w grze: isRemoved() zwraca nil dla userdata zwolnionego stwora, wiec liczy sie tylko false.
local function alive(creature)
	if not creature or (creature.isRemoved and creature:isRemoved() ~= false) then
		return false
	end
	local health = creature:getHealth()
	return health ~= nil and health > 0
end

local function targetOf(variant)
	local id = variant and variant.getNumber and variant:getNumber()
	if not id or id == 0 then
		return nil
	end
	local creature = Creature(id)
	return alive(creature) and creature or nil
end

-- Kierunek gracza -> krok {dx, dy}; ukosy (tylko potwory) jak najblizszy kierunek pionowy.
local STEPS = {[0] = {0, -1}, [1] = {1, 0}, [2] = {0, 1}, [3] = {-1, 0}, [4] = {0, 1}, [5] = {0, 1}, [6] = {0, -1}, [7] = {0, -1}}

local function tileKey(x, y, z)
	return x .. ":" .. y .. ":" .. z
end

-- Kratki kwadratu o promieniu r wokol pozycji.
local function square(position, r)
	local list = {}
	for x = position.x - r, position.x + r do
		for y = position.y - r, position.y + r do
			list[#list + 1] = Position(x, y, position.z)
		end
	end
	return list
end

local function effectOn(positions, effect)
	for _, position in ipairs(positions) do
		position:sendMagicEffect(effect)
	end
end

-- ------------------------------------------------------------------
-- Gracz: punkty, liczby, stan
-- ------------------------------------------------------------------

function SORCERER.isSorcerer(player)
	local vocation = player:getVocation()
	return vocation ~= nil and SORCERER.vocations[vocation:getId()] == true
end

function SORCERER.points(player, id)
	local points = PROFESSION_SPELLS.points(player, id)
	return math.max(0, math.min(SPELL_TREE and SPELL_TREE.maxPoints or 10, points))
end

-- Czar aktywny: rzuca sie od 1 punktu, wiec liczy sie co najmniej 1 (tez gdy inny czar czyta jego
-- liczby, np. chmury z Ball Lightning bija sila Thunderhead).
function SORCERER.value(player, id, key)
	local pair = SORCERER.values[id][key]
	return pair[1] + pair[2] * math.max(1, SORCERER.points(player, id))
end

-- Pasyw: 0 przy 0 punktach.
function SORCERER.passive(player, id, key)
	local points = SORCERER.points(player, id)
	if points < 1 then
		return 0
	end
	local pair = SORCERER.values[id][key]
	return pair[1] + pair[2] * points
end

function SORCERER.of(player)
	local id = type(player) == "number" and player or player:getId()
	local ps = state().players[id]
	if not ps then
		ps = {id = id, summons = {}, buffs = {}, barriers = {}, extraClouds = {}, spentClouds = {},
			cycle = 0, avatarStep = 0, confluenceStep = 0, debt = 0, nextCloud = 0, wardAt = 0, serial = 0,
			golemBuff = {life = 0, speed = 0}}
		state().players[id] = ps
	end
	return ps
end

local function peek(player)
	return state().players[player:getId()]
end

function SORCERER.buffActive(player, name)
	local ps = peek(player)
	local expires = ps and ps.buffs[name]
	if not expires then
		return false
	end
	if expires <= now() then
		ps.buffs[name] = nil
		return false
	end
	return true
end

function SORCERER.buffLeft(player, name)
	local ps = peek(player)
	local expires = ps and ps.buffs[name]
	return expires and math.max(0, expires - now()) or 0
end

function SORCERER.setBuff(player, name, ms)
	SORCERER.of(player).buffs[name] = now() + ms
	SORCERER.wake(player)
end

-- Cooldown nakladany recznie (czary z celownikiem) - ten sam warunek, ktory sprawdza silnik.
function SORCERER.cooldown(player, id, ms)
	local condition = Condition(CONDITION_SPELLCOOLDOWN, CONDITIONID_DEFAULT)
	condition:setParameter(CONDITION_PARAM_SUBID, PROFESSION_SPELLS.spellIdOf(id))
	condition:setParameter(CONDITION_PARAM_TICKS, ms)
	player:addCondition(condition)
end

function SORCERER.payMana(player, cost)
	if player:getMana() < cost then
		return fail(player, SORCERER.notEnoughMana)
	end
	player:addMana(-cost)
	player:addManaSpent(cost)
	return true
end

-- Spowolnienie wroga (paraliz z wyliczona predkoscia; kazde zrodlo ma swoj subId, wiec sie sumuja).
function SORCERER.slow(creature, subId, percent, ms)
	if not creature or not creature.addCondition then
		return
	end
	creature:removeCondition(CONDITION_PARALYZE, CONDITIONID_DEFAULT, subId)
	local base = creature.getBaseSpeed and creature:getBaseSpeed() or 200
	local delta = percentOf(base, percent)
	if delta < 1 then
		return
	end
	local condition = Condition(CONDITION_PARALYZE, CONDITIONID_DEFAULT)
	condition:setParameter(CONDITION_PARAM_SUBID, subId)
	condition:setParameter(CONDITION_PARAM_TICKS, ms)
	condition:setParameter(CONDITION_PARAM_SPEED, -delta)
	creature:addCondition(condition)
end

-- Przyspieszenie gracza (ms = -1: dopoki trwa zrodlo). Dodanie hasty zdejmuje z gracza paraliz.
function SORCERER.haste(player, subId, percent, ms)
	player:removeCondition(CONDITION_HASTE, CONDITIONID_DEFAULT, subId)
	local delta = percentOf(player.getBaseSpeed and player:getBaseSpeed() or 220, percent)
	if delta < 1 then
		return 0
	end
	local condition = Condition(CONDITION_HASTE, CONDITIONID_DEFAULT)
	condition:setParameter(CONDITION_PARAM_SUBID, subId)
	condition:setParameter(CONDITION_PARAM_TICKS, ms)
	condition:setParameter(CONDITION_PARAM_SPEED, delta)
	player:addCondition(condition)
	return delta
end

-- ------------------------------------------------------------------
-- Obrazenia
-- ------------------------------------------------------------------

-- Wspolne "increased" Sorcerera w %: Flame Golem (czary), Demonic Pact, Archfiend (ogien).
function SORCERER.increased(player, element)
	local increased = 0
	if SORCERER.hasSummon(player, "flame") then
		increased = increased + SORCERER.golemBuff(player, 1903, "spellDamage")
	end
	if SORCERER.buffActive(player, "pact") then
		increased = increased + SORCERER.value(player, 2107, "damage")
	end
	if element == "fire" and SORCERER.buffActive(player, "archfiend") then
		increased = increased + SORCERER.value(player, 2112, "fireDamage")
	end
	return increased
end

-- Przedzial obrazen (ujemny, jak SPELL_DAMAGE.values): rozdzka i Intelligence razy percent %.
function SORCERER.range(player, element, percent)
	local minimum, maximum = SPELL_DAMAGE.values(player, "intelligence", element)
	local factor = percent / 100 * (1 + SORCERER.increased(player, element) / 100)
	return floor(minimum * factor), floor(maximum * factor)
end

-- Jedno trafienie: obrazenia od gracza (exp, PvP, haki), Fulgurite na celu daje +50% i peka.
-- opts: from (pozycja startu pocisku), missile, effect, source (golem/imp - hak widzi go jako zrodlo).
function SORCERER.strike(player, target, element, percent, opts)
	opts = opts or {}
	if not alive(target) or percent <= 0 then
		return false
	end
	if target:isPlayer() and inProtectionZone(target) then
		return false
	end
	local targetId = target:getId()
	local glass = state().fulgurite[targetId]
	if glass and glass.owner == player:getId() and glass.expires > now() then
		percent = percent * (1 + glass.bonus / 100)
		state().fulgurite[targetId] = nil
		target:removeCondition(CONDITION_PARALYZE, CONDITIONID_DEFAULT, SORCERER.subIds.fulguriteSlow)
		target:getPosition():sendMagicEffect(CONST_ME_BLOCKHIT)
	end
	local info = SORCERER.elements[element]
	local minimum, maximum = SORCERER.range(player, element, percent)
	if opts.from then
		opts.from:sendDistanceEffect(target:getPosition(), opts.missile or info.missile)
	end
	if TOTEMS then
		TOTEMS.striking = opts.source
	end
	local ok, err = pcall(doTargetCombat, player:getId(), target, info.combat, minimum, maximum,
		opts.effect or info.effect, ORIGIN_SPELL)
	if TOTEMS then
		TOTEMS.striking = nil
	end
	if not ok then
		print("[SORCERER] strike: " .. tostring(err))
		return false
	end
	return true
end

-- Najblizszy wrog z linia wzroku (exclude = {[id] = true}); preferStatic: naladowani pierwsi.
function SORCERER.nearestEnemy(player, position, range, exclude, preferStatic)
	local best, bestScore
	for _, enemy in ipairs(PROFESSION_SPELLS.enemiesAround(player, position, range, range)) do
		local id = enemy:getId()
		local pos = enemy:getPosition()
		if not (exclude and exclude[id]) and pos.z == position.z and position:isSightClear(pos) then
			local score = distance(position, pos)
			if preferStatic and SORCERER.staticOf(enemy) > 0 then
				score = score - 100
			end
			if not bestScore or score < bestScore then
				best, bestScore = enemy, score
			end
		end
	end
	return best
end

-- Losowy wrog w zasiegu z linia wzroku; adjacentFirst: najpierw ci tuz obok (Eye of the Storm).
function SORCERER.randomEnemy(player, position, range, exclude, adjacentFirst)
	local near, all = {}, {}
	for _, enemy in ipairs(PROFESSION_SPELLS.enemiesAround(player, position, range, range)) do
		local pos = enemy:getPosition()
		if not (exclude and exclude[enemy:getId()]) and position:isSightClear(pos) then
			all[#all + 1] = enemy
			if distance(position, pos) <= 1 then
				near[#near + 1] = enemy
			end
		end
	end
	local list = (adjacentFirst and #near > 0) and near or all
	if #list == 0 then
		return nil
	end
	return list[math.random(#list)]
end

-- Cel przywolania: cel gracza (jesli w zasiegu przywolania), inaczej najblizszy wrog.
function SORCERER.summonTarget(player, creature, reach)
	local position = creature:getPosition()
	local target = player:getTarget()
	if alive(target) and PROFESSION_SPELLS.isEnemy(player, target, true) then
		local pos = target:getPosition()
		if pos.z == position.z and distance(position, pos) <= reach and position:isSightClear(pos) then
			return target
		end
	end
	return SORCERER.nearestEnemy(player, position, reach)
end

-- ------------------------------------------------------------------
-- Czas rzucania, celownik, koszt
-- ------------------------------------------------------------------

function SORCERER.castTime(player, id)
	local time = SORCERER.castMs[id] or 0
	if time > 0 and SORCERER.hasSummon(player, "lightning") then
		time = math.floor(time * 100 / (100 + SORCERER.golemBuff(player, 1907, "castSpeed")))
	end
	return time
end

-- Czar z czasem rzucania (CASTING): cast(caster, variant) na koniec ladowania; false = zwrot kosztow.
function SORCERER.cast(player, id, variant, cast)
	local time = SORCERER.castTime(player, id)
	if not CASTING or time <= 0 then
		return cast(player, variant)
	end
	return CASTING.start(player, {spell = SORCERER.spells[id], time = time}, variant, cast)
end

-- Czy gracza stac na czar z celownikiem (mana albo zycie).
local function affordAimed(player, id)
	local aimed = SORCERER.aimed[id]
	if aimed.mana and player:getMana() < aimed.mana then
		return fail(player, SORCERER.notEnoughMana)
	end
	if SORCERER.lifeCost[id] and not SORCERER.canPay(player, SORCERER.lifeCost[id]) then
		return fail(player, SORCERER.notEnoughLife)
	end
	return true
end

-- Czar z celownikiem: klik -> ladowanie -> koszt i cooldown -> onTarget(caster, position).
-- check(caster) moze zatrzymac czar przed zaplata (np. Tempest bez chmur).
function SORCERER.aim(player, id, onTarget, check)
	local aimed = SORCERER.aimed[id]
	if not GROUND_FX or (check and not check(player)) or not affordAimed(player, id) then
		return false
	end
	GROUND_FX.requestAim(player, SORCERER.spells[id], aimed.size, function(caster, position)
		if (check and not check(caster)) or not affordAimed(caster, id) then
			return
		end
		local function finish(c)
			if (check and not check(c)) or not affordAimed(c, id) then
				return false
			end
			if aimed.mana and not SORCERER.payMana(c, aimed.mana) then
				return false
			end
			if SORCERER.lifeCost[id] and not SORCERER.payLife(c, SORCERER.lifeCost[id]) then
				return false
			end
			SORCERER.cooldown(c, id, aimed.cooldown)
			onTarget(c, position)
			return true
		end
		local time = SORCERER.castTime(caster, id)
		if CASTING and time > 0 then
			CASTING.start(caster, {spell = SORCERER.spells[id], time = time, followDirection = false}, nil, finish)
		else
			finish(caster)
		end
	end)
	return true
end

-- ------------------------------------------------------------------
-- Przywolania (golemy, impy, demon)
-- ------------------------------------------------------------------

-- Zywe przywolania gracza; kind = rodzaj, "golem" = wszystkie golemy, nil = wszystkie.
function SORCERER.summonsOf(player, kind)
	local ps = peek(player)
	if not ps then
		return {}
	end
	local kept, result = {}, {}
	for _, entry in ipairs(ps.summons) do
		if not entry.removed and Creature(entry.cid) then
			kept[#kept + 1] = entry
			local golem = SORCERER.isGolemKind(entry.kind)
			if not kind or entry.kind == kind or (kind == "golem" and golem) then
				result[#result + 1] = entry
			end
		end
	end
	ps.summons = kept
	return result
end

function SORCERER.isGolemKind(kind)
	return kind == "flame" or kind == "stone" or kind == "lightning"
end

function SORCERER.hasSummon(player, kind)
	return #SORCERER.summonsOf(player, kind) > 0
end

function SORCERER.removeSummon(entry)
	entry.removed = true
	local creature = Creature(entry.cid)
	if creature then
		creature:getPosition():sendMagicEffect(CONST_ME_POFF)
		creature:remove()
	end
end

-- Przywoluje stwora rodzaju kind obok gracza (albo na opts.position). Zwraca (stwor, wpis) albo nil.
function SORCERER.summon(player, kind, lifePercent, opts)
	opts = opts or {}
	local def = SORCERER.summonKinds[kind]
	local position = opts.position or player:getPosition()
	local monster = Game.createMonster(def.monster, position, true, false)
	if not monster then
		fail(player, "There is not enough room.")
		return nil
	end
	if player.addSummon then
		player:addSummon(monster)
	else
		monster:setMaster(player)
	end
	if monster.rename then
		monster:rename(def.name, "a " .. def.name:lower())
	end
	monster:setOutfit({lookType = def.outfit})
	local health = math.max(1, percentOf(player:getMaxHealth(), lifePercent))
	monster:setMaxHealth(health)
	monster:addHealth(health)
	local entry = {cid = monster:getId(), kind = kind, next = now() + def.intervalMs,
		expires = opts.expires, extra = opts.extra, spell = opts.spell or def.spell}
	local ps = SORCERER.of(player)
	ps.summons[#ps.summons + 1] = entry
	monster:getPosition():sendMagicEffect(def.effect)
	SORCERER.wake(player)
	return monster, entry
end

-- Buff golema dla gracza: wartosc z punktow czaru razy Golemsmith, x2 przez Golem Onslaught.
function SORCERER.golemBuff(player, id, key)
	local value = SORCERER.value(player, id, key) * (1 + SORCERER.passive(player, 1911, "golemBuff") / 100)
	if SORCERER.buffActive(player, "onslaught") then
		value = value * 2
	end
	return value
end

function SORCERER.golemLimit(player)
	return SORCERER.golemBase + (SORCERER.points(player, 1911) >= 1 and 1 or 0)
end

-- Warunki z buffow golemow: Stone (maks. zycie), Lightning (ruch). Armour Stone, obrazenia Flame
-- i cast Lightning licza sie w locie (damageFactor, increased, castTime).
function SORCERER.applyGolemBuffs(player)
	local ps = SORCERER.of(player)
	local life = SORCERER.hasSummon(player, "stone") and floor(SORCERER.golemBuff(player, 1905, "playerLife")) or 0
	if life ~= ps.golemBuff.life then
		ps.golemBuff.life = life
		if life > 0 then
			PROFESSION_SPELLS.setPassive(player, SORCERER.subIds.stoneLife, {[CONDITION_PARAM_STAT_MAXHITPOINTSPERCENT] = 100 + life})
		else
			PROFESSION_SPELLS.clearPassive(player, SORCERER.subIds.stoneLife)
		end
	end
	local speed = SORCERER.hasSummon(player, "lightning") and SORCERER.golemBuff(player, 1907, "moveSpeed") or 0
	-- haste zdjety przez paraliz wraca dopiero, gdy paraliz minie (dodanie hasty zdjeloby paraliz)
	local missing = speed > 0 and player.getCondition
		and not player:getCondition(CONDITION_HASTE, CONDITIONID_DEFAULT, SORCERER.subIds.lightningHaste)
		and not (player.hasCondition and player:hasCondition(CONDITION_PARALYZE))
	if speed ~= ps.golemBuff.speed or missing then
		ps.golemBuff.speed = speed
		if speed > 0 then
			SORCERER.haste(player, SORCERER.subIds.lightningHaste, speed, -1)
		else
			player:removeCondition(CONDITION_HASTE, CONDITIONID_DEFAULT, SORCERER.subIds.lightningHaste)
		end
	end
end

-- Flame/Stone/Lightning Golem: po jednym z rodzaju (ponowne rzucenie przywoluje go od nowa),
-- najwyzej 2 naraz (3 z Golemsmith) - nadmiar zabiera najstarszy golem.
function SORCERER.summonGolem(player, kind)
	local def = SORCERER.summonKinds[kind]
	for _, entry in ipairs(SORCERER.summonsOf(player, kind)) do
		SORCERER.removeSummon(entry)
	end
	local golems = SORCERER.summonsOf(player, "golem")
	local limit = SORCERER.golemLimit(player)
	local index = 1
	while #golems - index + 1 >= limit do
		SORCERER.removeSummon(golems[index])
		index = index + 1
	end
	local life = SORCERER.value(player, def.spell, "life") * (1 + SORCERER.passive(player, 1911, "golemLife") / 100)
	local monster = SORCERER.summon(player, kind, life)
	SORCERER.applyGolemBuffs(player)
	if monster then
		tell(player, string.format("Your %s rises. Golems: %d/%d.", def.name, #SORCERER.summonsOf(player, "golem"), limit))
	end
	return monster
end

-- Imp (do 2; Archfiend dodaje ponad limit impy "extra", ktore znikaja z nim). Meteor: tylko gdy jest miejsce.
function SORCERER.summonImp(player, opts)
	opts = opts or {}
	if not opts.extra then
		local imps = {}
		for _, entry in ipairs(SORCERER.summonsOf(player, "imp")) do
			if not entry.extra then
				imps[#imps + 1] = entry
			end
		end
		if #imps >= SORCERER.impLimit then
			if opts.onlyIfRoom then
				return nil
			end
			SORCERER.removeSummon(imps[1])
		end
	end
	return SORCERER.summon(player, "imp", SORCERER.value(player, 2104, "life"), opts)
end

-- Akcja przywolania co intervalMs (z SORCERER.pulse).
function SORCERER.summonAct(player, creature, entry)
	local def = SORCERER.summonKinds[entry.kind]
	local target = SORCERER.summonTarget(player, creature, def.reach)
	if not target then
		return false
	end
	if SORCERER.isGolemKind(entry.kind) then
		local from = def.reach > 1 and creature:getPosition() or nil
		SORCERER.elementalHit(player, target, def.element, SORCERER.value(player, def.spell, "damage"),
			{source = creature, from = from})
	elseif entry.kind == "storm" then
		SORCERER.stormGolemWave(player, creature, target)
	elseif entry.kind == "imp" then
		SORCERER.impBolt(player, creature, target)
	elseif entry.kind == "demon" then
		-- oddech ognia: cel i wrogowie tuz przy nim
		local position = target:getPosition()
		local percent = SORCERER.value(player, 2110, "damage")
		creature:getPosition():sendDistanceEffect(position, CONST_ANI_FIRE)
		effectOn(square(position, 1), CONST_ME_FIREAREA)
		for _, enemy in ipairs(PROFESSION_SPELLS.enemiesAround(player, position, 1, 1)) do
			SORCERER.strike(player, enemy, "fire", percent, {source = creature})
		end
		if target:isPlayer() then
			SORCERER.strike(player, target, "fire", percent, {source = creature})
		end
	end
	return true
end

-- Fala golema blyskawic: kierunek od golema do celu (przy przekatnej wygrywa os pionowa), efekt
-- kierunkowy na golemie, obrazenia lightning w pasie 3 kratki szeroko x 2 w glab przed golemem.
function SORCERER.stormGolemDirection(from, to)
	local dx, dy = to.x - from.x, to.y - from.y
	if math.abs(dx) > math.abs(dy) then
		return dx > 0 and "east" or "west"
	end
	return dy > 0 and "south" or "north"
end

function SORCERER.stormGolemWave(player, golem, target)
	local config = SORCERER.stormGolem
	local from, to = golem:getPosition(), target:getPosition()
	local direction = SORCERER.stormGolemDirection(from, to)
	if golem.setDirection then
		golem:setDirection(({north = DIRECTION_NORTH, east = DIRECTION_EAST, south = DIRECTION_SOUTH, west = DIRECTION_WEST})[direction])
	end
	Position(from.x + config.effectAnchor, from.y + config.effectAnchor, from.z):sendMagicEffect(config.effects[direction])
	if golem.setOutfit then
		golem:setOutfit({lookType = config.attackOutfit})
		local golemId = golem:getId()
		addEvent(function()
			local creature = Creature(golemId)
			if creature then
				creature:setOutfit({lookType = SORCERER.summonKinds.storm.outfit})
			end
		end, config.attackMs)
	end
	local percent = SORCERER.value(player, 2011, "damage")
	local function inWave(position)
		local dx, dy = position.x - from.x, position.y - from.y
		local forward, side
		if direction == "north" then forward, side = -dy, dx
		elseif direction == "south" then forward, side = dy, dx
		elseif direction == "east" then forward, side = dx, dy
		else forward, side = -dx, dy end
		return position.z == from.z and forward >= 1 and forward <= config.depth and math.abs(side) <= config.halfWidth
	end
	local struck = {}
	for _, enemy in ipairs(PROFESSION_SPELLS.enemiesAround(player, from, config.depth, config.depth)) do
		if inWave(enemy:getPosition()) then
			struck[enemy:getId()] = true
			SORCERER.strike(player, enemy, "lightning", percent, {source = golem})
		end
	end
	if target:isPlayer() and not struck[target:getId()] and inWave(to) then
		SORCERER.strike(player, target, "lightning", percent, {source = golem})
	end
	return true
end

function SORCERER.impBolt(player, imp, target)
	if not alive(target) or not alive(imp) then
		return false
	end
	local from = imp:getPosition()
	local pos = target:getPosition()
	if from.z ~= pos.z or distance(from, pos) > SORCERER.summonKinds.imp.reach or not from:isSightClear(pos) then
		return false
	end
	return SORCERER.strike(player, target, "fire", SORCERER.value(player, 2104, "damage"),
		{source = imp, from = from, missile = CONST_ANI_FIRE})
end

-- ------------------------------------------------------------------
-- Elementalist: Rezonans i reakcje
-- ------------------------------------------------------------------

function SORCERER.resonanceOf(target)
	local entry = state().resonance[target:getId()]
	if entry and entry.element and entry.expires > now() then
		return entry.element
	end
	return nil
end

local function setResonance(player, targetId, element)
	local old = state().resonance[targetId]
	state().resonance[targetId] = {element = element, expires = now() + SORCERER.resonance.durationMs,
		owner = player:getId(), lock = old and old.lock or 0}
end

-- Po trafieniu zywiolem: Rezonans albo reakcja (zuzywa Rezonans, blokada 0.5 s na wroga).
-- Elemental Avatar: kazde trafienie to reakcja (po kolei Overload, Magma, Fulgurite).
function SORCERER.resonate(player, targetId, position, element)
	local t = now()
	local entry = state().resonance[targetId]
	if entry and entry.owner ~= player:getId() then
		entry = nil
	end
	local locked = entry ~= nil and entry.lock > t
	local current = entry and entry.element and entry.expires > t and entry.element or nil
	local reaction
	if not locked then
		if SORCERER.buffActive(player, "avatar") then
			local ps = SORCERER.of(player)
			ps.avatarStep = ps.avatarStep % #SORCERER.avatarOrder + 1
			reaction = SORCERER.avatarOrder[ps.avatarStep]
		elseif current and current ~= element then
			reaction = SORCERER.reactionOf[current][element]
		end
	end
	if not reaction then
		setResonance(player, targetId, element)
		return nil
	end
	state().resonance[targetId] = {expires = 0, owner = player:getId(), lock = t + SORCERER.resonance.lockMs}
	SORCERER.react(player, reaction, targetId, position)
	return reaction
end

-- Trafienie zywiolem Elementalisty (czar albo golem). Zwraca nazwe reakcji albo nil.
function SORCERER.elementalHit(player, target, element, percent, opts)
	if not alive(target) then
		return nil
	end
	local targetId = target:getId()
	local position = target:getPosition()
	if not SORCERER.strike(player, target, element, percent, opts) then
		return nil
	end
	return SORCERER.resonate(player, targetId, position, element)
end

-- Mnoznik reakcji: Cascade + Elemental Avatar.
function SORCERER.reactionFactor(player)
	local bonus = SORCERER.passive(player, 1906, "reaction")
	if SORCERER.buffActive(player, "avatar") then
		bonus = bonus + SORCERER.value(player, 1912, "reaction")
	end
	return 1 + bonus / 100
end

local REACTION_NAMES = {overload = "Overload", magma = "Magma", fulgurite = "Fulgurite"}

function SORCERER.react(player, reaction, targetId, position)
	local factor = SORCERER.reactionFactor(player)
	local hit = {}
	if reaction == "overload" then
		local percent = SORCERER.overload.percent * factor / 2
		effectOn(square(position, SORCERER.overload.radius), CONST_ME_ENERGYAREA)
		position:sendMagicEffect(CONST_ME_EXPLOSIONAREA)
		for _, enemy in ipairs(PROFESSION_SPELLS.enemiesAround(player, position, SORCERER.overload.radius, SORCERER.overload.radius)) do
			local id = enemy:getId()
			SORCERER.strike(player, enemy, "fire", percent)
			local again = Creature(id)
			if alive(again) then
				SORCERER.strike(player, again, "lightning", percent)
			end
			hit[#hit + 1] = id
		end
	elseif reaction == "magma" then
		hit = SORCERER.magmaPool(player, position, factor)
	elseif reaction == "fulgurite" then
		local target = Creature(targetId)
		if alive(target) then
			state().fulgurite[targetId] = {expires = now() + SORCERER.fulgurite.durationMs, owner = player:getId(),
				bonus = SORCERER.fulgurite.bonus * factor}
			SORCERER.slow(target, SORCERER.subIds.fulguriteSlow, SORCERER.fulgurite.slow, SORCERER.fulgurite.durationMs)
			position:sendMagicEffect(CONST_ME_BLOCKHIT)
			position:sendMagicEffect(CONST_ME_PURPLEENERGY)
			hit[#hit + 1] = targetId
		end
	end
	-- Cascade: trzeci zywiol na wszystkich trafionych - jedna reakcja przygotowuje nastepna.
	if SORCERER.points(player, 1906) >= 1 then
		local third = SORCERER.thirdElement[reaction]
		for _, id in ipairs(hit) do
			if Creature(id) then
				setResonance(player, id, third)
			end
		end
	end
	SORCERER.onReaction(player, reaction)
	return hit
end

-- Magma: kaluza 3x3 na 3 s, co sekunde ogien i spowolnienie stojacych w niej. Zwraca trafionych w 1. ticku.
function SORCERER.magmaPool(player, position, factor)
	local playerId = player:getId()
	local center = Position(position.x, position.y, position.z)
	local rule = SORCERER.magma
	local first = {}
	local function burn(round)
		local caster = Player(playerId)
		if not caster then
			return
		end
		effectOn(square(center, rule.radius), CONST_ME_FIREAREA)
		for _, enemy in ipairs(PROFESSION_SPELLS.enemiesAround(caster, center, rule.radius, rule.radius)) do
			if round == 1 then
				first[#first + 1] = enemy:getId()
			end
			SORCERER.slow(enemy, SORCERER.subIds.magmaSlow, rule.slow, rule.intervalMs + 200)
			SORCERER.strike(caster, enemy, "fire", rule.percent * factor)
		end
		if round < rule.ticks then
			addEvent(burn, rule.intervalMs, round + 1)
		end
	end
	burn(1)
	return first
end

-- Reakcja: Elemental Ward (leczenie i mana, raz na sekunde), Prismatic Shield (+1 warstwa).
function SORCERER.onReaction(player, reaction)
	local ps = SORCERER.of(player)
	local t = now()
	if AURAS and AURAS.isActive(player, "Elemental Ward") and ps.wardAt <= t then
		ps.wardAt = t + SORCERER.ward.intervalMs
		local heal = percentOf(player:getMaxHealth(), SORCERER.value(player, 1902, "heal"))
		local mana = percentOf(player:getMaxMana(), SORCERER.value(player, 1902, "mana"))
		if heal > 0 then
			player:addHealth(heal)
		end
		if mana > 0 then
			player:addMana(mana)
		end
		player:getPosition():sendMagicEffect(CONST_ME_MAGIC_BLUE)
	end
	local shield = ps.barriers.prismatic
	if shield and shield.expires > t and shield.layers < SORCERER.prismaticShield.maxLayers then
		if shield.layers == 0 then
			shield.current = shield.per
		end
		shield.layers = shield.layers + 1
		tell(player, string.format("%s! Prismatic Shield: %d layers.", REACTION_NAMES[reaction], shield.layers))
	end
end

-- ------------------------------------------------------------------
-- Stormweaver: Static, lancuchy, chmury
-- ------------------------------------------------------------------

function SORCERER.staticOf(target)
	local entry = state().static[target:getId()]
	if not entry or entry.expires <= now() then
		return 0
	end
	return entry.stacks
end

-- Dodaje Static wrogowi (Storm Incarnate: +1 do kazdego trafienia, Static Field: zebrane ladunki).
function SORCERER.addStatic(player, target, amount)
	if not alive(target) then
		return 0
	end
	if SORCERER.buffActive(player, "incarnate") then
		amount = amount + 1
	end
	local ps = peek(player)
	local walk = ps and ps.walk
	if walk and walk.charges > 0 and walk.expires > now() then
		amount = amount + walk.charges
		walk.charges = 0
	end
	local id = target:getId()
	local entry = state().static[id]
	if not entry or entry.expires <= now() then
		entry = {stacks = 0}
	end
	entry.stacks = math.min(SORCERER.static.max, entry.stacks + amount)
	entry.expires = now() + SORCERER.static.durationMs
	state().static[id] = entry
	SORCERER.slow(target, SORCERER.subIds.staticSlow, entry.stacks * SORCERER.static.slowPerStack, SORCERER.static.durationMs)
	return entry.stacks
end

-- Zabiera stosy (Lightning Nova) - zwraca ich liczbe.
function SORCERER.consumeStatic(target)
	local stacks = SORCERER.staticOf(target)
	state().static[target:getId()] = nil
	if stacks > 0 then
		target:removeCondition(CONDITION_PARALYZE, CONDITIONID_DEFAULT, SORCERER.subIds.staticSlow)
	end
	return stacks
end

function SORCERER.lightningHit(player, target, percent, opts)
	if not alive(target) then
		return false
	end
	local id = target:getId()
	if not SORCERER.strike(player, target, "lightning", percent, opts) then
		return false
	end
	local again = Creature(id)
	if alive(again) then
		SORCERER.addStatic(player, again, opts and opts.static or 1)
	end
	return true
end

-- Blyskawica lancuchowa: cel, potem do `jumps` kolejnych wrogow w 3 kratkach (z naladowanego 5),
-- najpierw do naladowanych; -10% obrazen za skok. Zwraca liczbe trafionych.
function SORCERER.chain(player, first, percent, jumps, opts)
	opts = opts or {}
	local hit = {}
	local current = first
	local from = opts.from
	local count = 0
	while alive(current) do
		local id = current:getId()
		local position = current:getPosition()
		local charged = SORCERER.staticOf(current) > 0
		SORCERER.lightningHit(player, current, percent, {from = from, static = opts.static})
		hit[id] = true
		count = count + 1
		if count > jumps then
			break
		end
		local reach = SORCERER.chainRule.range + (charged and SORCERER.chainRule.staticReach or 0)
		current = SORCERER.nearestEnemy(player, position, reach, hit, true)
		from = position
		percent = percent * (1 - SORCERER.chainRule.falloff / 100)
	end
	return count
end

function SORCERER.chainJumps(player)
	local points = math.max(1, SORCERER.points(player, 2003))
	return 3 + (points >= 5 and 1 or 0) + (points >= 10 and 1 or 0)
end

-- Stale chmury Thunderhead: 1 (pasyw Stormcaller, ktory je dodawal, zastapiony golemem 25.11.2026).
function SORCERER.permanentCloudMax(player)
	if not (AURAS and AURAS.isActive(player, "Thunderhead")) then
		return 0
	end
	return 1
end

local function pruneTimes(list, t)
	local kept = {}
	for _, expires in ipairs(list) do
		if expires > t then
			kept[#kept + 1] = expires
		end
	end
	return kept
end

function SORCERER.cloudCounts(player)
	local ps = peek(player)
	local t = now()
	local permanent = SORCERER.permanentCloudMax(player)
	local extra = 0
	if ps then
		ps.spentClouds = pruneTimes(ps.spentClouds, t)
		ps.extraClouds = pruneTimes(ps.extraClouds, t)
		permanent = math.max(0, permanent - #ps.spentClouds)
		extra = #ps.extraClouds
	end
	local incarnate = SORCERER.buffActive(player, "incarnate") and SORCERER.incarnate.clouds or 0
	return permanent, extra, incarnate
end

function SORCERER.cloudCount(player)
	local permanent, extra, incarnate = SORCERER.cloudCounts(player)
	return permanent + extra + incarnate
end

-- Chmura czasowa (Ball Lightning, Thunderstorm): najwyzej 2 naraz, nowa wypiera najstarsza.
function SORCERER.addExtraCloud(player, ms)
	local ps = SORCERER.of(player)
	ps.extraClouds = pruneTimes(ps.extraClouds, now())
	table.sort(ps.extraClouds)
	while #ps.extraClouds >= SORCERER.clouds.extraMax do
		table.remove(ps.extraClouds, 1)
	end
	ps.extraClouds[#ps.extraClouds + 1] = now() + ms
	player:getPosition():sendMagicEffect(CONST_ME_BIGCLOUDS)
	SORCERER.wake(player)
	return #ps.extraClouds
end

-- Tempest zuzywa chmury: czasowe znikaja, stale (Thunderhead) wracaja po 4 s. Zwraca ich liczbe.
function SORCERER.spendClouds(player)
	local permanent, extra, incarnate = SORCERER.cloudCounts(player)
	local ps = SORCERER.of(player)
	ps.extraClouds = {}
	for _ = 1, permanent do
		ps.spentClouds[#ps.spentClouds + 1] = now() + SORCERER.clouds.reformMs
	end
	return permanent + extra + incarnate
end

function SORCERER.cloudPercent(player)
	local bonus = 0
	if SORCERER.buffActive(player, "thunderstorm") then
		bonus = bonus + SORCERER.value(player, 2009, "cloudDamage")
	end
	return SORCERER.value(player, 2004, "damage") * (1 + bonus / 100)
end

-- Kazda chmura razi wroga w 4 kratkach (Eye of the Storm: najpierw tych obok).
function SORCERER.cloudStrike(player)
	local count = SORCERER.cloudCount(player)
	if count <= 0 then
		return 0
	end
	local position = player:getPosition()
	local percent = SORCERER.cloudPercent(player)
	local jumps = SORCERER.buffActive(player, "thunderstorm") and SORCERER.thunderstorm.jumps or 0
	local eye = SORCERER.points(player, 2008) >= 1
	local used = {}
	local struck = 0
	for _ = 1, count do
		local target = SORCERER.randomEnemy(player, position, SORCERER.clouds.range, used, eye)
		if not target then
			break
		end
		used[target:getId()] = true
		-- chmurka nad trafionym (jak na koncu Ball Lightning); po trafieniu, zeby byla rysowana
		-- nad blyskiem pioruna, a nie pod nim
		local struckAt = target:getPosition()
		SORCERER.chain(player, target, percent, jumps)
		struckAt:sendMagicEffect(CONST_ME_BIGCLOUDS)
		struck = struck + 1
	end
	return struck
end

-- Storm Shield peka: wyladowanie wokol gracza (poza hakiem obrazen - addEvent).
function SORCERER.stormDischarge(player)
	local playerId = player:getId()
	local percent = SORCERER.value(player, 2005, "discharge")
	addEvent(function()
		local caster = Player(playerId)
		if not caster then
			return
		end
		local position = caster:getPosition()
		local rule = SORCERER.stormShield
		effectOn(square(position, rule.radius), CONST_ME_ENERGYAREA)
		for _, enemy in ipairs(PROFESSION_SPELLS.enemiesAround(caster, position, rule.radius, rule.radius)) do
			SORCERER.lightningHit(caster, enemy, percent, {static = rule.static})
		end
	end, 0)
end

-- ------------------------------------------------------------------
-- Infernalist: magia krwi, pakty
-- ------------------------------------------------------------------

-- Cena czaru w zyciu: % maks. zycia, minus Hellblood, minus 30% przy demonie.
function SORCERER.lifePrice(player, percent)
	local cost = player:getMaxHealth() * percent / 100
	cost = cost * (1 - SORCERER.passive(player, 2111, "cost") / 100)
	if SORCERER.hasSummon(player, "demon") then
		cost = cost * (1 - SORCERER.demonCostReduction / 100)
	end
	return math.max(1, floor(cost))
end

function SORCERER.canPay(player, percent)
	if SORCERER.buffActive(player, "archfiend") or SORCERER.buffActive(player, "pact") then
		return true
	end
	return SORCERER.lifePrice(player, percent) < player:getHealth()
end

-- Zdejmuje zycie bez wyzwalania barier i odpornosci (hak obrazen widzi flage paying).
function SORCERER.loseLife(player, amount)
	amount = math.min(math.floor(amount), player:getHealth() - 1)
	if amount <= 0 then
		return 0
	end
	local ps = SORCERER.of(player)
	ps.paying = true
	local ok, err = pcall(player.addHealth, player, -amount)
	ps.paying = false
	if not ok then
		print("[SORCERER] loseLife: " .. tostring(err))
	end
	return amount
end

-- Placi zyciem za czar (Archfiend: leczy zamiast tego, Demonic Pact: zapisuje dlug).
-- Kazda zaplata wola impy (darmowy pocisk) i z Hellblood leczy przywolania.
function SORCERER.payLife(player, percent, quiet)
	local cost = SORCERER.lifePrice(player, percent)
	local ps = SORCERER.of(player)
	if SORCERER.buffActive(player, "archfiend") then
		player:addHealth(cost)
		player:getPosition():sendMagicEffect(CONST_ME_MAGIC_RED)
	elseif SORCERER.buffActive(player, "pact") then
		ps.debt = ps.debt + cost
	else
		if cost >= player:getHealth() then
			if not quiet then
				fail(player, SORCERER.notEnoughLife)
			end
			return false
		end
		SORCERER.loseLife(player, cost)
		player:getPosition():sendMagicEffect(CONST_ME_DRAWBLOOD)
		if SORCERER.buffActive(player, "ember") then
			SORCERER.refundLater(player, percentOf(cost, SORCERER.value(player, 2102, "refund")))
		end
	end
	SORCERER.bloodCalls(player, cost)
	return true
end

-- Ember Skin: zwrot czesci zaplaconego zycia w 4 ratach co sekunde.
function SORCERER.refundLater(player, amount)
	local rule = SORCERER.emberSkin
	local part = math.floor(amount / rule.refundTicks)
	if part < 1 then
		return 0
	end
	local playerId = player:getId()
	for i = 1, rule.refundTicks do
		addEvent(function()
			local caster = Player(playerId)
			if caster and caster:getHealth() > 0 then
				caster:addHealth(part)
			end
		end, i * rule.refundMs)
	end
	return part
end

-- "Krew wola impy": kazdy imp rzuca darmowy pocisk w cel gracza; Hellblood leczy impy i demona.
function SORCERER.bloodCalls(player, paid)
	local target = player:getTarget()
	local fired = 0
	local heal = SORCERER.points(player, 2111) >= 1 and paid or 0
	for _, entry in ipairs(SORCERER.summonsOf(player)) do
		local creature = Creature(entry.cid)
		if creature and (entry.kind == "imp" or entry.kind == "demon") then
			if heal > 0 then
				creature:addHealth(heal)
			end
			if entry.kind == "imp" and alive(target) and PROFESSION_SPELLS.isEnemy(player, target, true)
					and SORCERER.impBolt(player, creature, target) then
				fired = fired + 1
			end
		end
	end
	return fired
end

-- Koniec Demonic Pact: dlug = Y% niezaplaconych kosztow (nigdy ponizej 1 zycia).
function SORCERER.settlePact(player)
	local ps = peek(player)
	if not ps or not ps.pactOpen then
		return 0
	end
	ps.pactOpen = false
	ps.buffs.pact = nil
	local debt = percentOf(ps.debt, SORCERER.value(player, 2107, "debt"))
	ps.debt = 0
	local paid = SORCERER.loseLife(player, debt)
	if paid > 0 then
		player:getPosition():sendMagicEffect(CONST_ME_MORTAREA)
		tell(player, string.format("The demons collect their debt: %d life.", paid))
	else
		tell(player, "Your demonic pact ends.")
	end
	return paid
end

function SORCERER.reserveLife(player, id, percent)
	return PROFESSION_SPELLS.setPassive(player, PROFESSION_SPELLS.subIdBase.reserve + id,
		{[CONDITION_PARAM_STAT_MAXHITPOINTSPERCENT] = math.max(1, 100 - percent)})
end

function SORCERER.releaseLife(player, id)
	PROFESSION_SPELLS.clearPassive(player, PROFESSION_SPELLS.subIdBase.reserve + id)
end

-- Pact of Embers co sekunde: regeneracja i piekielny ogien na wrogach tuz obok.
function SORCERER.embersTick(player)
	local heal = percentOf(player:getMaxHealth(), SORCERER.value(player, 2108, "regen"))
	if heal > 0 and player:getHealth() < player:getMaxHealth() then
		player:addHealth(heal)
	end
	local percent = SORCERER.value(player, 2108, "damage")
	for _, enemy in ipairs(PROFESSION_SPELLS.enemiesAround(player, player:getPosition(), 1, 1)) do
		SORCERER.strike(player, enemy, "fire", percent, {effect = CONST_ME_FIREATTACK})
	end
	return true
end

-- Flame Wall: czy linia lotu Fireballa przecina sciane gracza.
function SORCERER.crossesWall(player, from, to)
	local ps = peek(player)
	local wall = ps and ps.wall
	if not wall or wall.expires <= now() or from.z ~= to.z then
		return false
	end
	local steps = distance(from, to)
	for i = 1, steps do
		local x = from.x + math.floor((to.x - from.x) * i / steps + 0.5)
		local y = from.y + math.floor((to.y - from.y) * i / steps + 0.5)
		if wall.tiles[tileKey(x, y, from.z)] then
			return true
		end
	end
	return false
end

function SORCERER.fireball(player, target)
	local from, to = player:getPosition(), target:getPosition()
	local hellfire = SORCERER.crossesWall(player, from, to)
	local bonus = hellfire and SORCERER.value(player, 2103, "fireball") or 0
	local radius = hellfire and SORCERER.fireballRule.hellfireRadius or SORCERER.fireballRule.radius
	local percent = SORCERER.value(player, 2101, "damage") * (1 + bonus / 100)
	local splash = SORCERER.value(player, 2101, "splash") * (1 + bonus / 100)
	local targetId = target:getId()
	effectOn(square(to, radius), hellfire and CONST_ME_EXPLOSIONAREA or CONST_ME_FIREAREA)
	SORCERER.strike(player, target, "fire", percent, {from = from, missile = CONST_ANI_FIRE})
	for _, enemy in ipairs(PROFESSION_SPELLS.enemiesAround(player, to, radius, radius)) do
		if enemy:getId() ~= targetId then
			SORCERER.strike(player, enemy, "fire", splash)
		end
	end
	return hellfire
end

-- ------------------------------------------------------------------
-- Bariery i otrzymane obrazenia
-- ------------------------------------------------------------------

-- Mnoznik obrazen jednego typu: Ember Skin (ogien), Eye of the Storm (pociski i czary przy chmurze),
-- Stone Golem (armour wiekszy o X% - melee i dystans, tam gdzie armor dziala).
function SORCERER.damageFactor(player, combatType, origin)
	if combatType == COMBAT_HEALING or combatType == COMBAT_NONE then
		return 1
	end
	local factor = 1
	if combatType == COMBAT_FIREDAMAGE and SORCERER.buffActive(player, "ember") then
		factor = factor * (1 - SORCERER.value(player, 2102, "fireResist") / 100)
	end
	if (origin == ORIGIN_RANGED or origin == ORIGIN_SPELL) and SORCERER.points(player, 2008) >= 1
			and SORCERER.cloudCount(player) > 0 then
		factor = factor * (1 - SORCERER.passive(player, 2008, "reduction") / 100)
	end
	if combatType == COMBAT_PHYSICALDAMAGE and (origin == ORIGIN_MELEE or origin == ORIGIN_RANGED)
			and player.getArmorValue and SORCERER.hasSummon(player, "stone") then
		local _, percent = player:getArmorValue()
		percent = percent or 0
		if percent > 0 and percent < SORCERER.armourReductionMax then
			local boosted = math.min(SORCERER.armourReductionMax, percent * (1 + SORCERER.golemBuff(player, 1905, "armour") / 100))
			factor = factor * (100 - boosted) / (100 - percent)
		end
	end
	return factor
end

-- Pochlania obrazenia barierami (Prismatic warstwami, potem Storm, potem Infernal). Zwraca ile.
function SORCERER.absorb(player, amount)
	local ps = peek(player)
	if not ps or amount <= 0 then
		return 0
	end
	local t = now()
	local barriers = ps.barriers
	local absorbed = 0
	local prism = barriers.prismatic
	if prism and prism.expires <= t then
		barriers.prismatic = nil
		prism = nil
	end
	while prism and prism.layers > 0 and amount > 0 do
		local take = math.min(prism.current, amount)
		prism.current = prism.current - take
		amount = amount - take
		absorbed = absorbed + take
		if prism.current <= 0 then
			prism.layers = prism.layers - 1
			prism.current = prism.layers > 0 and prism.per or 0
			tell(player, prism.layers > 0 and string.format("A prismatic layer shatters (%d left).", prism.layers)
				or "Your prismatic shield shatters.")
		end
	end
	for _, key in ipairs({"storm", "infernal"}) do
		local barrier = barriers[key]
		if barrier and barrier.expires <= t then
			barriers[key] = nil
			barrier = nil
		end
		if barrier and amount > 0 then
			local take = math.min(barrier.amount, amount)
			barrier.amount = barrier.amount - take
			amount = amount - take
			absorbed = absorbed + take
			if barrier.amount <= 0 then
				barriers[key] = nil
				if key == "storm" then
					tell(player, "Your storm shield breaks and discharges!")
					SORCERER.stormDischarge(player)
				else
					tell(player, "Your infernal shield breaks.")
				end
			end
		end
	end
	return absorbed
end

function SORCERER.onTakeDamage(player, attacker, primary, primaryType, secondary, secondaryType, origin)
	local ps = peek(player)
	if ps and ps.paying then
		return primary, primaryType, secondary, secondaryType
	end
	if primary > 0 and primaryType ~= COMBAT_HEALING then
		primary = math.max(0, math.floor(primary * SORCERER.damageFactor(player, primaryType, origin) + 0.5))
	end
	if secondary > 0 and secondaryType ~= COMBAT_HEALING then
		secondary = math.max(0, math.floor(secondary * SORCERER.damageFactor(player, secondaryType, origin) + 0.5))
	end
	if ps then
		primary = primary - SORCERER.absorb(player, primary)
		secondary = secondary - SORCERER.absorb(player, secondary)
	end
	return primary, primaryType, secondary, secondaryType
end

-- ------------------------------------------------------------------
-- Puls gracza (co 0.5 s, dopoki cos dziala): przywolania, chmury, Static Field, ostateczne, pakt
-- ------------------------------------------------------------------

local function sweep()
	local t = now()
	if t - state().lastSweep < SORCERER.sweepMs then
		return
	end
	state().lastSweep = t
	for _, name in ipairs({"resonance", "fulgurite", "static"}) do
		local list = state()[name]
		for id, entry in pairs(list) do
			if entry.expires <= t and (not entry.lock or entry.lock <= t) then
				list[id] = nil
			end
		end
	end
end

local function pulseSummons(player, ps, t, safe)
	local any, changed = false, false
	local avatar = SORCERER.buffActive(player, "avatar")
	for _, entry in ipairs(ps.summons) do
		local creature = not entry.removed and Creature(entry.cid) or nil
		if not creature then
			changed = true
		elseif entry.expires and entry.expires <= t then
			SORCERER.removeSummon(entry)
			changed = true
		else
			any = true
			if avatar and SORCERER.isGolemKind(entry.kind) and creature:getHealth() < creature:getMaxHealth() then
				creature:addHealth(creature:getMaxHealth())
			end
			if safe and entry.next <= t then
				entry.next = t + SORCERER.summonKinds[entry.kind].intervalMs
				SORCERER.summonAct(player, creature, entry)
			end
		end
	end
	if changed then
		SORCERER.summonsOf(player)
	end
	SORCERER.applyGolemBuffs(player)
	return any
end

local function pulseWalk(player, ps, t)
	local walk = ps.walk
	if not walk then
		return false
	end
	if walk.expires <= t then
		ps.walk = nil
		return false
	end
	if not SORCERER.buffActive(player, "staticField") then
		return true -- ladunki czekaja jeszcze chwile na trafienie
	end
	local position = player:getPosition()
	local last = walk.last
	if last and last.z == position.z then
		walk.distance = walk.distance + math.min(2, distance(last, position))
	end
	walk.last = {x = position.x, y = position.y, z = position.z}
	local rule = SORCERER.staticField
	while walk.distance >= rule.tilesPerCharge and walk.charges < rule.maxCharges do
		walk.distance = walk.distance - rule.tilesPerCharge
		walk.charges = walk.charges + 1
		player:getPosition():sendMagicEffect(CONST_ME_ENERGYHIT)
		tell(player, string.format("Static charge: %d/%d.", walk.charges, rule.maxCharges))
	end
	if walk.charges >= rule.maxCharges then
		walk.distance = 0
	end
	return true
end

function SORCERER.pulseOnce(player, ps)
	local t = now()
	local safe = not inProtectionZone(player)
	local busy = pulseSummons(player, ps, t, safe)

	-- chmury burzowe
	local thunderhead = AURAS and AURAS.isActive(player, "Thunderhead")
	local clouds = SORCERER.cloudCount(player)
	if clouds > 0 or thunderhead then
		busy = true
	end
	if clouds > 0 and safe and ps.nextCloud <= t then
		ps.nextCloud = t + (SORCERER.buffActive(player, "thunderstorm") and SORCERER.clouds.stormIntervalMs or SORCERER.clouds.intervalMs)
		player:getPosition():sendMagicEffect(CONST_ME_SMALLCLOUDS)
		SORCERER.cloudStrike(player)
	end

	if pulseWalk(player, ps, t) then
		busy = true
	end

	-- Storm Incarnate: co 0.5 s piorun w losowego wroga (+2 skoki), nic nie spowalnia
	if SORCERER.buffActive(player, "incarnate") then
		busy = true
		player:removeCondition(CONDITION_PARALYZE, CONDITIONID_COMBAT)
		player:removeCondition(CONDITION_PARALYZE, CONDITIONID_DEFAULT)
		if safe then
			local target = SORCERER.randomEnemy(player, player:getPosition(), SORCERER.incarnate.range)
			if target then
				target:getPosition():sendMagicEffect(CONST_ME_BIGCLOUDS)
				SORCERER.chain(player, target, SORCERER.value(player, 2012, "damage"), SORCERER.incarnate.jumps)
			end
		end
	end

	-- Archfiend: co 3 s imp ponad limit, znika razem z buffem
	if SORCERER.buffActive(player, "archfiend") then
		busy = true
		if (ps.nextImp or 0) <= t then
			ps.nextImp = t + SORCERER.archfiend.impEveryMs
			local extras = 0
			for _, entry in ipairs(SORCERER.summonsOf(player, "imp")) do
				if entry.extra then
					extras = extras + 1
				end
			end
			if extras < SORCERER.archfiend.maxExtraImps then
				SORCERER.summonImp(player, {extra = true, expires = ps.buffs.archfiend})
			end
		end
	end

	-- Demonic Pact: po 15 s dlug
	if ps.pactOpen then
		busy = true
		if not SORCERER.buffActive(player, "pact") then
			SORCERER.settlePact(player)
		end
	end

	for _, name in ipairs({"onslaught", "avatar", "thunderstorm", "staticField"}) do
		if SORCERER.buffActive(player, name) then
			busy = true
		end
	end
	sweep()
	return busy
end

function SORCERER.pulse(playerId)
	local ps = state().players[playerId]
	if not ps then
		return
	end
	ps.pulseEvent = nil
	local player = Player(playerId)
	if not player then
		SORCERER.forget(playerId)
		return
	end
	local ok, busy = pcall(SORCERER.pulseOnce, player, ps)
	if not ok then
		print("[SORCERER] pulse: " .. tostring(busy))
		busy = false
	end
	if busy and state().players[playerId] == ps then
		ps.pulseEvent = addEvent(SORCERER.pulse, SORCERER.pulseMs, playerId)
	end
end

function SORCERER.wake(player)
	local ps = SORCERER.of(player)
	if not ps.pulseEvent then
		ps.pulseEvent = addEvent(SORCERER.pulse, SORCERER.pulseMs, player:getId())
	end
end

-- ------------------------------------------------------------------
-- Czary: Elementalist
-- ------------------------------------------------------------------

local A = SORCERER.actions

-- Prismatic Bolt: kazde rzucenie bierze nastepny zywiol (ogien, blyskawica, ziemia).
A[1901] = function(player, variant)
	return SORCERER.cast(player, 1901, variant, function(caster, var)
		local target = targetOf(var)
		if not target then
			return false
		end
		local ps = SORCERER.of(caster)
		ps.cycle = ps.cycle % #SORCERER.cycle + 1
		local element = SORCERER.cycle[ps.cycle]
		SORCERER.elementalHit(caster, target, element, SORCERER.value(caster, 1901, "damage"),
			{from = caster:getPosition()})
		return true
	end)
end

A[1902] = function(player)
	return AURAS.toggle(player, "Elemental Ward")
end

local function golemAction(kind)
	return function(player, variant)
		if inProtectionZone(player) then
			return fail(player, "You cannot summon here.")
		end
		return SORCERER.cast(player, SORCERER.summonKinds[kind].spell, variant, function(caster)
			return SORCERER.summonGolem(caster, kind) ~= nil
		end)
	end
end
A[1903] = golemAction("flame")
A[1905] = golemAction("stone")
A[1907] = golemAction("lightning")

-- Summon Lightning Golem (2011, Stormweaver): jeden golem naraz, staly; bije fala (stormGolemWave).
A[2011] = function(player, variant)
	if inProtectionZone(player) then
		return fail(player, "You cannot summon here.")
	end
	return SORCERER.cast(player, 2011, variant, function(caster)
		for _, entry in ipairs(SORCERER.summonsOf(caster, "storm")) do
			SORCERER.removeSummon(entry)
		end
		local monster = SORCERER.summon(caster, "storm", SORCERER.value(caster, 2011, "life"))
		if monster then
			tell(caster, "Your Lightning Golem rises.")
		end
		return monster ~= nil
	end)
end

-- Kratki fali przed postacia: length w przod, 2*halfWidth+1 w poprzek.
function SORCERER.waveTiles(position, direction, length, halfWidth)
	local step = STEPS[direction] or STEPS[2]
	local px, py = -step[2], step[1]
	local tiles = {}
	for forward = 1, length do
		for side = -halfWidth, halfWidth do
			tiles[#tiles + 1] = Position(position.x + step[1] * forward + px * side,
				position.y + step[2] * forward + py * side, position.z)
		end
	end
	return tiles
end

-- Wrogowie stojacy na podanych kratkach.
function SORCERER.enemiesOnTiles(player, center, radius, tiles)
	local keys = {}
	for _, position in ipairs(tiles) do
		keys[tileKey(position.x, position.y, position.z)] = true
	end
	local result = {}
	for _, enemy in ipairs(PROFESSION_SPELLS.enemiesAround(player, center, radius, radius)) do
		local pos = enemy:getPosition()
		if keys[tileKey(pos.x, pos.y, pos.z)] then
			result[#result + 1] = enemy
		end
	end
	return result
end

A[1904] = function(player, variant)
	return SORCERER.cast(player, 1904, variant, function(caster)
		local position = caster:getPosition()
		local rule = SORCERER.earthenWave
		local tiles = SORCERER.waveTiles(position, caster:getDirection(), rule.length, rule.halfWidth)
		effectOn(tiles, CONST_ME_STONES)
		local percent = SORCERER.value(caster, 1904, "damage")
		for _, enemy in ipairs(SORCERER.enemiesOnTiles(caster, position, rule.length, tiles)) do
			SORCERER.elementalHit(caster, enemy, "earth", percent)
		end
		return true
	end)
end

A[1908] = function(player)
	local per = math.max(1, percentOf(player:getMaxHealth(), SORCERER.value(player, 1908, "layer")))
	SORCERER.of(player).barriers.prismatic = {expires = now() + SORCERER.prismaticShield.durationMs,
		per = per, current = per, layers = 1}
	player:getPosition():sendMagicEffect(CONST_ME_MAGIC_BLUE)
	tell(player, string.format("A prismatic shield surrounds you (%d per layer). Reactions add layers.", per))
	return true
end

-- Confluence: 5x5 na 4 s, co 0.5 s nastepny zywiol w kazdego wroga w srodku.
A[1909] = function(player)
	return SORCERER.aim(player, 1909, function(caster, position)
		local playerId = caster:getId()
		local center = Position(position.x, position.y, position.z)
		local rule = SORCERER.confluence
		local percent = SORCERER.value(caster, 1909, "damage")
		local function pulse(round)
			local c = Player(playerId)
			if not c then
				return
			end
			local element = SORCERER.cycle[(round - 1) % #SORCERER.cycle + 1]
			effectOn(square(center, rule.radius), SORCERER.elements[element].area)
			for _, enemy in ipairs(PROFESSION_SPELLS.enemiesAround(c, center, rule.radius, rule.radius)) do
				SORCERER.elementalHit(c, enemy, element, percent)
			end
			if round < rule.ticks then
				addEvent(pulse, rule.intervalMs, round + 1)
			end
		end
		pulse(1)
	end)
end

-- Wolna kratka obok celu (Golem Onslaught).
local function freeTileNear(position)
	for dx = -1, 1 do
		for dy = -1, 1 do
			if dx ~= 0 or dy ~= 0 then
				local pos = Position(position.x + dx, position.y + dy, position.z)
				local tile = Tile(pos)
				if tile and tile:getGround() and not tile:hasProperty(CONST_PROP_BLOCKSOLID)
						and not tile:hasFlag(TILESTATE_PROTECTIONZONE) and tile:getCreatureCount() == 0 then
					return pos
				end
			end
		end
	end
	return nil
end

-- Golem Onslaught: golemy doskakuja do celu i bija po kolei swoim zywiolem; buffy x2 przez 6 s.
A[1910] = function(player, variant)
	local target = targetOf(variant)
	local golems = SORCERER.summonsOf(player, "golem")
	if not target then
		return false
	end
	if #golems == 0 then
		return fail(player, "You have no golems.")
	end
	local playerId, targetId = player:getId(), target:getId()
	local percent = SORCERER.value(player, 1910, "damage")
	for index, entry in ipairs(golems) do
		local cid, kind = entry.cid, entry.kind
		local function rush()
			local caster, golem, victim = Player(playerId), Creature(cid), Creature(targetId)
			if not caster or not golem or not alive(victim) then
				return
			end
			local spot = freeTileNear(victim:getPosition())
			if spot and spot.z == golem:getPosition().z then
				golem:teleportTo(spot)
				spot:sendMagicEffect(SORCERER.summonKinds[kind].effect)
			end
			SORCERER.elementalHit(caster, victim, SORCERER.summonKinds[kind].element, percent, {source = golem})
		end
		if index == 1 then
			rush()
		else
			addEvent(rush, (index - 1) * SORCERER.onslaught.gapMs)
		end
	end
	SORCERER.setBuff(player, "onslaught", SORCERER.onslaught.durationMs)
	SORCERER.applyGolemBuffs(player)
	tell(player, "Your golems are empowered: their buffs are doubled for 6 seconds.")
	return true
end

A[1912] = function(player)
	local seconds = SORCERER.value(player, 1912, "duration")
	SORCERER.setBuff(player, "avatar", seconds * 1000)
	for _, entry in ipairs(SORCERER.summonsOf(player, "golem")) do
		local golem = Creature(entry.cid)
		if golem then
			golem:addHealth(golem:getMaxHealth())
		end
	end
	local position = player:getPosition()
	position:sendMagicEffect(CONST_ME_FIREAREA)
	position:sendMagicEffect(CONST_ME_ENERGYAREA)
	position:sendMagicEffect(CONST_ME_STONES)
	tell(player, string.format("You embody every element for %d seconds.", seconds))
	return true
end

-- ------------------------------------------------------------------
-- Czary: Stormweaver
-- ------------------------------------------------------------------

A[2001] = function(player, variant)
	local target = targetOf(variant)
	if not target then
		return false
	end
	local static = math.random(100) <= SORCERER.value(player, 2001, "chance") and 2 or 1
	SORCERER.lightningHit(player, target, SORCERER.value(player, 2001, "damage"),
		{from = player:getPosition(), static = static})
	return true
end

A[2002] = function(player)
	local rule = SORCERER.staticField
	local position = player:getPosition()
	SORCERER.setBuff(player, "staticField", rule.durationMs)
	local ps = SORCERER.of(player)
	local charges = ps.walk and ps.walk.charges or 0
	ps.walk = {charges = charges, distance = 0, last = {x = position.x, y = position.y, z = position.z},
		expires = now() + rule.durationMs + rule.keepMs}
	SORCERER.haste(player, SORCERER.subIds.staticField, SORCERER.value(player, 2002, "moveSpeed"), rule.durationMs)
	position:sendMagicEffect(CONST_ME_ENERGYHIT)
	tell(player, "Static builds up as you move.")
	return true
end

A[2003] = function(player, variant)
	return SORCERER.cast(player, 2003, variant, function(caster, var)
		local target = targetOf(var)
		if not target then
			return false
		end
		SORCERER.chain(caster, target, SORCERER.value(caster, 2003, "damage"), SORCERER.chainJumps(caster),
			{from = caster:getPosition()})
		return true
	end)
end

A[2004] = function(player)
	if not AURAS.isActive(player, "Thunderhead") and inProtectionZone(player) then
		return fail(player, "You cannot gather a storm cloud in a protection zone.")
	end
	return AURAS.toggle(player, "Thunderhead")
end

A[2005] = function(player)
	local amount = math.max(1, percentOf(player:getMaxHealth(), SORCERER.value(player, 2005, "barrier")))
	SORCERER.of(player).barriers.storm = {expires = now() + SORCERER.stormShield.durationMs, amount = amount}
	player:getPosition():sendMagicEffect(CONST_ME_ENERGYAREA)
	tell(player, string.format("A crackling barrier absorbs up to %d damage.", amount))
	return true
end

-- Ball Lightning: kula 6 kratek w przod przez 3 s, co 0.5 s razi wrogow obok; na koncu chmura czasowa.
A[2006] = function(player, variant)
	return SORCERER.cast(player, 2006, variant, function(caster)
		local playerId = caster:getId()
		local step = STEPS[caster:getDirection()] or STEPS[2]
		local start = caster:getPosition()
		local orb = {x = start.x, y = start.y, z = start.z}
		local rule = SORCERER.ballLightning
		local percent = SORCERER.value(caster, 2006, "damage")
		local function move(round)
			local c = Player(playerId)
			if not c then
				return
			end
			local nextPos = Position(orb.x + step[1], orb.y + step[2], orb.z)
			local tile = Tile(nextPos)
			local blocked = not tile or not tile:getGround() or tile:hasProperty(CONST_PROP_BLOCKSOLID)
			if not blocked then
				orb.x, orb.y = nextPos.x, nextPos.y
			end
			local here = Position(orb.x, orb.y, orb.z)
			here:sendMagicEffect(CONST_ME_PURPLEENERGY)
			for _, enemy in ipairs(PROFESSION_SPELLS.enemiesAround(c, here, rule.radius, rule.radius)) do
				SORCERER.lightningHit(c, enemy, percent, {effect = CONST_ME_ENERGYHIT})
			end
			if round < rule.steps and not blocked then
				addEvent(move, rule.stepMs, round + 1)
			else
				here:sendMagicEffect(CONST_ME_BIGCLOUDS)
				SORCERER.addExtraCloud(c, SORCERER.clouds.extraMs)
			end
		end
		move(1)
		return true
	end)
end

A[2007] = function(player, variant)
	return SORCERER.cast(player, 2007, variant, function(caster)
		local position = caster:getPosition()
		local radius = SORCERER.nova.radius
		local base = SORCERER.value(caster, 2007, "damage")
		local perStack = SORCERER.value(caster, 2007, "perStack")
		effectOn(square(position, radius), CONST_ME_ENERGYAREA)
		for _, enemy in ipairs(PROFESSION_SPELLS.enemiesAround(caster, position, radius, radius)) do
			local stacks = SORCERER.consumeStatic(enemy)
			SORCERER.strike(caster, enemy, "lightning", base * (1 + stacks * perStack / 100))
		end
		return true
	end)
end

A[2009] = function(player)
	local rule = SORCERER.thunderstorm
	SORCERER.setBuff(player, "thunderstorm", rule.durationMs)
	SORCERER.addExtraCloud(player, rule.durationMs)
	SORCERER.of(player).nextCloud = 0
	tell(player, "A thunderstorm rages above you.")
	return true
end

-- Tempest: wszystkie chmury w 3x3 na celowniku (jedna po drugiej), +2 Static.
A[2010] = function(player)
	local function hasClouds(caster)
		if SORCERER.cloudCount(caster) > 0 then
			return true
		end
		return fail(caster, "You have no storm clouds.")
	end
	return SORCERER.aim(player, 2010, function(caster, position)
		local playerId = caster:getId()
		local center = Position(position.x, position.y, position.z)
		local rule = SORCERER.tempest
		local percent = SORCERER.value(caster, 2010, "damage")
		local count = SORCERER.spendClouds(caster)
		for i = 1, count do
			addEvent(function()
				local c = Player(playerId)
				if not c then
					return
				end
				center:sendMagicEffect(CONST_ME_BIGCLOUDS)
				effectOn(square(center, rule.radius), CONST_ME_ENERGYAREA)
				for _, enemy in ipairs(PROFESSION_SPELLS.enemiesAround(c, center, rule.radius, rule.radius)) do
					SORCERER.lightningHit(c, enemy, percent, {static = rule.static})
				end
			end, (i - 1) * rule.gapMs)
		end
	end, hasClouds)
end

A[2012] = function(player)
	local seconds = SORCERER.value(player, 2012, "duration")
	SORCERER.setBuff(player, "incarnate", seconds * 1000)
	player:removeCondition(CONDITION_PARALYZE, CONDITIONID_COMBAT)
	player:getPosition():sendMagicEffect(CONST_ME_BIGCLOUDS)
	tell(player, string.format("You become the storm for %d seconds.", seconds))
	return true
end

-- ------------------------------------------------------------------
-- Czary: Infernalist (koszt w zyciu placony na koniec ladowania - przerwany cast nic nie bierze)
-- ------------------------------------------------------------------

local function bloodSpell(id, effect)
	return function(player, variant)
		if not SORCERER.canPay(player, SORCERER.lifeCost[id]) then
			return fail(player, SORCERER.notEnoughLife)
		end
		return SORCERER.cast(player, id, variant, function(caster, var)
			if not SORCERER.canPay(caster, SORCERER.lifeCost[id]) then
				return fail(caster, SORCERER.notEnoughLife)
			end
			return effect(caster, var)
		end)
	end
end

A[2101] = bloodSpell(2101, function(caster, var)
	local target = targetOf(var)
	if not target or not SORCERER.payLife(caster, SORCERER.lifeCost[2101]) then
		return false
	end
	SORCERER.fireball(caster, target)
	return true
end)

A[2102] = bloodSpell(2102, function(caster)
	if not SORCERER.payLife(caster, SORCERER.lifeCost[2102]) then
		return false
	end
	SORCERER.setBuff(caster, "ember", SORCERER.emberSkin.durationMs)
	caster:getPosition():sendMagicEffect(CONST_ME_FIREAREA)
	tell(caster, "Your skin smoulders with hellfire.")
	return true
end)

-- Flame Wall: sciana 5 kratek w poprzek kierunku od gracza do celownika, 6 s, ogien co sekunde.
function SORCERER.wallTiles(origin, position, halfWidth)
	local dx, dy = position.x - origin.x, position.y - origin.y
	local vertical = math.abs(dx) >= math.abs(dy) -- cel z boku -> sciana pionowa
	local tiles = {}
	for side = -halfWidth, halfWidth do
		if vertical then
			tiles[#tiles + 1] = Position(position.x, position.y + side, position.z)
		else
			tiles[#tiles + 1] = Position(position.x + side, position.y, position.z)
		end
	end
	return tiles
end

A[2103] = function(player)
	return SORCERER.aim(player, 2103, function(caster, position)
		local rule = SORCERER.flameWall
		local tiles = SORCERER.wallTiles(caster:getPosition(), position, rule.halfWidth)
		local keys = {}
		for _, pos in ipairs(tiles) do
			keys[tileKey(pos.x, pos.y, pos.z)] = true
		end
		local ps = SORCERER.of(caster)
		ps.serial = ps.serial + 1
		local serial = ps.serial
		ps.wall = {tiles = keys, expires = now() + rule.durationMs, serial = serial}
		local playerId = caster:getId()
		local center = Position(position.x, position.y, position.z)
		local percent = SORCERER.value(caster, 2103, "damage")
		local rounds = math.floor(rule.durationMs / rule.intervalMs)
		local function burn(round)
			local c = Player(playerId)
			local cps = state().players[playerId]
			if not c or not cps or not cps.wall or cps.wall.serial ~= serial then
				return
			end
			effectOn(tiles, CONST_ME_FIREAREA)
			for _, enemy in ipairs(SORCERER.enemiesOnTiles(c, center, rule.halfWidth, tiles)) do
				SORCERER.strike(c, enemy, "fire", percent)
			end
			if round < rounds then
				addEvent(burn, rule.intervalMs, round + 1)
			else
				cps.wall = nil
			end
		end
		burn(1)
	end)
end

A[2104] = bloodSpell(2104, function(caster)
	if inProtectionZone(caster) then
		return fail(caster, "You cannot summon here.")
	end
	if not SORCERER.payLife(caster, SORCERER.lifeCost[2104]) then
		return false
	end
	return SORCERER.summonImp(caster) ~= nil
end)

A[2105] = bloodSpell(2105, function(caster)
	if not SORCERER.payLife(caster, SORCERER.lifeCost[2105]) then
		return false
	end
	local amount = math.max(1, percentOf(caster:getMaxHealth(), SORCERER.value(caster, 2105, "shield")))
	SORCERER.of(caster).barriers.infernal = {expires = now() + SORCERER.infernalShield.durationMs, amount = amount}
	caster:getPosition():sendMagicEffect(CONST_ME_MAGIC_RED)
	tell(caster, string.format("Your blood hardens into a shield absorbing %d damage.", amount))
	return true
end)

-- Meteor: 1.2 s po rzuceniu 3x3 (pol ogien, pol fizyczne); z krateru wychodzi imp, jesli jest miejsce.
A[2106] = function(player)
	return SORCERER.aim(player, 2106, function(caster, position)
		local playerId = caster:getId()
		local center = Position(position.x, position.y, position.z)
		local rule = SORCERER.meteor
		Position(center.x - 3, center.y - 3, center.z):sendDistanceEffect(center, CONST_ANI_FIRE)
		addEvent(function()
			local c = Player(playerId)
			if not c then
				return
			end
			local percent = SORCERER.value(c, 2106, "damage") / 2
			effectOn(square(center, rule.radius), CONST_ME_FIREAREA)
			center:sendMagicEffect(CONST_ME_EXPLOSIONAREA)
			for _, enemy in ipairs(PROFESSION_SPELLS.enemiesAround(c, center, rule.radius, rule.radius)) do
				local id = enemy:getId()
				SORCERER.strike(c, enemy, "fire", percent)
				local again = Creature(id)
				if alive(again) then
					SORCERER.strike(c, again, "physical", percent)
				end
			end
			if not inProtectionZone(c) then
				SORCERER.summonImp(c, {position = center, onlyIfRoom = true, spell = 2106})
			end
		end, rule.delayMs)
	end)
end

A[2107] = function(player)
	if AURAS and AURAS.isActive(player, "Pact of Embers") then
		AURAS.disable(player, "Pact of Embers", "Your demonic pact breaks the pact of embers.")
	end
	local ps = SORCERER.of(player)
	if ps.pactOpen then
		SORCERER.settlePact(player)
	end
	ps.pactOpen = true
	ps.debt = 0
	SORCERER.setBuff(player, "pact", SORCERER.demonicPact.durationMs)
	player:getPosition():sendMagicEffect(CONST_ME_MORTAREA)
	tell(player, string.format("You sign a demonic pact: your spells cost no life for %d seconds - then the debt comes due.",
		SORCERER.demonicPact.durationMs / 1000))
	return true
end

A[2108] = function(player)
	return AURAS.toggle(player, "Pact of Embers")
end

-- Meteor Shower (dawniej Firestorm): celownik 10x10, 8 meteorow na losowe kratki, kazdy wybucha 3x3
-- ogniem. Wyglad i przebieg sa wspolne z czarem testowym: lib/core/meteor_shower.lua.
A[2109] = function(player)
	return SORCERER.aim(player, 2109, function(caster, position)
		METEOR_SHOWER.fire(caster, position, function(c, enemy)
			-- CONST_ME_NONE: wybuch 2290 jest juz efektem trafienia
			SORCERER.strike(c, enemy, "fire", SORCERER.value(c, 2109, "damage"), {effect = CONST_ME_NONE})
		end)
	end, function(caster)
		if inProtectionZone(caster) then
			return fail(caster, "You cannot cast this here.")
		end
		return true
	end)
end

A[2110] = bloodSpell(2110, function(caster)
	if inProtectionZone(caster) then
		return fail(caster, "You cannot summon here.")
	end
	if not SORCERER.payLife(caster, SORCERER.lifeCost[2110]) then
		return false
	end
	for _, entry in ipairs(SORCERER.summonsOf(caster, "demon")) do
		SORCERER.removeSummon(entry)
	end
	-- Kratka wybrana od razu: efekt gra na niej przed demonem.
	local portal = SORCERER.demonPortal
	local position = caster:getPosition()
	if caster.getClosestFreePosition then
		local free = caster:getClosestFreePosition(position, true)
		if free and free.x ~= 0 then
			position = Position(free.x, free.y, free.z)
		end
	end
	Position(position.x + portal.effectAnchor, position.y + portal.effectAnchor, position.z):sendMagicEffect(portal.effect)
	local casterId = caster:getId()
	addEvent(function()
		local owner = Player(casterId)
		if not owner or owner:getHealth() <= 0 then
			return
		end
		local monster = SORCERER.summon(owner, "demon", SORCERER.value(owner, 2110, "life"),
			{expires = now() + portal.durationMs, position = position})
		if monster then
			tell(owner, "A demon answers your call for 30 seconds. Your spells cost 30% less life while it stands.")
		end
	end, portal.delayMs)
	return true
end)

A[2112] = bloodSpell(2112, function(caster)
	if not SORCERER.payLife(caster, SORCERER.lifeCost[2112]) then
		return false
	end
	local seconds = SORCERER.value(caster, 2112, "duration")
	SORCERER.setBuff(caster, "archfiend", seconds * 1000)
	SORCERER.of(caster).nextImp = 0
	caster:getPosition():sendMagicEffect(CONST_ME_MORTAREA)
	tell(caster, string.format("You become an archfiend for %d seconds: your spells feed you.", seconds))
	return true
end)

-- ------------------------------------------------------------------
-- Aury (wspolny system AURAS; rejestracja tu, bo /reload nie wczytuje skryptow czarow)
-- ------------------------------------------------------------------

if AURAS and AURAS.register then
	AURAS.register({
		name = "Elemental Ward", tick = 1000, mana = 0,
		runeEffect = 23, -- "Orrery" (lib/core/runeeffects.lua), prosba usera 24.11.2026
		messageOn = "An elemental ward surrounds you: your reactions heal you.",
		messageOff = "Your elemental ward fades.",
		onStart = function(player)
			PROFESSION_SPELLS.reserveMana(player, 1902, SORCERER.reserve[1902])
			player:getPosition():sendMagicEffect(CONST_ME_MAGIC_BLUE)
		end,
		onStop = function(player)
			PROFESSION_SPELLS.releaseMana(player, 1902)
		end,
		onTick = function()
			return true
		end,
	})
	AURAS.register({
		name = "Thunderhead", tick = 1000, mana = 0,
		pauseInProtectionZone = false, -- onTick musi dzialac takze w PZ: to on gasi tam aure
		runeEffect = SORCERER.clouds.runeEffect,
		messageOn = "A storm cloud gathers above you.",
		messageOff = "Your storm cloud disperses.",
		onStart = function(player)
			-- AURAS.toggle wlacza aure przed onStart; w strefie ochronnej zgasi ja pierwszy tick
			PROFESSION_SPELLS.reserveMana(player, 2004, SORCERER.reserve[2004])
			local ps = SORCERER.of(player)
			ps.spentClouds = {}
			player:getPosition():sendMagicEffect(CONST_ME_BIGCLOUDS)
			SORCERER.wake(player)
		end,
		onStop = function(player)
			PROFESSION_SPELLS.releaseMana(player, 2004)
		end,
		onTick = function(player)
			-- w strefie ochronnej aura gasnie sama (prosba usera 24.11.2026); sprawdzane co tick (1 s)
			if inProtectionZone(player) then
				AURAS.disable(player, "Thunderhead", "Your storm cloud disperses in the protection zone.")
				return false
			end
			SORCERER.wake(player)
			return true
		end,
	})
	AURAS.register({
		name = "Pact of Embers", tick = 1000, mana = 0, particle = "fire_aura",
		runeEffect = 53, -- "Ring of Fire", prosba usera 24.11.2026
		messageOn = "You seal a pact with the embers.",
		messageOff = "The pact of embers is broken.",
		onStart = function(player)
			-- jeden pakt naraz: Demonic Pact konczy sie od razu (z dlugiem)
			SORCERER.settlePact(player)
			SORCERER.reserveLife(player, 2108, SORCERER.reserve[2108])
		end,
		onStop = function(player)
			SORCERER.releaseLife(player, 2108)
		end,
		onTick = function(player)
			return SORCERER.embersTick(player)
		end,
	})
end

-- ------------------------------------------------------------------
-- Wejscie ze skryptow czarow, pasywy, porzadki
-- ------------------------------------------------------------------

function SORCERER.onCast(id, creature, variant)
	local player = creature and creature:getPlayer()
	local action = SORCERER.actions[id]
	if not player or not action then
		return false
	end
	local ok, result = pcall(action, player, variant)
	if not ok then
		print("[SORCERER] " .. tostring(SORCERER.spells[id]) .. ": " .. tostring(result))
		return false
	end
	return result == true
end

-- Po logowaniu i zmianie punktow: Hellblood (maks. zycie), golemy czarow bez punktow znikaja.
function SORCERER.refresh(player)
	local life = SORCERER.passive(player, 2111, "life")
	if life > 0 then
		PROFESSION_SPELLS.setPassive(player, SORCERER.subIds.hellblood, {[CONDITION_PARAM_STAT_MAXHITPOINTSPERCENT] = 100 + math.floor(life)})
	else
		PROFESSION_SPELLS.clearPassive(player, SORCERER.subIds.hellblood)
	end
	if peek(player) then
		for _, entry in ipairs(SORCERER.summonsOf(player)) do
			if not entry.extra and SORCERER.points(player, entry.spell) < 1 then
				SORCERER.removeSummon(entry)
			end
		end
		SORCERER.applyGolemBuffs(player)
	end
end

function SORCERER.forget(playerId)
	local ps = state().players[playerId]
	if not ps then
		return
	end
	state().players[playerId] = nil
	if ps.pulseEvent then
		stopEvent(ps.pulseEvent)
	end
	for _, entry in ipairs(ps.summons) do
		local creature = Creature(entry.cid)
		if creature then
			creature:remove()
		end
	end
end

function SORCERER.forgetTarget(targetId)
	state().resonance[targetId] = nil
	state().fulgurite[targetId] = nil
	state().static[targetId] = nil
end

PROFESSION_SPELLS.register({
	key = SORCERER.key,
	vocations = SORCERER.vocations,
	refresh = SORCERER.refresh,
	onTakeDamage = SORCERER.onTakeDamage,
	onKill = function(player, target)
		if target then
			SORCERER.forgetTarget(target:getId())
		end
	end,
	forget = SORCERER.forget,
})
