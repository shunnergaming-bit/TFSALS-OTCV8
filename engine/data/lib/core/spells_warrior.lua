-- Czary Warriora (notes/28-czary-warrior.md, tabela "Stan wdrozenia"):
--
--   Titan:      odrzut po prostej z Masa, Zderzenia (Impact) ze sciana, glazem albo innym wrogiem
--               (Kregle), glazy z Boulder Toss, aura Mountain Stance.
--   Warbringer: okrzyki z Exert (wzmocnione kolejne ciosy bronia), jadeitowy pancerz (Jade) pekajacy
--               w odlamki, jadeitowe totemy (prowokuja, nie bija), echo, aura Battle Hymn.
--   Warlord:    sztandary (War/Iron/Dread zyja w lib/core/banners.lua - spellid 210/211/213), szyk
--               (Formation) i rozkazy dla oddzialu, Grand Standard.
--
-- Wczytuje go PROFESSION_SPELLS.loadModules; rejestruje sie w PROFESSION_SPELLS (pasywy w refresh,
-- Exert/echo/Wrath w onDealDamage, Jade/Titanic Hide/Shield Wall/cisza w onTakeDamage). Skrypty
-- czarow: data/spells/scripts/warrior/*.lua (cienkie - cala logika tutaj), wpisy w spells.xml:
-- data/spells/blocks/warrior.xml. Wszystkie liczby: WARRIOR.values (pary base/perPoint z rozpiski)
-- i WARRIOR.costs (mana/CD/cast - te same co w bloku spells.xml, pilnuje test).
--
-- Stan zyje w pamieci procesu (jak AURAS): po wylogowaniu, smierci i restarcie przepada.
-- Test: cd ~/tfs1098/server && lua5.4 tests/warrior_spells.lua. Silnik: LuaJIT (Lua 5.1).

-- /reload global wykonuje ten plik ponownie - stan graczy musi przezyc podmiane tabeli.
local previous = rawget(_G, "WARRIOR")

WARRIOR = {
	key = "warrior",
	-- Warrior i podklasy (vocations.xml): Titan 13, Warbringer 14, Warlord 15.
	vocations = {[2] = true, [13] = true, [14] = true, [15] = true},

	-- id czaru w drzewku -> nazwa w SPELL_TREE.trees i w spells.xml (spellid = 10000 + id).
	spells = {
		[401] = "Heavy Slam", [402] = "Titanic Hide", [403] = "Repelling Stomp", [404] = "Boulder Toss",
		[405] = "Bedrock", [406] = "Wrecking Blow", [407] = "Upheaval", [408] = "Mountain Stance",
		[409] = "Giant's Grip", [410] = "Avalanche", [411] = "Weight of the World", [412] = "Wrath of the Titan",
		[501] = "War Cry", [502] = "Jade Totem", [503] = "Deafening Shout", [504] = "Bellow",
		[505] = "Totem Ward", [506] = "Defiant Roar", [507] = "Earthbound Totem", [508] = "Battle Hymn",
		[509] = "Shattering Cry", [510] = "Warbringer's Call", [511] = "Booming Voice", [512] = "Herald of War",
		[601] = "Command Strike", [602] = "War Banner", [603] = "Shield Wall", [604] = "Flank Attack",
		[605] = "Iron Banner", [606] = "Battle Orders", [607] = "Phalanx", [608] = "Dread Banner",
		[609] = "Tactical Retreat", [610] = "Warlord's Charge", [611] = "Standard Bearer", [612] = "Supreme Commander",
	},
	-- Pasywy nie maja wpisu w spells.xml - dzialaja od 1 punktu (refresh i liczenie na zadanie).
	passives = {[405] = true, [411] = true, [505] = true, [511] = true, [611] = true},
	-- Sztandary: caly czar w banners.lua (wpisy 210/211/213 w spells.xml poza blokiem Warriora).
	banners = {[602] = "war", [605] = "iron", [608] = "dread"},

	-- Skalowanie z punktow: wartosc = base + perPoint * punkty (pary {base, perPoint} z rozpiski).
	values = {
		[401] = {damage = {120, 5}, impact = {40, 4}},          -- Heavy Slam
		[402] = {life = {10, 1}},                               -- Titanic Hide
		[403] = {damage = {70, 3}, impact = {30, 3}},           -- Repelling Stomp
		[404] = {damage = {105, 5}, shatter = {50, 5}},         -- Boulder Toss
		[405] = {life = {0, 2}, heal = {0, 0.3}},               -- Bedrock (pasyw)
		[406] = {damage = {145, 5}, bowl = {40, 4}},            -- Wrecking Blow
		[407] = {damage = {120, 5}, impact = {50, 5}},          -- Upheaval
		[408] = {impact = {30, 3}},                             -- Mountain Stance (aura)
		[409] = {impact = {110, 5}, landing = {50, 5}},         -- Giant's Grip
		[410] = {damage = {85, 5}, impact = {60, 6}},           -- Avalanche
		[411] = {impact = {0, 5}},                              -- Weight of the World (pasyw)
		[412] = {duration = {10, 1}, impact = {20, 2}},         -- Wrath of the Titan

		[501] = {damage = {55, 5}, exert = {20, 2}},            -- War Cry
		[502] = {life = {20, 2}},                               -- Jade Totem
		[503] = {silence = {2, 0.2}},                           -- Deafening Shout
		[504] = {wave = {40, 4}},                               -- Bellow
		[505] = {life = {0, 10}},                               -- Totem Ward (pasyw)
		[506] = {duration = {6, 0.5}, shards = {10, 1}},        -- Defiant Roar
		[507] = {shatter = {60, 6}},                            -- Earthbound Totem
		[508] = {interval = {5, -0.2}},                         -- Battle Hymn (aura)
		[509] = {shard = {30, 3}},                              -- Shattering Cry
		[510] = {echo = {50, 5}},                               -- Warbringer's Call
		[511] = {cooldown = {0, 3}},                            -- Booming Voice (pasyw)
		[512] = {damage = {100, 10}, duration = {10, 1}},       -- Herald of War

		[601] = {damage = {110, 5}, soldier = {5, 0.5}},        -- Command Strike
		[603] = {armour = {5, 0.5}},                            -- Shield Wall
		[604] = {damage = {105, 5}, pincer = {30, 3}},          -- Flank Attack
		[606] = {duration = {6, 0.5}, strength = {50, 5}},      -- Battle Orders
		[607] = {thrust = {60, 6}},                             -- Phalanx
		[609] = {speed = {20, 2}, counter = {30, 3}},           -- Tactical Retreat
		[610] = {damage = {100, 10}, time = {5, 0.5}},          -- Warlord's Charge
		[611] = {duration = {0, 1}, mana = {0, 3}},             -- Standard Bearer (pasyw)
		[612] = {duration = {10, 1}},                           -- Supreme Commander
	},

	-- Koszty jak w bloku spells.xml (test porownuje). aim = zasieg celownika w kratkach (mana="0"
	-- i cooldown="1000" w spells.xml: koszt i prawdziwy cooldown schodza dopiero przy skutku, jak
	-- przy sztandarach), aimSize = srednica pierscienia celownika, cast = czas rzucania (ms),
	-- reserve = % many rezerwowany przez aure, order = rozkaz (w Grand Standard za darmo).
	costs = {
		[401] = {mana = 10, cooldown = 2000},
		[402] = {mana = 20, cooldown = 30000},
		[403] = {mana = 15, cooldown = 6000},
		[404] = {mana = 25, cooldown = 6000, cast = 600, aim = 6, aimSize = 3},
		[406] = {mana = 30, cooldown = 8000, cast = 800},
		[407] = {mana = 35, cooldown = 8000, cast = 500},
		[408] = {mana = 0, cooldown = 3000, reserve = 20},
		[409] = {mana = 35, cooldown = 10000, aim = 5, aimSize = 1},
		[410] = {mana = 50, cooldown = 12000, cast = 800},
		[412] = {mana = 80, cooldown = 120000},
		[501] = {mana = 15, cooldown = 6000},
		[502] = {mana = 20, cooldown = 8000, aim = 5, aimSize = 7},
		[503] = {mana = 20, cooldown = 15000},
		[504] = {mana = 20, cooldown = 8000},
		[506] = {mana = 25, cooldown = 20000},
		[507] = {mana = 35, cooldown = 15000, cast = 600, aim = 5, aimSize = 7},
		[508] = {mana = 0, cooldown = 3000, reserve = 20},
		[509] = {mana = 30, cooldown = 10000},
		[510] = {mana = 40, cooldown = 15000},
		[512] = {mana = 80, cooldown = 120000},
		[601] = {mana = 10, cooldown = 2000},
		[603] = {mana = 25, cooldown = 20000, order = true},
		[604] = {mana = 12, cooldown = 3000},
		[606] = {mana = 30, cooldown = 30000, order = true},
		[607] = {mana = 35, cooldown = 8000, cast = 500},
		[609] = {mana = 25, cooldown = 25000, order = true},
		[610] = {mana = 50, cooldown = 20000, aim = 6, aimSize = 1, order = true},
		[612] = {mana = 80, cooldown = 120000, aim = 6, aimSize = 11},
	},
	aimCooldown = 1000, -- cooldown z spells.xml dla czarow z celownikiem (prawdziwy schodzi przy skutku)

	-- Titan: odrzut i Zderzenia
	knock = {
		stepMs = 80,       -- krok lotu (teleportTo z animacja kroku)
		maxTiles = 6,      -- najdluzszy odrzut razem z Masa
		unusedBonus = 25,  -- % wiecej obrazen Zderzenia za kazda niewykorzystana kratke
		chainShare = 50,   -- % obrazen Zderzenia dla stwora, w ktorego wbito wroga (Kregle)
		chainLinks = 3,    -- ogniwa Kregli (Wrath of the Titan: wrathLinks)
		wrathLinks = 8,
		slam = 2, stomp = 1, toss = 1, wreck = 4, upheaval = 2, stance = 1, hide = 1, wrath = 1,
		rollTiles = 6,     -- Avalanche: droga glazu
		gripRange = 5,     -- Giant's Grip: rzut do 5 kratek, ciezki o 2 krocej
		gripHeavy = 2,
		hideCooldownMs = 3000, -- Titanic Hide: ten sam wrog najwyzej raz na 3 s
		impactHealCooldownMs = 1000, -- Bedrock: leczenie z Zderzenia raz na sekunde
	},
	massPoints = {hide = 1, bedrock = 1, world = 1, stance = 2, wrath = 2}, -- Masa z czarow Titana
	titanicHideMs = 12000,
	stanceSlow = 25,  -- % wolniejszy ruch w Mountain Stance
	boulder = {kind = "titan_boulder", durationMs = 6000, lifePercent = 50, limit = 3, look = 1286},

	-- Warbringer: Jade, Exert, totemy
	jade = {
		max = 5, hymnBonus = 2, armourPerStack = 5,
		decayDelayMs = 6000, decayIntervalMs = 2000,
		crackPercent = 5, crackCooldownMs = 1000,
		shards = 2, shardPercent = 30, shardRange = 3,
		totemBreak = 2, boomingMax = 3,
	},
	exert = {durationMs = 8000, roarMaxExtra = 6, hymnMax = 3, echoDelayMs = 500, waveLength = 3, heraldEcho = 50},
	cryRadius = {[501] = 2, [503] = 3, [504] = 2, [506] = 2, [509] = 4, [510] = 2, [512] = 4},
	heraldEchoes = {1000, 2000}, -- Herald of War: echo okrzyku po 1 s i 2 s za polowe
	totems = {
		group = "warbringer", provokeRadius = 3, crustMs = 2000,
		jade = {kind = "warbringer_jade", durationMs = 20000, look = 1467},
		earthbound = {kind = "warbringer_earthbound", durationMs = 15000, lifePercent = 40, look = 3705},
	},

	-- Warlord: szyk, rozkazy, Grand Standard
	formation = {max = 4, range = 2},
	unitRange = 6,
	shieldWallMs = 8000,
	retreat = {durationMs = 4000, counterWindowMs = 4000},
	chargeSpeed = {percent = 30, durationMs = 3000},
	pincerRange = 2,
	phalanxRange = 2,
	grand = {radius = 5, item = 60234, color = "#ffd36a", tick = 1000},

	-- Armor: kopia ARMOR_REDUCTION_MAX z server/src/const.h (jak MARAUDER.armourReductionMax).
	armourReductionMax = 80,

	-- podtypy warunkow (CONDITION_PARAM_SUBID) wg PROFESSION_SPELLS.subIdBase
	subIds = {titanicHide = 10402, bedrock = 10405, retreat = 10609, charge = 10610},
}

WARRIOR.state = type(previous) == "table" and previous.state or {}
do
	local s = WARRIOR.state
	for _, key in ipairs({"buff", "jade", "exert", "roar", "herald", "hymn", "slow", "bedrock", "shoved",
			"deaf", "crust", "totemOwner", "order", "shieldWall", "carry", "counter", "grand"}) do
		s[key] = s[key] or {}
	end
end

local function now()
	return os.mtime()
end

local function state()
	return WARRIOR.state
end

local function tell(player, text)
	player:sendTextMessage(MESSAGE_STATUS_SMALL, text)
end

-- Liczba do tekstu: calkowita bez przecinka, reszta z jednym miejscem (string.format %d w Lua 5.4
-- nie przyjmuje 27.5).
local function num(value)
	if value == math.floor(value) then
		return string.format("%d", value)
	end
	return string.format("%.1f", value)
end

local function sign(value)
	if value > 0 then
		return 1
	elseif value < 0 then
		return -1
	end
	return 0
end

local function distance(a, b)
	return math.max(math.abs(a.x - b.x), math.abs(a.y - b.y))
end

local function samePosition(a, b)
	return a.x == b.x and a.y == b.y and a.z == b.z
end

local function alive(creature)
	return creature ~= nil and not creature:isRemoved() and creature:getHealth() > 0
end

-- Kierunki silnika -> wektor (dx, dy).
local DIRECTIONS = {
	[DIRECTION_NORTH or 0] = {0, -1}, [DIRECTION_EAST or 1] = {1, 0}, [DIRECTION_SOUTH or 2] = {0, 1},
	[DIRECTION_WEST or 3] = {-1, 0}, [DIRECTION_SOUTHWEST or 4] = {-1, 1}, [DIRECTION_SOUTHEAST or 5] = {1, 1},
	[DIRECTION_NORTHWEST or 6] = {-1, -1}, [DIRECTION_NORTHEAST or 7] = {1, -1},
}

-- ------------------------------------------------------------------
-- Punkty, liczby, koszty
-- ------------------------------------------------------------------

function WARRIOR.isWarrior(creature)
	local player = creature and creature.getPlayer and creature:getPlayer()
	local vocation = player and player:getVocation()
	return vocation ~= nil and WARRIOR.vocations[vocation:getId()] == true
end

function WARRIOR.knows(player, id)
	return PROFESSION_SPELLS.points(player, id) >= 1
end

-- Punkty czaru 1..10 dla czarow aktywnych (bez punktu czar sie nie rzuci, wiec liczy sie jak 1),
-- 0..10 dla pasywow (0 = nie dziala).
function WARRIOR.points(player, id)
	local points = math.min(SPELL_TREE and SPELL_TREE.maxPoints or 10, PROFESSION_SPELLS.points(player, id))
	if WARRIOR.passives[id] then
		return math.max(0, points)
	end
	return math.max(1, points)
end

function WARRIOR.value(player, id, key)
	local points = WARRIOR.points(player, id)
	if points <= 0 then
		return 0
	end
	local pair = WARRIOR.values[id][key]
	return pair[1] + pair[2] * points
end

-- Przedzial obrazen: % obrazen broni (bron i Strength, spell_damage.lua). Wartosci ujemne.
function WARRIOR.damage(player, percent)
	local minimum, maximum = SPELL_DAMAGE.values(player, "strength", "physical")
	return math.floor(minimum * percent / 100), math.floor(maximum * percent / 100)
end

-- Trafienie fizyczne za percent % obrazen broni. blockArmor = cios bronia (armor celu dziala).
function WARRIOR.hit(player, target, percent, effect, blockArmor)
	if not target or not percent or percent <= 0 then
		return false
	end
	local minimum, maximum = WARRIOR.damage(player, percent)
	if minimum == 0 and maximum == 0 then
		return false
	end
	doTargetCombat(player:getId(), target, COMBAT_PHYSICALDAMAGE, minimum, maximum, effect or CONST_ME_NONE,
		ORIGIN_SPELL, blockArmor == true)
	return true
end

-- Trafienie za stala wartosc (echo, fala dzwieku) - bez armoru celu, bo to powtorka juz policzonego ciosu.
function WARRIOR.hitAmount(player, target, amount, effect)
	amount = math.floor(amount)
	if not target or amount <= 0 then
		return false
	end
	doTargetCombat(player:getId(), target, COMBAT_PHYSICALDAMAGE, -amount, -amount, effect or CONST_ME_NONE, ORIGIN_SPELL)
	return true
end

function WARRIOR.spellId(id)
	return PROFESSION_SPELLS.spellIdOf(id)
end

function WARRIOR.cooldown(player, id, ms)
	local condition = Condition(CONDITION_SPELLCOOLDOWN, CONDITIONID_DEFAULT)
	condition:setParameter(CONDITION_PARAM_SUBID, WARRIOR.spellId(id))
	condition:setParameter(CONDITION_PARAM_TICKS, ms)
	player:addCondition(condition)
end

-- Rozkaz w strefie Grand Standard nic nie kosztuje (Supreme Commander).
function WARRIOR.manaCost(player, id)
	local cost = WARRIOR.costs[id]
	if cost.order and WARRIOR.inGrandStandard(player) then
		return 0
	end
	return cost.mana
end

function WARRIOR.hasMana(player, id)
	if player:getMana() < WARRIOR.manaCost(player, id) then
		player:sendCancelMessage("You do not have enough mana.")
		player:getPosition():sendMagicEffect(CONST_ME_POFF)
		return false
	end
	return true
end

-- Koszt czaru z celownikiem: mana i prawdziwy cooldown dopiero przy skutku.
function WARRIOR.pay(player, id)
	local mana = WARRIOR.manaCost(player, id)
	if mana > 0 then
		player:addMana(-mana)
		player:addManaSpent(mana)
	end
	WARRIOR.cooldown(player, id, WARRIOR.costs[id].cooldown)
end

-- Rozkaz rzucony slowami (mana schodzi w silniku): w Grand Standard oddajemy ja zaraz potem -
-- silnik zdejmuje koszt dopiero po onCastSpell, wiec zwrot musi przyjsc po nim.
function WARRIOR.refundOrder(playerId, mana)
	local player = Player(playerId)
	if player and mana > 0 then
		player:addMana(mana)
	end
end

-- Booming Voice: krotszy cooldown okrzyku. Silnik naklada cooldown z spells.xml po onCastSpell,
-- wiec podmieniamy go chwile pozniej.
function WARRIOR.cryCooldownMs(player, id)
	local base = WARRIOR.costs[id].cooldown
	if not WARRIOR.knows(player, 511) then
		return base
	end
	return math.floor(base * (100 - WARRIOR.value(player, 511, "cooldown")) / 100)
end

function WARRIOR.replaceCooldown(playerId, id, ms)
	local player = Player(playerId)
	if not player then
		return
	end
	player:removeCondition(CONDITION_SPELLCOOLDOWN, CONDITIONID_DEFAULT, WARRIOR.spellId(id))
	if ms > 0 then
		WARRIOR.cooldown(player, id, ms)
	end
end

-- Czar z celownikiem: koszt i cooldown schodza przy skutku, anulowany celownik nic nie kosztuje.
-- callback(caster, position) zwraca false, gdy nic sie nie stalo (bez kosztu).
function WARRIOR.aim(player, id, callback)
	local cost = WARRIOR.costs[id]
	local name = WARRIOR.spells[id]
	if not GROUND_FX or not WARRIOR.hasMana(player, id) then
		return false
	end
	GROUND_FX.requestAim(player, name, cost.aimSize or 1, function(caster, position)
		local origin = caster:getPosition()
		if distance(origin, position) > cost.aim then
			caster:sendCancelMessage("That spot is too far away.")
			return
		end
		local tile = caster:getTile()
		if tile and tile:hasFlag(TILESTATE_PROTECTIONZONE) then
			caster:sendCancelMessage("You cannot do this in a protection zone.")
			return
		end
		local function finish(c)
			if not WARRIOR.hasMana(c, id) or callback(c, position) == false then
				return false
			end
			WARRIOR.pay(c, id)
			return true
		end
		if cost.cast and CASTING then
			CASTING.start(caster, {spell = name, time = cost.cast}, nil, finish)
		else
			finish(caster)
		end
	end)
	return true
end

-- Czar z czasem rzucania (koszt z spells.xml, CASTING oddaje go przy przerwaniu).
function WARRIOR.timed(player, id, variant, callback)
	if not CASTING then
		return callback(player, variant)
	end
	return CASTING.start(player, {spell = WARRIOR.spells[id], time = WARRIOR.costs[id].cast}, variant, callback)
end

function WARRIOR.facing(player)
	local vector = DIRECTIONS[player:getDirection()] or {0, 1}
	return vector[1], vector[2]
end

-- Kierunek od a do b (-1/0/1); ta sama kratka = kierunek patrzenia gracza.
function WARRIOR.direction(player, from, to)
	local dx, dy = sign(to.x - from.x), sign(to.y - from.y)
	if dx == 0 and dy == 0 then
		return WARRIOR.facing(player)
	end
	return dx, dy
end

-- ------------------------------------------------------------------
-- Buffy i aury
-- ------------------------------------------------------------------

function WARRIOR.buffActive(player, id)
	local buffs = state().buff[player:getId()]
	local expires = buffs and buffs[id]
	if not expires then
		return false
	end
	if expires < now() then
		buffs[id] = nil
		return false
	end
	return true
end

function WARRIOR.setBuff(player, id, durationMs)
	local pid = player:getId()
	state().buff[pid] = state().buff[pid] or {}
	state().buff[pid][id] = now() + durationMs
end

function WARRIOR.auraActive(player, name)
	return AURAS ~= nil and AURAS.isActive ~= nil and AURAS.isActive(player, name)
end

-- ------------------------------------------------------------------
-- Titan: Masa, odrzut, Zderzenia, Kregle, glazy
-- ------------------------------------------------------------------

-- Masa: kazdy punkt = +1 kratka kazdego odrzutu.
function WARRIOR.mass(player)
	local points = WARRIOR.massPoints
	local mass = 0
	if WARRIOR.buffActive(player, 402) then
		mass = mass + points.hide
	end
	if WARRIOR.knows(player, 405) then
		mass = mass + points.bedrock
	end
	if WARRIOR.knows(player, 411) then
		mass = mass + points.world
	end
	if WARRIOR.auraActive(player, "Mountain Stance") then
		mass = mass + points.stance
	end
	if WARRIOR.buffActive(player, 412) then
		mass = mass + points.wrath
	end
	return mass
end

-- % wiecej obrazen Zderzen: Weight of the World + Wrath of the Titan.
function WARRIOR.impactBonus(player)
	local bonus = 0
	if WARRIOR.knows(player, 411) then
		bonus = bonus + WARRIOR.value(player, 411, "impact")
	end
	if WARRIOR.buffActive(player, 412) then
		bonus = bonus + WARRIOR.value(player, 412, "impact")
	end
	return bonus
end

-- Odrzucac mozna tylko potwory-wrogow (bez przywolan graczy, NPC i graczy - PvP bez odrzutu).
function WARRIOR.canFly(player, creature)
	return creature ~= nil and creature ~= "wall" and creature.isMonster ~= nil and creature:isMonster()
		and alive(creature) and PROFESSION_SPELLS.isEnemy(player, creature, false)
end

function WARRIOR.isBoulder(creature)
	if not creature or creature == "wall" or not TOTEMS then
		return false, nil
	end
	local entry = TOTEMS.entryOf(creature)
	return entry ~= nil and entry.kind == WARRIOR.boulder.kind, entry
end

-- Ile kratek naprawde poleci stwor: lekki (pushable) caly dystans, ciezki o 1 mniej, boss wcale
-- (od razu Zderzenie), chyba ze Titan ma Weight of the World - wtedy boss leci 1 kratke.
-- Zwraca (kratki, czy_od_razu_zderzenie).
function WARRIOR.weight(player, creature, intended)
	local mtype = creature.getType and creature:getType()
	if mtype and mtype:isBoss() then
		if WARRIOR.knows(player, 411) then
			return math.min(1, intended), false
		end
		return 0, true
	end
	if mtype and not mtype:isPushable() then
		return intended - 1, false
	end
	return intended, false
end

-- Co blokuje lot na kratke: nil = wolna, "wall" = sciana, przeszkoda, PZ, schody, teleport;
-- inaczej stwor, ktory tam stoi.
function WARRIOR.obstacle(creature, position)
	local tile = Tile(position)
	if not tile or not tile:getGround() then
		return "wall"
	end
	if tile:hasFlag(TILESTATE_PROTECTIONZONE) or tile:hasFlag(TILESTATE_FLOORCHANGE) or tile:hasFlag(TILESTATE_TELEPORT) then
		return "wall"
	end
	if tile:hasProperty(CONST_PROP_BLOCKSOLID) then
		return "wall"
	end
	local other = tile:getTopCreature()
	if other then
		return other
	end
	if tile:queryAdd(creature, FLAG_IGNOREFIELDDAMAGE) ~= RETURNVALUE_NOERROR then
		return "wall"
	end
	return nil
end

-- Bedrock: kazde Zderzenie leczy Titana (najwyzej raz na sekunde).
function WARRIOR.bedrockHeal(player)
	if not WARRIOR.knows(player, 405) then
		return false
	end
	local pid, t = player:getId(), now()
	if (state().bedrock[pid] or 0) > t then
		return false
	end
	state().bedrock[pid] = t + WARRIOR.knock.impactHealCooldownMs
	local amount = math.max(1, math.floor(player:getMaxHealth() * WARRIOR.value(player, 405, "heal") / 100))
	player:addHealth(amount)
	return true
end

-- % obrazen broni Zderzenia: bazowy z czaru, +25% za kazda niewykorzystana kratke, premie Titana.
function WARRIOR.impactPercent(player, base, unused)
	return base * (1 + WARRIOR.knock.unusedBonus * (unused or 0) / 100) * (1 + WARRIOR.impactBonus(player) / 100)
end

function WARRIOR.impact(player, target, base, unused)
	if not base or base <= 0 or not alive(target) then
		return 0
	end
	local percent = WARRIOR.impactPercent(player, base, unused)
	WARRIOR.hit(player, target, percent, CONST_ME_GROUNDSHAKER)
	WARRIOR.bedrockHeal(player)
	return percent
end

function WARRIOR.shatterBoulder(player, boulder)
	local isBoulder, entry = WARRIOR.isBoulder(boulder)
	if not isBoulder then
		return false
	end
	local owner = Player(entry.owner) or player
	local position = boulder:getPosition()
	TOTEMS.remove(entry, "shattered")
	position:sendMagicEffect(CONST_ME_STONES)
	local percent = WARRIOR.value(owner, 404, "shatter")
	for _, enemy in ipairs(PROFESSION_SPELLS.enemiesAround(owner, position, 1, 1)) do
		WARRIOR.hit(owner, enemy, percent, CONST_ME_STONES)
	end
	return true
end

-- Wrecking Blow: stwor na drodze dostaje cios i odskakuje 1 kratke w bok; true = droga wolna.
function WARRIOR.plow(player, creature, dx, dy, percent)
	local position = creature:getPosition()
	local cid = creature:getId()
	WARRIOR.hit(player, creature, percent, CONST_ME_HITAREA)
	creature = Creature(cid)
	if not alive(creature) then
		return true
	end
	for _, side in ipairs({{-dy, dx}, {dy, -dx}}) do
		local to = Position(position.x + side[1], position.y + side[2], position.z)
		if WARRIOR.obstacle(creature, to) == nil then
			creature:teleportTo(to, true)
			return true
		end
	end
	return false
end

-- Lot zakonczony na przeszkodzie: Zderzenie (+25% za kratke, ktorej zabraklo), glaz peka,
-- a wrog, w ktorego wbito lecacego, dostaje polowe i sam leci dalej (Kregle).
function WARRIOR.collide(player, target, obstacle, flight)
	local percent = WARRIOR.impact(player, target, flight.impact, flight.left)
	if obstacle == "wall" then
		return percent
	end
	if WARRIOR.isBoulder(obstacle) then
		WARRIOR.shatterBoulder(player, obstacle)
		return percent
	end
	if percent <= 0 or not WARRIOR.canFly(player, obstacle) then
		return percent
	end
	local wrath = WARRIOR.buffActive(player, 412)
	local link = (flight.opts.link or 0) + 1
	if link > (wrath and WARRIOR.knock.wrathLinks or WARRIOR.knock.chainLinks) then
		return percent
	end
	local cid = obstacle:getId()
	WARRIOR.hit(player, obstacle, percent * WARRIOR.knock.chainShare / 100, CONST_ME_HITAREA)
	obstacle = Creature(cid)
	if wrath then
		-- Wrath of the Titan: trafiony leci dalej jak od Heavy Slam
		WARRIOR.knockback(player, obstacle, flight.dx, flight.dy, WARRIOR.knock.slam, WARRIOR.value(player, 401, "impact"), {link = link})
	else
		WARRIOR.knockback(player, obstacle, flight.dx, flight.dy, 1, flight.impact, {link = link, noMass = true})
	end
	return percent
end

function WARRIOR.step(flight)
	local player, target = Player(flight.pid), Creature(flight.cid)
	if not player or not alive(target) or flight.left <= 0 then
		return
	end
	local position = target:getPosition()
	local nextPosition = Position(position.x + flight.dx, position.y + flight.dy, position.z)
	local obstacle = WARRIOR.obstacle(target, nextPosition)
	if obstacle and obstacle ~= "wall" and flight.opts.plow and WARRIOR.canFly(player, obstacle)
			and not WARRIOR.isBoulder(obstacle) then
		if WARRIOR.plow(player, obstacle, flight.dx, flight.dy, flight.opts.plow) then
			obstacle = WARRIOR.obstacle(target, nextPosition)
		end
	end
	if obstacle then
		WARRIOR.collide(player, target, obstacle, flight)
		return
	end
	target:teleportTo(nextPosition, true)
	flight.left = flight.left - 1
	if flight.left > 0 then
		addEvent(WARRIOR.step, WARRIOR.knock.stepMs, flight)
	end
end

-- Odrzut: stwor leci po prostej (dx, dy) o `tiles` kratek + Masa Titana (razem najwyzej 6), krok
-- co stepMs (teleportTo z animacja kroku). impact = % obrazen broni przy Zderzeniu (0 = bez).
-- opts: plow (% potracenia - Wrecking Blow), link (ogniwo Kregli), noMass (bez Masy).
function WARRIOR.knockback(player, target, dx, dy, tiles, impact, opts)
	opts = opts or {}
	if not WARRIOR.canFly(player, target) or (dx == 0 and dy == 0) then
		return false
	end
	local intended = math.min(WARRIOR.knock.maxTiles, tiles + (opts.noMass and 0 or WARRIOR.mass(player)))
	local allowed, immovable = WARRIOR.weight(player, target, intended)
	local flight = {pid = player:getId(), cid = target:getId(), dx = dx, dy = dy, left = allowed,
		impact = impact or 0, opts = opts}
	if immovable then
		flight.left = intended
		WARRIOR.collide(player, target, "wall", flight)
		return true
	end
	if allowed <= 0 then
		return false
	end
	WARRIOR.step(flight)
	return true
end

-- Odrzut od pozycji (srodek wybuchu, Titan) na zewnatrz.
function WARRIOR.knockAway(player, target, from, tiles, impact, opts)
	local dx, dy = WARRIOR.direction(player, from, target:getPosition())
	return WARRIOR.knockback(player, target, dx, dy, tiles, impact, opts)
end

-- Kratki na linii od `from` (bez niej) do `to` (z nia), krok po kroku w strone celu.
function WARRIOR.line(from, to)
	local path = {}
	local x, y = from.x, from.y
	for _ = 1, 16 do
		if x == to.x and y == to.y then
			break
		end
		x, y = x + sign(to.x - x), y + sign(to.y - y)
		path[#path + 1] = Position(x, y, from.z)
	end
	return path
end

function WARRIOR.enemiesOn(player, position)
	local result = {}
	local tile = Tile(position)
	for _, creature in ipairs(tile and tile:getCreatures() or {}) do
		if PROFESSION_SPELLS.isEnemy(player, creature, false) then
			result[#result + 1] = creature
		end
	end
	return result
end

-- 401 Heavy Slam
function WARRIOR.heavySlam(player, target)
	if not target then
		return false
	end
	local cid = target:getId()
	WARRIOR.hit(player, target, WARRIOR.value(player, 401, "damage"), CONST_ME_GROUNDSHAKER, true)
	target = Creature(cid)
	if alive(target) then
		WARRIOR.knockAway(player, target, player:getPosition(), WARRIOR.knock.slam, WARRIOR.value(player, 401, "impact"))
	end
	return true
end

-- 402 Titanic Hide
function WARRIOR.titanicHide(player)
	local condition = Condition(CONDITION_ATTRIBUTES, CONDITIONID_DEFAULT)
	condition:setParameter(CONDITION_PARAM_SUBID, WARRIOR.subIds.titanicHide)
	condition:setParameter(CONDITION_PARAM_TICKS, WARRIOR.titanicHideMs)
	condition:setParameter(CONDITION_PARAM_STAT_MAXHITPOINTSPERCENT, 100 + math.floor(WARRIOR.value(player, 402, "life")))
	player:addCondition(condition)
	WARRIOR.setBuff(player, 402, WARRIOR.titanicHideMs)
	player:getPosition():sendMagicEffect(CONST_ME_STONES)
	tell(player, string.format("Your skin turns to living stone: +%s%% maximum life and +1 Mass for %s seconds.",
		num(WARRIOR.value(player, 402, "life")), num(WARRIOR.titanicHideMs / 1000)))
	return true
end

-- Titanic Hide: wrog, ktory trafil Titana wrecz, odlatuje (ten sam wrog raz na 3 s).
function WARRIOR.hideShove(playerId, attackerId)
	local player, attacker = Player(playerId), Creature(attackerId)
	if not player or not WARRIOR.canFly(player, attacker) or distance(player:getPosition(), attacker:getPosition()) > 1 then
		return false
	end
	local key = playerId .. ":" .. attackerId
	if (state().shoved[key] or 0) > now() then
		return false
	end
	state().shoved[key] = now() + WARRIOR.knock.hideCooldownMs
	return WARRIOR.knockAway(player, attacker, player:getPosition(), WARRIOR.knock.hide, 0)
end

-- 403 Repelling Stomp
function WARRIOR.repellingStomp(player)
	local position = player:getPosition()
	local damage, impact = WARRIOR.value(player, 403, "damage"), WARRIOR.value(player, 403, "impact")
	position:sendMagicEffect(CONST_ME_GROUNDSHAKER)
	for _, enemy in ipairs(PROFESSION_SPELLS.enemiesAround(player, position, 1, 1)) do
		local cid = enemy:getId()
		WARRIOR.hit(player, enemy, damage, CONST_ME_HITAREA)
		enemy = Creature(cid)
		if alive(enemy) then
			WARRIOR.knockAway(player, enemy, position, WARRIOR.knock.stomp, impact)
		end
	end
	return true
end

-- 404 Boulder Toss: glaz (nieruchomy stwor z totems.lua) stoi 6 s i blokuje kratke.
function WARRIOR.boulderToss(player, position)
	local origin = player:getPosition()
	if not origin:isSightClear(position) then
		player:sendCancelMessage("You cannot see that spot.")
		return false
	end
	origin:sendDistanceEffect(position, CONST_ANI_LARGEROCK)
	local damage, shatter = WARRIOR.value(player, 404, "damage"), WARRIOR.value(player, 404, "shatter")
	for _, enemy in ipairs(PROFESSION_SPELLS.enemiesAround(player, position, 1, 1)) do
		local cid = enemy:getId()
		local center = samePosition(enemy:getPosition(), position)
		WARRIOR.hit(player, enemy, damage, CONST_ME_STONES)
		enemy = Creature(cid)
		if center and alive(enemy) then
			WARRIOR.knockAway(player, enemy, origin, WARRIOR.knock.toss, shatter)
		end
	end
	position:sendMagicEffect(CONST_ME_GROUNDSHAKER)
	if TOTEMS then
		TOTEMS.place(player, WARRIOR.boulder.kind, position)
	end
	return true
end

-- 406 Wrecking Blow
function WARRIOR.wreckingBlow(player, target)
	if not alive(target) then
		return false
	end
	local cid = target:getId()
	local bowl = WARRIOR.value(player, 406, "bowl")
	WARRIOR.hit(player, target, WARRIOR.value(player, 406, "damage"), CONST_ME_GROUNDSHAKER, true)
	target = Creature(cid)
	if alive(target) then
		WARRIOR.knockAway(player, target, player:getPosition(), WARRIOR.knock.wreck, bowl, {plow = bowl})
	end
	return true
end

-- Stozek 3 kratki przed postacia: 1 kratka, potem po 3 w poprzek.
function WARRIOR.cone(position, dx, dy)
	local tiles = {}
	local px, py = -dy, dx
	for depth = 1, 3 do
		local cx, cy = position.x + dx * depth, position.y + dy * depth
		local width = depth == 1 and 0 or 1
		for w = -width, width do
			tiles[#tiles + 1] = Position(cx + px * w, cy + py * w, position.z)
		end
	end
	return tiles
end

-- 407 Upheaval
function WARRIOR.upheaval(player)
	local position = player:getPosition()
	local dx, dy = WARRIOR.facing(player)
	local damage, impact = WARRIOR.value(player, 407, "damage"), WARRIOR.value(player, 407, "impact")
	local hit = {}
	for _, tile in ipairs(WARRIOR.cone(position, dx, dy)) do
		if position:isSightClear(tile) then
			tile:sendMagicEffect(CONST_ME_STONES)
			for _, enemy in ipairs(WARRIOR.enemiesOn(player, tile)) do
				hit[#hit + 1] = enemy:getId()
				WARRIOR.hit(player, enemy, damage, CONST_ME_GROUNDSHAKER)
			end
		end
	end
	-- odrzut po wszystkich trafieniach (lecacy nie wpada w kratke, ktorej jeszcze nie sprawdzilismy)
	for _, cid in ipairs(hit) do
		local enemy = Creature(cid)
		if alive(enemy) then
			WARRIOR.knockAway(player, enemy, position, WARRIOR.knock.upheaval, impact)
		end
	end
	return true
end

-- 408 Mountain Stance (aura): +2 Masy, wolniejszy ruch, co sekunde odpycha sasiadow.
function WARRIOR.stanceStart(player)
	PROFESSION_SPELLS.reserveMana(player, 408, WARRIOR.costs[408].reserve)
	local pid = player:getId()
	if not state().slow[pid] then
		local delta = math.floor(player:getBaseSpeed() * WARRIOR.stanceSlow / 100)
		if delta > 0 then
			player:changeSpeed(-delta)
			state().slow[pid] = delta
		end
	end
	player:getPosition():sendMagicEffect(CONST_ME_GROUNDSHAKER)
end

function WARRIOR.stanceStop(player)
	PROFESSION_SPELLS.releaseMana(player, 408)
	local pid = player:getId()
	local delta = state().slow[pid]
	if delta then
		player:changeSpeed(delta)
		state().slow[pid] = nil
	end
end

function WARRIOR.stanceTick(player)
	local position = player:getPosition()
	local impact = WARRIOR.value(player, 408, "impact")
	for _, enemy in ipairs(PROFESSION_SPELLS.enemiesAround(player, position, 1, 1)) do
		WARRIOR.knockAway(player, enemy, position, WARRIOR.knock.stance, impact)
	end
	return true
end

-- Wrog stojacy obok gracza: najpierw jego cel ataku, potem ktokolwiek.
function WARRIOR.adjacentEnemy(player)
	local position = player:getPosition()
	local target = player:getTarget()
	if target and WARRIOR.canFly(player, target) and distance(position, target:getPosition()) <= 1
			and target:getPosition().z == position.z then
		return target
	end
	for _, enemy in ipairs(PROFESSION_SPELLS.enemiesAround(player, position, 1, 1)) do
		if WARRIOR.canFly(player, enemy) then
			return enemy
		end
	end
	return nil
end

-- 409 Giant's Grip: chwyt wroga obok i rzut na wskazana kratke (lot nad przeszkodami az do
-- pierwszej zajetej kratki na linii). Ladowanie to Zderzenie, sasiedzi ladowania odlatuja.
function WARRIOR.giantsGrip(player, position)
	local victim = WARRIOR.adjacentEnemy(player)
	if not victim then
		player:sendCancelMessage("There is no enemy next to you to seize.")
		return false
	end
	local impact, landingPercent = WARRIOR.value(player, 409, "impact"), WARRIOR.value(player, 409, "landing")
	local mtype = victim:getType()
	if mtype and mtype:isBoss() then
		-- bossa nie da sie podniesc: uderzenie nim o ziemie w miejscu
		victim:getPosition():sendMagicEffect(CONST_ME_GROUNDSHAKER)
		WARRIOR.impact(player, victim, impact, 0)
		return true
	end
	local from = victim:getPosition()
	local path = WARRIOR.line(from, position)
	local reach = math.min(WARRIOR.knock.gripRange, #path)
	if mtype and not mtype:isPushable() then
		reach = math.max(0, reach - WARRIOR.knock.gripHeavy)
	end
	local landing, moved, blocked = from, 0, false
	for i = 1, reach do
		if WARRIOR.obstacle(victim, path[i]) then
			blocked = true
			break
		end
		landing, moved = path[i], i
	end
	if moved > 0 then
		from:sendDistanceEffect(landing, CONST_ANI_LARGEROCK)
		victim:teleportTo(landing)
	end
	landing:sendMagicEffect(CONST_ME_GROUNDSHAKER)
	local cid = victim:getId()
	WARRIOR.impact(player, victim, impact, blocked and (reach - moved) or 0)
	for _, enemy in ipairs(PROFESSION_SPELLS.enemiesAround(player, landing, 1, 1)) do
		if enemy:getId() ~= cid then
			local eid = enemy:getId()
			WARRIOR.hit(player, enemy, landingPercent, CONST_ME_HITAREA)
			enemy = Creature(eid)
			if alive(enemy) then
				WARRIOR.knockAway(player, enemy, landing, 1, landingPercent)
			end
		end
	end
	return true
end

-- 410 Avalanche: trzy glazy tocza sie przed postacia (srodek i po bokach); pierwszy wrog na
-- drodze glazu dostaje cios i leci przed nim do konca drogi - przy scianie Zderzenie.
function WARRIOR.avalanche(player)
	local position = player:getPosition()
	local dx, dy = WARRIOR.facing(player)
	local px, py = -dy, dx
	local damage, impact = WARRIOR.value(player, 410, "damage"), WARRIOR.value(player, 410, "impact")
	local roll = WARRIOR.knock.rollTiles
	for _, side in ipairs({0, 1, -1}) do
		local startX, startY = position.x + px * side, position.y + py * side
		local last = nil
		for stepIndex = 1, roll do
			local tilePosition = Position(startX + dx * stepIndex, startY + dy * stepIndex, position.z)
			local tile = Tile(tilePosition)
			if not tile or not tile:getGround() or tile:hasProperty(CONST_PROP_BLOCKSOLID)
					or not position:isSightClear(tilePosition) then
				break
			end
			last = tilePosition
			local struck = false
			for _, enemy in ipairs(WARRIOR.enemiesOn(player, tilePosition)) do
				local cid = enemy:getId()
				WARRIOR.hit(player, enemy, damage, CONST_ME_STONES)
				enemy = Creature(cid)
				if alive(enemy) then
					WARRIOR.knockback(player, enemy, dx, dy, math.max(1, roll - stepIndex), impact)
				end
				struck = true
			end
			if struck then
				break
			end
		end
		if last then
			Position(startX, startY, position.z):sendDistanceEffect(last, CONST_ANI_LARGEROCK)
			last:sendMagicEffect(CONST_ME_STONES)
		end
	end
	return true
end

-- 412 Wrath of the Titan
function WARRIOR.wrath(player)
	local seconds = WARRIOR.value(player, 412, "duration")
	WARRIOR.setBuff(player, 412, seconds * 1000)
	player:getPosition():sendMagicEffect(CONST_ME_GROUNDSHAKER)
	tell(player, string.format("Wrath of the Titan! For %s seconds your blows send enemies flying.", num(seconds)))
	return true
end

-- Wrath of the Titan: kazdy cios wrecz odrzuca cel o 1 kratke (+ Masa).
function WARRIOR.wrathShove(playerId, targetId)
	local player, target = Player(playerId), Creature(targetId)
	if not player or not WARRIOR.buffActive(player, 412) or not WARRIOR.canFly(player, target) then
		return false
	end
	return WARRIOR.knockAway(player, target, player:getPosition(), WARRIOR.knock.wrath, WARRIOR.value(player, 401, "impact"))
end

-- ------------------------------------------------------------------
-- Warbringer: Jade
-- ------------------------------------------------------------------

function WARRIOR.jadeMax(player)
	return WARRIOR.jade.max + (WARRIOR.auraActive(player, "Battle Hymn") and WARRIOR.jade.hymnBonus or 0)
end

-- Stosy z zanikiem liczonym leniwie: bez nowego stosu przez 6 s gasnie 1 co 2 s.
function WARRIOR.jadeOf(player)
	local pid = player:getId()
	local entry = state().jade[pid]
	if not entry then
		return 0
	end
	local t = now()
	while entry.stacks > 0 and t >= entry.decayAt do
		entry.stacks = entry.stacks - 1
		entry.decayAt = entry.decayAt + WARRIOR.jade.decayIntervalMs
	end
	entry.stacks = math.min(entry.stacks, WARRIOR.jadeMax(player))
	if entry.stacks <= 0 then
		state().jade[pid] = nil
		return 0
	end
	return entry.stacks
end

function WARRIOR.setJade(player, stacks)
	local pid = player:getId()
	stacks = math.max(0, math.min(WARRIOR.jadeMax(player), stacks))
	if stacks == 0 then
		state().jade[pid] = nil
		return 0
	end
	local entry = state().jade[pid] or {crackAt = 0}
	entry.stacks = stacks
	entry.decayAt = now() + WARRIOR.jade.decayDelayMs
	state().jade[pid] = entry
	return stacks
end

function WARRIOR.addJade(player, count, quiet)
	count = math.floor(count or 1)
	if count <= 0 then
		return WARRIOR.jadeOf(player)
	end
	local stacks = WARRIOR.setJade(player, WARRIOR.jadeOf(player) + count)
	player:getPosition():sendMagicEffect(CONST_ME_MAGIC_GREEN)
	if not quiet then
		tell(player, string.format("Jade: %d/%d.", stacks, WARRIOR.jadeMax(player)))
	end
	return stacks
end

-- Odlamki: count razy percent % obrazen broni w losowych wrogow do range kratek (albo w preferowanego).
function WARRIOR.shardBurst(playerId, origin, count, percent, range, preferredId)
	local player = Player(playerId)
	if not player then
		return 0
	end
	local enemies = {}
	for _, enemy in ipairs(PROFESSION_SPELLS.enemiesAround(player, origin, range, range)) do
		if origin:isSightClear(enemy:getPosition()) then
			enemies[#enemies + 1] = enemy
		end
	end
	local preferred = preferredId and Creature(preferredId)
	if preferred and not (PROFESSION_SPELLS.isEnemy(player, preferred, false) and alive(preferred)
			and distance(origin, preferred:getPosition()) <= range) then
		preferred = nil
	end
	local fired = 0
	for _ = 1, count do
		local target = preferred or (#enemies > 0 and enemies[math.random(#enemies)]) or nil
		if not alive(target) then
			break
		end
		origin:sendDistanceEffect(target:getPosition(), CONST_ANI_EARTH)
		WARRIOR.hit(player, target, percent, CONST_ME_MAGIC_GREEN)
		fired = fired + 1
	end
	return fired
end

-- Pekniecie: trafienie za >= 5% maks. zycia zbija stos (raz na sekunde), stos leci w odlamki.
-- Defiant Roar: odlamki w atakujacego, mocniejsze, i dodatkowy wzmocniony atak.
function WARRIOR.crack(player, attacker)
	local stacks = WARRIOR.jadeOf(player)
	local entry = state().jade[player:getId()]
	if stacks <= 0 or not entry or (entry.crackAt or 0) > now() then
		return false
	end
	entry.stacks = stacks - 1
	entry.crackAt = now() + WARRIOR.jade.crackCooldownMs
	if entry.stacks <= 0 then
		state().jade[player:getId()] = nil
	end
	local percent = WARRIOR.jade.shardPercent
	local preferred = nil
	local roar = WARRIOR.roarActive(player)
	if roar then
		percent = percent * (1 + WARRIOR.value(player, 506, "shards") / 100)
		preferred = attacker and attacker:getId() or nil
		if roar.extra < WARRIOR.exert.roarMaxExtra then
			roar.extra = roar.extra + 1
			WARRIOR.addExert(player, 506, 1, {damage = WARRIOR.warCryBonus(player)}, true)
		end
	end
	local position = player:getPosition()
	position:sendMagicEffect(CONST_ME_STONES)
	addEvent(WARRIOR.shardBurst, 50, player:getId(), position, WARRIOR.jade.shards, percent, WARRIOR.jade.shardRange, preferred)
	return true
end

-- ------------------------------------------------------------------
-- Warbringer: Exert, echo, cisza, skorupa
-- ------------------------------------------------------------------

function WARRIOR.warCryBonus(player)
	return WARRIOR.value(player, 501, "exert")
end

-- Wzmocnienia z okrzyku id: count kolejnych ciosow, kazdy z dodatkiem `add` (damage %, jade,
-- deafen ms, wave %, echo %, echoes). stack = dolicz do niewygaslych (Battle Hymn, Defiant Roar).
function WARRIOR.addExert(player, id, count, add, stack, cap)
	local pid = player:getId()
	local list = state().exert[pid] or {}
	local entry = list[id]
	local left = count
	if stack and entry and entry.expires >= now() then
		left = entry.left + count
	end
	if cap then
		left = math.min(cap, left)
	end
	list[id] = {left = left, expires = now() + WARRIOR.exert.durationMs, damage = add.damage or 0,
		jade = add.jade or 0, deafen = add.deafen or 0, wave = add.wave or 0, echo = add.echo or 0,
		echoes = add.echoes or 0}
	state().exert[pid] = list
	return left
end

function WARRIOR.exertsOf(player)
	local list = state().exert[player:getId()]
	local total, t = 0, now()
	for id, entry in pairs(list or {}) do
		if entry.expires < t or entry.left <= 0 then
			list[id] = nil
		else
			total = total + entry.left
		end
	end
	return total
end

function WARRIOR.heraldActive(player)
	local expires = state().herald[player:getId()]
	if expires and expires < now() then
		state().herald[player:getId()] = nil
		return false
	end
	return expires ~= nil
end

function WARRIOR.roarActive(player)
	local roar = state().roar[player:getId()]
	if roar and roar.expires < now() then
		state().roar[player:getId()] = nil
		return nil
	end
	return roar
end

-- Cios zuzywa po jednym wzmocnieniu z kazdego aktywnego okrzyku i dostaje wszystkie dodatki naraz.
-- Herald of War: kazdy cios jest wzmocniony i ma echo. Zwraca nil, gdy cios nie jest wzmocniony.
function WARRIOR.consumeExert(player)
	local pid = player:getId()
	local list = state().exert[pid]
	local result = nil
	local t = now()
	for id, entry in pairs(list or {}) do
		if entry.expires < t or entry.left <= 0 then
			list[id] = nil
		else
			entry.left = entry.left - 1
			result = result or {damage = 0, jade = 0, deafen = 0, wave = 0, echo = 0, echoes = 0}
			result.damage = result.damage + entry.damage
			result.jade = result.jade + entry.jade
			result.deafen = math.max(result.deafen, entry.deafen)
			result.wave = math.max(result.wave, entry.wave)
			result.echo = math.max(result.echo, entry.echo)
			result.echoes = math.max(result.echoes, entry.echoes)
			if entry.left <= 0 then
				list[id] = nil
			end
		end
	end
	if list and next(list) == nil then
		state().exert[pid] = nil
	end
	if WARRIOR.heraldActive(player) then
		if not result then
			result = {damage = WARRIOR.warCryBonus(player), jade = 0, deafen = 0, wave = 0, echo = 0, echoes = 0}
		end
		local echo = WARRIOR.knows(player, 510) and WARRIOR.value(player, 510, "echo") or WARRIOR.exert.heraldEcho
		result.echo = math.max(result.echo, echo)
		result.echoes = math.max(result.echoes, 1)
	end
	return result
end

local sweepCounter = 0

local function countForSweep()
	sweepCounter = sweepCounter + 1
	if sweepCounter >= 100 then
		sweepCounter = 0
		WARRIOR.sweep()
	end
end

function WARRIOR.deafen(creature, ms)
	if not creature or not creature:isMonster() then
		return false
	end
	countForSweep()
	local expires = now() + ms
	local cid = creature:getId()
	state().deaf[cid] = math.max(state().deaf[cid] or 0, expires)
	creature:getPosition():sendMagicEffect(CONST_ME_SOUND_PURPLE)
	return true
end

function WARRIOR.isDeaf(creature)
	local cid = creature:getId()
	local expires = state().deaf[cid]
	if not expires then
		return false
	end
	if expires < now() then
		state().deaf[cid] = nil
		return false
	end
	return true
end

-- Echo: ten sam cios jeszcze raz za percent % (bez armoru, bez krytyka, bez kolejnego echa).
function WARRIOR.echo(playerId, targetId, amount)
	local player, target = Player(playerId), Creature(targetId)
	if not player or not alive(target) then
		return false
	end
	local a, b = player:getPosition(), target:getPosition()
	if a.z ~= b.z or distance(a, b) > 7 then
		return false
	end
	return WARRIOR.hitAmount(player, target, amount, CONST_ME_SOUND_BLUE)
end

-- Bellow: fala dzwieku 3 kratki dalej przez cel (kierunek gracz -> cel).
function WARRIOR.wave(player, origin, amount)
	local dx, dy = WARRIOR.direction(player, player:getPosition(), origin)
	for i = 1, WARRIOR.exert.waveLength do
		local position = Position(origin.x + dx * i, origin.y + dy * i, origin.z)
		if not origin:isSightClear(position) then
			break
		end
		position:sendMagicEffect(CONST_ME_SOUND_WHITE)
		for _, enemy in ipairs(WARRIOR.enemiesOn(player, position)) do
			WARRIOR.hitAmount(player, enemy, amount, CONST_ME_HITAREA)
		end
	end
end

-- Jade Crust (Earthbound Totem): wzmocniony cios rozbija skorupe - odlamki w sasiadow celu, +1 Jade.
function WARRIOR.shatterCrust(player, targetId, origin)
	local crust = state().crust[targetId]
	if not crust or crust.owner ~= player:getId() or crust.expires < now() then
		return false
	end
	state().crust[targetId] = nil
	origin:sendMagicEffect(CONST_ME_STONES)
	local percent = WARRIOR.value(player, 507, "shatter")
	for _, enemy in ipairs(PROFESSION_SPELLS.enemiesAround(player, origin, 1, 1)) do
		if enemy:getId() ~= targetId then
			origin:sendDistanceEffect(enemy:getPosition(), CONST_ANI_EARTH)
			WARRIOR.hit(player, enemy, percent, CONST_ME_MAGIC_GREEN)
		end
	end
	WARRIOR.addJade(player, 1, true)
	return true
end

-- Skutki wzmocnionego ciosu po zadaniu obrazen (poza hakiem obrazen - bez zagniezdzonego combatu).
function WARRIOR.afterExert(playerId, targetId, x, y, z, total, exert)
	local player = Player(playerId)
	if not player then
		return
	end
	local origin = Position(x, y, z)
	if exert.jade > 0 then
		WARRIOR.addJade(player, exert.jade, true)
	end
	local target = Creature(targetId)
	if exert.deafen > 0 and alive(target) then
		WARRIOR.deafen(target, exert.deafen)
	end
	if exert.wave > 0 and total > 0 then
		WARRIOR.wave(player, origin, total * exert.wave / 100)
	end
	WARRIOR.shatterCrust(player, targetId, origin)
	if exert.echo > 0 and total > 0 then
		local amount = math.floor(total * exert.echo / 100)
		for i = 1, math.max(1, exert.echoes) do
			addEvent(WARRIOR.echo, WARRIOR.exert.echoDelayMs * i, playerId, targetId, amount)
		end
	end
end

-- ------------------------------------------------------------------
-- Warbringer: totemy i okrzyki
-- ------------------------------------------------------------------

function WARRIOR.totemLimit(owner)
	local points = PROFESSION_SPELLS.points(owner, 505)
	return 1 + (points >= 1 and 1 or 0) + (points >= 10 and 1 or 0)
end

function WARRIOR.totemLifeFactor(owner)
	return 1 + WARRIOR.value(owner, 505, "life") / 100
end

-- Prowokacja: potwor bierze totem za cel (wlasna lista celow potwora + selectTarget).
function WARRIOR.provoke(monster, totem)
	if not monster or not totem or not monster:isMonster() then
		return false
	end
	if monster.addTarget then
		monster:addTarget(totem, true)
	end
	return monster.selectTarget ~= nil and monster:selectTarget(totem) == true
end

function WARRIOR.totemTick(totem, owner, entry, crust)
	local position = totem:getPosition()
	local radius = WARRIOR.totems.provokeRadius
	for _, enemy in ipairs(PROFESSION_SPELLS.enemiesAround(owner, position, radius, radius)) do
		if enemy:isMonster() and position:isSightClear(enemy:getPosition()) then
			WARRIOR.provoke(enemy, totem)
			if crust then
				local cid = enemy:getId()
				local had = state().crust[cid]
				state().crust[cid] = {owner = owner:getId(), expires = now() + WARRIOR.totems.crustMs}
				if not had then
					countForSweep()
					enemy:getPosition():sendMagicEffect(CONST_ME_MAGIC_GREEN)
				end
			end
		end
	end
	-- trafienia w totem zasilaja Jade (najwyzej 1 na tick = raz na sekunde)
	local health = totem:getHealth()
	if entry.data.health and health < entry.data.health then
		WARRIOR.addJade(owner, 1, true)
	end
	entry.data.health = health
end

function WARRIOR.totemPlaced(totem, owner, entry)
	entry.data.health = totem:getHealth()
	state().totemOwner[totem:getId()] = {owner = owner:getId(), kind = entry.kind}
	if totem.registerEvent then
		totem:registerEvent("WarriorTotemDeath")
	end
	WARRIOR.totemTick(totem, owner, entry, entry.kind == WARRIOR.totems.earthbound.kind)
end

-- Zniszczony Jade Totem daje 2 Jade (creaturescript WarriorTotemDeath).
function WARRIOR.onTotemDeath(creature)
	local info = state().totemOwner[creature:getId()]
	state().totemOwner[creature:getId()] = nil
	local owner = info and Player(info.owner)
	if owner and info.kind == WARRIOR.totems.jade.kind then
		WARRIOR.addJade(owner, WARRIOR.jade.totemBreak)
	end
end

function WARRIOR.placeTotem(player, id, position)
	if not TOTEMS then
		return false
	end
	local key = id == 502 and WARRIOR.totems.jade.kind or WARRIOR.totems.earthbound.kind
	local monster, err = TOTEMS.place(player, key, position)
	if not monster then
		player:sendCancelMessage(err or "You cannot place a totem there.")
		return false
	end
	return true
end

-- Wspolna czesc okrzyku: wrogowie w promieniu (+1 z Booming Voice), echo z totemow (Totem Ward:
-- dzialanie bez obrazen i prowokacja), Jade za trafionych (Booming Voice), krotszy cooldown.
-- onEnemy(enemy, fromTotem). Zwraca liczbe trafionych.
function WARRIOR.cry(player, id, effect, onEnemy)
	local booming = WARRIOR.knows(player, 511)
	local radius = WARRIOR.cryRadius[id] + (booming and 1 or 0)
	local position = player:getPosition()
	position:sendMagicEffect(effect)
	local affected = 0
	for _, enemy in ipairs(PROFESSION_SPELLS.enemiesAround(player, position, radius, radius)) do
		if position:isSightClear(enemy:getPosition()) then
			affected = affected + 1
			if onEnemy then
				onEnemy(enemy, false)
			end
		end
	end
	if WARRIOR.knows(player, 505) and TOTEMS then
		for _, entry in ipairs(TOTEMS.list(player, WARRIOR.totems.group)) do
			local totem = TOTEMS.creature(entry)
			if totem then
				local at = totem:getPosition()
				at:sendMagicEffect(effect)
				for _, enemy in ipairs(PROFESSION_SPELLS.enemiesAround(player, at, radius, radius)) do
					if at:isSightClear(enemy:getPosition()) then
						affected = affected + 1
						WARRIOR.provoke(enemy, totem)
						if onEnemy then
							onEnemy(enemy, true)
						end
					end
				end
			end
		end
	end
	if booming and affected > 0 then
		WARRIOR.addJade(player, math.min(WARRIOR.jade.boomingMax, affected), true)
	end
	local ms = WARRIOR.cryCooldownMs(player, id)
	if ms < WARRIOR.costs[id].cooldown then
		addEvent(WARRIOR.replaceCooldown, 10, player:getId(), id, ms)
	end
	return affected
end

local function exertMessage(player)
	tell(player, string.format("Exerted attacks: %d.", WARRIOR.exertsOf(player)))
end

-- 501 War Cry
function WARRIOR.warCry(player)
	local damage = WARRIOR.value(player, 501, "damage")
	WARRIOR.cry(player, 501, CONST_ME_SOUND_RED, function(enemy, fromTotem)
		if not fromTotem then
			WARRIOR.hit(player, enemy, damage, CONST_ME_HITAREA)
		end
	end)
	local points = WARRIOR.points(player, 501)
	local count = 2 + (points >= 5 and 1 or 0) + (points >= 10 and 1 or 0)
	WARRIOR.addExert(player, 501, count, {damage = WARRIOR.warCryBonus(player)})
	exertMessage(player)
	return true
end

-- 503 Deafening Shout: cisza = czary potworow nie raniac Warriorow (WARRIOR.onTakeDamage).
function WARRIOR.deafeningShout(player)
	local ms = math.floor(WARRIOR.value(player, 503, "silence") * 1000)
	WARRIOR.cry(player, 503, CONST_ME_SOUND_PURPLE, function(enemy)
		WARRIOR.deafen(enemy, ms)
	end)
	WARRIOR.addExert(player, 503, 2, {jade = 1, deafen = ms})
	exertMessage(player)
	return true
end

-- 504 Bellow
function WARRIOR.bellow(player)
	WARRIOR.cry(player, 504, CONST_ME_SOUND_WHITE)
	WARRIOR.addExert(player, 504, 3, {wave = WARRIOR.value(player, 504, "wave")})
	exertMessage(player)
	return true
end

-- 506 Defiant Roar
function WARRIOR.defiantRoar(player)
	WARRIOR.cry(player, 506, CONST_ME_SOUND_GREEN)
	WARRIOR.addExert(player, 506, 2, {damage = WARRIOR.warCryBonus(player)})
	local seconds = WARRIOR.value(player, 506, "duration")
	state().roar[player:getId()] = {expires = now() + math.floor(seconds * 1000), extra = 0}
	tell(player, string.format("Defiant Roar! For %s seconds every crack of your Jade fuels another Exerted attack.", num(seconds)))
	return true
end

-- 508 Battle Hymn (aura): co X s 1 Jade i 1 wzmocniony atak z premia War Cry, +2 maks. Jade.
function WARRIOR.hymnInterval(player)
	return math.floor(WARRIOR.value(player, 508, "interval") * 1000)
end

function WARRIOR.hymnStart(player)
	PROFESSION_SPELLS.reserveMana(player, 508, WARRIOR.costs[508].reserve)
	state().hymn[player:getId()] = now() + WARRIOR.hymnInterval(player)
	player:getPosition():sendMagicEffect(CONST_ME_SOUND_GREEN)
end

function WARRIOR.hymnStop(player)
	PROFESSION_SPELLS.releaseMana(player, 508)
	state().hymn[player:getId()] = nil
end

function WARRIOR.hymnTick(player)
	local pid = player:getId()
	local nextAt = state().hymn[pid]
	if not nextAt then
		state().hymn[pid] = now() + WARRIOR.hymnInterval(player)
		return true
	end
	if now() >= nextAt then
		WARRIOR.addJade(player, 1, true)
		WARRIOR.addExert(player, 508, 1, {damage = WARRIOR.warCryBonus(player)}, true, WARRIOR.exert.hymnMax)
		state().hymn[pid] = now() + WARRIOR.hymnInterval(player)
		player:getPosition():sendMagicEffect(CONST_ME_SOUND_GREEN)
	end
	return true
end

-- 509 Shattering Cry: caly Jade w odlamki (3 na stos), 1 wzmocnienie za 2 stosy.
function WARRIOR.shatteringCry(player)
	local stacks = WARRIOR.jadeOf(player)
	if stacks <= 0 then
		player:sendCancelMessage("You have no Jade to shatter.")
		player:getPosition():sendMagicEffect(CONST_ME_POFF)
		return false
	end
	WARRIOR.setJade(player, 0)
	WARRIOR.cry(player, 509, CONST_ME_SOUND_GREEN)
	local radius = WARRIOR.cryRadius[509] + (WARRIOR.knows(player, 511) and 1 or 0)
	WARRIOR.shardBurst(player:getId(), player:getPosition(), stacks * 3, WARRIOR.value(player, 509, "shard"), radius)
	local exerts = math.floor(stacks / 2)
	if exerts > 0 then
		WARRIOR.addExert(player, 509, exerts, {damage = WARRIOR.warCryBonus(player)})
		exertMessage(player)
	end
	return true
end

-- 510 Warbringer's Call
function WARRIOR.warbringersCall(player)
	WARRIOR.cry(player, 510, CONST_ME_SOUND_BLUE)
	local echoes = WARRIOR.points(player, 510) >= 10 and 2 or 1
	WARRIOR.addExert(player, 510, 4, {echo = WARRIOR.value(player, 510, "echo"), echoes = echoes})
	exertMessage(player)
	return true
end

-- 512 Herald of War
function WARRIOR.heraldEcho(playerId, percent)
	local player = Player(playerId)
	if not player then
		return
	end
	local radius = WARRIOR.cryRadius[512] + (WARRIOR.knows(player, 511) and 1 or 0)
	local position = player:getPosition()
	position:sendMagicEffect(CONST_ME_SOUND_YELLOW)
	for _, enemy in ipairs(PROFESSION_SPELLS.enemiesAround(player, position, radius, radius)) do
		if position:isSightClear(enemy:getPosition()) then
			WARRIOR.hit(player, enemy, percent, CONST_ME_HITAREA)
		end
	end
end

function WARRIOR.herald(player)
	local damage = WARRIOR.value(player, 512, "damage")
	WARRIOR.cry(player, 512, CONST_ME_SOUND_YELLOW, function(enemy, fromTotem)
		if not fromTotem then
			WARRIOR.hit(player, enemy, damage, CONST_ME_HITAREA)
		end
	end)
	for _, delay in ipairs(WARRIOR.heraldEchoes) do
		addEvent(WARRIOR.heraldEcho, delay, player:getId(), damage / 2)
	end
	WARRIOR.setJade(player, WARRIOR.jadeMax(player))
	local seconds = WARRIOR.value(player, 512, "duration")
	state().herald[player:getId()] = now() + seconds * 1000
	tell(player, string.format("Herald of War! For %s seconds every blow is Exerted and echoes.", num(seconds)))
	return true
end

-- ------------------------------------------------------------------
-- Warlord: oddzial, szyk, sztandary
-- ------------------------------------------------------------------

-- Gracz i czlonkowie jego druzyny na tym samym pietrze do range kratek.
function WARRIOR.unit(player, range)
	range = range or WARRIOR.unitRange
	local result = {player}
	local party = player:getParty()
	if not party then
		return result
	end
	local position = player:getPosition()
	local members = {party:getLeader()}
	for _, member in ipairs(party:getMembers() or {}) do
		members[#members + 1] = member
	end
	for _, member in ipairs(members) do
		if member and member:getId() ~= player:getId() then
			local at = member:getPosition()
			if at.z == position.z and distance(at, position) <= range then
				result[#result + 1] = member
			end
		end
	end
	return result
end

-- Sztandary gracza z BANNERS.active (tylko odczyt - banners.lua jest wspolny).
function WARRIOR.bannersOf(player)
	local result = {}
	if not BANNERS or not BANNERS.active then
		return result
	end
	local pid = player:getId()
	for key, banner in pairs(BANNERS.active) do
		if banner.ownerId == pid and banner.endsAt > now() then
			result[#result + 1] = {key = key, state = banner}
		end
	end
	table.sort(result, function(a, b) return a.key < b.key end)
	return result
end

function WARRIOR.inZone(tiles, position)
	for _, tile in ipairs(tiles or {}) do
		if tile.x == position.x and tile.y == position.y and tile.z == position.z then
			return true
		end
	end
	return false
end

function WARRIOR.grandOf(player)
	local grand = state().grand[player:getId()]
	if grand and grand.expires < now() then
		return nil
	end
	return grand
end

function WARRIOR.inGrandStandard(player)
	local grand = WARRIOR.grandOf(player)
	return grand ~= nil and WARRIOR.inZone(grand.tiles, player:getPosition())
end

function WARRIOR.carryActive(player)
	local carry = state().carry[player:getId()]
	return carry ~= nil and carry.expires >= now()
end

function WARRIOR.formationMax(player)
	return WARRIOR.formation.max + (WARRIOR.knows(player, 611) and 1 or 0)
end

-- Szyk: czlonkowie druzyny do 2 kratek + sztandary gracza, w ktorych strefie stoi (z Battle Orders
-- wszystkie). W strefie Grand Standard szyk jest pelny. Zwraca (liczba, pozycje zolnierzy).
function WARRIOR.formationOf(player)
	local max = WARRIOR.formationMax(player)
	local soldiers = {}
	local position = player:getPosition()
	for _, member in ipairs(WARRIOR.unit(player, WARRIOR.formation.range)) do
		if member:getId() ~= player:getId() then
			soldiers[#soldiers + 1] = member:getPosition()
		end
	end
	local carry = WARRIOR.carryActive(player)
	for _, banner in ipairs(WARRIOR.bannersOf(player)) do
		if carry or WARRIOR.inZone(banner.state.tiles, position) then
			soldiers[#soldiers + 1] = Position(banner.state.x, banner.state.y, banner.state.z)
		end
	end
	local grand = WARRIOR.grandOf(player)
	if grand and WARRIOR.inZone(grand.tiles, position) then
		soldiers[#soldiers + 1] = Position(grand.x, grand.y, grand.z)
		return max, soldiers
	end
	while #soldiers > max do
		table.remove(soldiers)
	end
	return #soldiers, soldiers
end

function WARRIOR.formationCount(player)
	local count = WARRIOR.formationOf(player)
	return count
end

local function bannerValue(scale, points)
	return scale.base + scale.perPoint * points
end

-- Dzialanie sztandaru na sojusznika (War: krytyki, Iron: mniej obrazen) z sila strength %.
-- Te same warunki i ten sam BANNERS.guard co w banners.lua - bez sumowania z prawdziwa strefa.
function WARRIOR.applyBanner(creature, kind, points, strength)
	local factor = (strength or 100) / 100
	if kind.critChance then
		local condition = Condition(CONDITION_ATTRIBUTES)
		condition:setParameter(CONDITION_PARAM_SUBID, kind.subId)
		condition:setParameter(CONDITION_PARAM_TICKS, 2000)
		condition:setParameter(CONDITION_PARAM_SPECIALSKILL_CRITICALHITCHANCE, math.floor(bannerValue(kind.critChance, points) * factor * 100))
		condition:setParameter(CONDITION_PARAM_SPECIALSKILL_CRITICALHITAMOUNT, math.floor(bannerValue(kind.critDamage, points) * factor * 100))
		creature:addCondition(condition)
		return true
	elseif kind.damageTaken and BANNERS and BANNERS.guard then
		local percent = bannerValue(kind.damageTaken, points) * factor
		local cid = creature:getId()
		if BANNERS.guardPercent(cid) < percent then
			BANNERS.guard[cid] = {untilMs = now() + 2000, percent = percent}
		end
		return true
	end
	return false
end

-- Dread: potwory (bez przywolan) wokol pozycji wolniejsze o X% z sila strength %.
function WARRIOR.slowAround(player, position, radius, kind, points, strength)
	local percent = bannerValue(kind.slow, points) * (strength or 100) / 100
	for _, enemy in ipairs(PROFESSION_SPELLS.enemiesAround(player, position, radius, radius)) do
		if enemy:isMonster() then
			local delta = math.floor(enemy:getBaseSpeed() * percent / 100)
			if delta > 0 then
				local condition = Condition(CONDITION_PARALYZE)
				condition:setParameter(CONDITION_PARAM_SUBID, kind.subId)
				condition:setParameter(CONDITION_PARAM_TICKS, 2000)
				condition:setParameter(CONDITION_PARAM_SPEED, -delta)
				enemy:addCondition(condition)
			end
		end
	end
end

function WARRIOR.haste(creature, percent, ms, subId)
	local delta = math.floor(creature:getBaseSpeed() * percent / 100)
	if delta <= 0 then
		return
	end
	local condition = Condition(CONDITION_HASTE)
	condition:setParameter(CONDITION_PARAM_SUBID, subId)
	condition:setParameter(CONDITION_PARAM_TICKS, ms)
	condition:setParameter(CONDITION_PARAM_SPEED, delta)
	creature:addCondition(condition)
end

-- Kratki strefy wokol srodka: kolo (dx^2 + dy^2 <= r^2 + r), widoczne od srodka, z podloga.
function WARRIOR.zoneTiles(center, radius)
	local tiles = {}
	for dy = -radius, radius do
		for dx = -radius, radius do
			if dx * dx + dy * dy <= radius * radius + radius then
				local position = Position(center.x + dx, center.y + dy, center.z)
				local tile = Tile(position)
				if tile and tile:getGround() and ((dx == 0 and dy == 0) or center:isSightClear(position)) then
					tiles[#tiles + 1] = position
				end
			end
		end
	end
	return tiles
end

-- Znacznik strefy (3x3) jest zakotwiczony w prawym dolnym rogu - jak w banners.lua.
local function shifted(positions)
	local list = {}
	for index, position in ipairs(positions or {}) do
		list[index] = Position(position.x + 1, position.y + 1, position.z)
	end
	return list
end

-- Rozkaz: jeden naraz (nowy konczy poprzedni), znak nad glowami oddzialu, w Grand Standard za darmo.
function WARRIOR.endOrder(playerId)
	local order = state().order[playerId]
	if not order then
		return
	end
	state().order[playerId] = nil
	for _, memberId in ipairs(order.members or {}) do
		local wall = state().shieldWall[memberId]
		if wall and wall.by == playerId then
			state().shieldWall[memberId] = nil
		end
	end
	if order.id == 606 then
		state().carry[playerId] = nil
	end
end

function WARRIOR.giveOrder(player, id, durationMs)
	local pid = player:getId()
	WARRIOR.endOrder(pid)
	local unit = WARRIOR.unit(player)
	local members = {}
	for _, member in ipairs(unit) do
		members[#members + 1] = member:getId()
		member:getPosition():sendMagicEffect(CONST_ME_SOUND_YELLOW)
	end
	state().order[pid] = {id = id, expires = now() + durationMs, members = members}
	if WARRIOR.inGrandStandard(player) and not WARRIOR.costs[id].aim then
		addEvent(WARRIOR.refundOrder, 10, pid, WARRIOR.costs[id].mana)
	end
	return unit
end

-- 601 Command Strike
function WARRIOR.commandStrike(player, target)
	if not target then
		return false
	end
	local percent = WARRIOR.value(player, 601, "damage") + WARRIOR.value(player, 601, "soldier") * WARRIOR.formationCount(player)
	WARRIOR.hit(player, target, percent, CONST_ME_HITAREA, true)
	return true
end

-- 603 Shield Wall: armour oddzialu +X% za kazdego zolnierza szyku (z rzucajacym).
function WARRIOR.shieldWall(player)
	local percent = WARRIOR.value(player, 603, "armour") * (WARRIOR.formationCount(player) + 1)
	local unit = WARRIOR.giveOrder(player, 603, WARRIOR.shieldWallMs)
	local expires = now() + WARRIOR.shieldWallMs
	for _, member in ipairs(unit) do
		state().shieldWall[member:getId()] = {expires = expires, percent = percent, by = player:getId()}
		member:getPosition():sendMagicEffect(CONST_ME_BLOCKHIT)
	end
	tell(player, string.format("Shield Wall! +%s%% armour for %s seconds.", num(percent), num(WARRIOR.shieldWallMs / 1000)))
	return true
end

function WARRIOR.shieldWallPercent(player)
	local wall = state().shieldWall[player:getId()]
	if not wall then
		return 0
	end
	if wall.expires < now() then
		state().shieldWall[player:getId()] = nil
		return 0
	end
	return wall.percent
end

-- 604 Flank Attack: kleszcze, gdy po drugiej stronie celu (do 2 kratek) stoi czlonek druzyny
-- albo sztandar gracza.
function WARRIOR.isPincer(player, target)
	local s, t = player:getPosition(), target:getPosition()
	local vx, vy = t.x - s.x, t.y - s.y
	local allies = {}
	for _, member in ipairs(WARRIOR.unit(player, WARRIOR.unitRange + WARRIOR.pincerRange)) do
		if member:getId() ~= player:getId() then
			allies[#allies + 1] = member:getPosition()
		end
	end
	for _, banner in ipairs(WARRIOR.bannersOf(player)) do
		allies[#allies + 1] = Position(banner.state.x, banner.state.y, banner.state.z)
	end
	for _, at in ipairs(allies) do
		if at.z == t.z and distance(at, t) <= WARRIOR.pincerRange and (at.x - t.x) * vx + (at.y - t.y) * vy > 0 then
			return true
		end
	end
	return false
end

function WARRIOR.flankAttack(player, target)
	if not target then
		return false
	end
	local percent = WARRIOR.value(player, 604, "damage")
	if WARRIOR.isPincer(player, target) then
		percent = percent * (1 + WARRIOR.value(player, 604, "pincer") / 100)
		target:getPosition():sendMagicEffect(CONST_ME_EXPLOSIONAREA)
	end
	WARRIOR.hit(player, target, percent, CONST_ME_HITAREA, true)
	return true
end

-- 606 Battle Orders: przez X s oddzial stoi "w strefie" kazdego sztandaru gracza z sila Y%.
function WARRIOR.carryTick(playerId)
	local carry = state().carry[playerId]
	local player = Player(playerId)
	if not carry or not player or carry.expires <= now() then
		state().carry[playerId] = nil
		return
	end
	local unit = WARRIOR.unit(player)
	for _, banner in ipairs(WARRIOR.bannersOf(player)) do
		local kind = banner.state.kind
		if kind.slow then
			WARRIOR.slowAround(player, player:getPosition(), 3, kind, banner.state.points, carry.strength)
		else
			for _, member in ipairs(unit) do
				WARRIOR.applyBanner(member, kind, banner.state.points, carry.strength)
			end
		end
	end
	addEvent(WARRIOR.carryTick, 1000, playerId)
end

function WARRIOR.battleOrders(player)
	local seconds = WARRIOR.value(player, 606, "duration")
	local ms = math.floor(seconds * 1000)
	WARRIOR.giveOrder(player, 606, ms)
	state().carry[player:getId()] = {expires = now() + ms, strength = WARRIOR.value(player, 606, "strength")}
	WARRIOR.carryTick(player:getId())
	tell(player, string.format("Carry the Colours! Your banners march with you for %s seconds.", num(seconds)))
	return true
end

-- 607 Phalanx: kazdy zolnierz szyku (i gracz) pcha wlocznia najblizszego wroga do 2 kratek od siebie.
function WARRIOR.phalanx(player)
	local percent = WARRIOR.value(player, 607, "thrust")
	local _, soldiers = WARRIOR.formationOf(player)
	table.insert(soldiers, 1, player:getPosition())
	local struck = 0
	for _, at in ipairs(soldiers) do
		local best, bestDistance
		for _, enemy in ipairs(PROFESSION_SPELLS.enemiesAround(player, at, WARRIOR.phalanxRange, WARRIOR.phalanxRange)) do
			local d = distance(at, enemy:getPosition())
			if (not bestDistance or d < bestDistance) and at:isSightClear(enemy:getPosition()) then
				best, bestDistance = enemy, d
			end
		end
		if best then
			at:sendDistanceEffect(best:getPosition(), CONST_ANI_SPEAR)
			WARRIOR.hit(player, best, percent, CONST_ME_HITAREA)
			struck = struck + 1
		end
	end
	return true
end

-- 609 Tactical Retreat
function WARRIOR.retreatCleanse(memberIds, left)
	for _, id in ipairs(memberIds) do
		local member = Player(id)
		if member then
			member:removeCondition(CONDITION_PARALYZE)
		end
	end
	if left > 1 then
		addEvent(WARRIOR.retreatCleanse, 1000, memberIds, left - 1)
	end
end

function WARRIOR.tacticalRetreat(player)
	local unit = WARRIOR.giveOrder(player, 609, WARRIOR.retreat.durationMs)
	local speed, counter = WARRIOR.value(player, 609, "speed"), WARRIOR.value(player, 609, "counter")
	local ids = {}
	local from = now() + WARRIOR.retreat.durationMs
	for _, member in ipairs(unit) do
		ids[#ids + 1] = member:getId()
		member:removeCondition(CONDITION_PARALYZE)
		WARRIOR.haste(member, speed, WARRIOR.retreat.durationMs, WARRIOR.subIds.retreat)
		if WARRIOR.isWarrior(member) then
			state().counter[member:getId()] = {from = from, to = from + WARRIOR.retreat.counterWindowMs, percent = counter}
		end
	end
	addEvent(WARRIOR.retreatCleanse, 1000, ids, WARRIOR.retreat.durationMs / 1000 - 1)
	tell(player, "Fall back! Strike back when the order ends.")
	return true
end

-- Kontra po Tactical Retreat: pierwszy cios w oknie 4 s po rozkazie mocniejszy o Y%.
function WARRIOR.takeCounter(player)
	local counter = state().counter[player:getId()]
	if not counter then
		return 0
	end
	local t = now()
	if t > counter.to then
		state().counter[player:getId()] = nil
		return 0
	end
	if t < counter.from then
		return 0
	end
	state().counter[player:getId()] = nil
	return counter.percent
end

-- 610 Warlord's Charge: sztandary leca na kratke i bija po drodze; czas +Y s (najwyzej pelny).
function WARRIOR.bannerMaxMs(player)
	local base = BANNERS and BANNERS.duration or 20000
	if WARRIOR.knows(player, 611) then
		base = base + WARRIOR.value(player, 611, "duration") * 1000
	end
	return base
end

function WARRIOR.lineHit(player, from, to, percent)
	local seen = {}
	for _, position in ipairs(WARRIOR.line(from, to)) do
		for _, enemy in ipairs(WARRIOR.enemiesOn(player, position)) do
			if not seen[enemy:getId()] then
				seen[enemy:getId()] = true
				WARRIOR.hit(player, enemy, percent, CONST_ME_HITAREA)
			end
		end
	end
end

function WARRIOR.moveBanner(player, banner, position, percent, addMs)
	local old = Position(banner.x, banner.y, banner.z)
	old:sendDistanceEffect(position, CONST_ANI_SPEAR)
	WARRIOR.lineHit(player, old, position, percent)
	if GROUND_FX then
		local viewers = GROUND_FX.viewers(old)
		GROUND_FX.clear(viewers, banner.owner, shifted(banner.tiles))
		GROUND_FX.clear(viewers, banner.owner + 1, banner.walked)
	end
	banner.walked = {}
	local tile = Tile(old)
	local item = tile and tile:getItemById(banner.kind.item)
	if item then
		item:remove()
	end
	local planted = Game.createItem(banner.kind.item, 1, position)
	if planted then
		planted:decay()
	end
	banner.x, banner.y, banner.z = position.x, position.y, position.z
	banner.tiles = WARRIOR.zoneTiles(position, 3)
	banner.endsAt = math.min(now() + WARRIOR.bannerMaxMs(player), banner.endsAt + addMs)
	position:sendMagicEffect(CONST_ME_GROUNDSHAKER)
end

function WARRIOR.charge(player, position)
	local percent = WARRIOR.value(player, 610, "damage")
	local addMs = math.floor(WARRIOR.value(player, 610, "time") * 1000)
	local banners = WARRIOR.bannersOf(player)
	if #banners == 0 then
		-- bez sztandaru szarzuje choragiew Warlorda: cios po drodze od niego
		player:getPosition():sendDistanceEffect(position, CONST_ANI_SPEAR)
		WARRIOR.lineHit(player, player:getPosition(), position, percent)
	else
		for _, banner in ipairs(banners) do
			WARRIOR.moveBanner(player, banner.state, position, percent, addMs)
		end
	end
	WARRIOR.giveOrder(player, 610, WARRIOR.chargeSpeed.durationMs)
	for _, member in ipairs(WARRIOR.unit(player)) do
		WARRIOR.haste(member, WARRIOR.chargeSpeed.percent, WARRIOR.chargeSpeed.durationMs, WARRIOR.subIds.charge)
	end
	return true
end

-- 611 Standard Bearer: dluzsze i tansze sztandary. banners.lua jest wspolny, wiec doklejamy sie
-- do jego celownika z zewnatrz (BANNERS.cast) i poprawiamy swiezo postawiony sztandar.
function WARRIOR.wrapBannerAim(player, kindName)
	local pending = GROUND_FX and GROUND_FX.pendingAim and GROUND_FX.pendingAim[player:getId()]
	local kind = BANNERS.kinds[kindName]
	if not pending or not kind then
		return false
	end
	local callback = pending.callback
	pending.callback = function(caster, position)
		local before = caster:getMana()
		callback(caster, position)
		local banner = BANNERS.active[caster:getId() .. ":" .. kind.spell]
		if banner and not banner.bearer and banner.x == position.x and banner.y == position.y then
			banner.bearer = true
			banner.endsAt = banner.endsAt + WARRIOR.value(caster, 611, "duration") * 1000
			local paid = before - caster:getMana()
			local refund = math.floor(paid * WARRIOR.value(caster, 611, "mana") / 100)
			if refund > 0 then
				caster:addMana(refund)
			end
		end
	end
	return true
end

function WARRIOR.installBannerHook()
	if not BANNERS or not BANNERS.cast or BANNERS.warriorHook then
		return false
	end
	local original = BANNERS.cast
	BANNERS.cast = function(player, kindName)
		local result = original(player, kindName)
		if result and WARRIOR.knows(player, 611) then
			WARRIOR.wrapBannerAim(player, kindName)
		end
		return result
	end
	BANNERS.warriorHook = true
	return true
end

-- 612 Supreme Commander: Grand Standard - w promieniu 5 dzialaja wszystkie nauczone sztandary
-- z pelna sila, szyk jest pelny, rozkazy za darmo.
function WARRIOR.finishGrand(playerId)
	local grand = state().grand[playerId]
	if not grand then
		return
	end
	state().grand[playerId] = nil
	local center = Position(grand.x, grand.y, grand.z)
	if GROUND_FX then
		GROUND_FX.clear(GROUND_FX.viewers(center), grand.owner, shifted(grand.tiles))
	end
	local tile = Tile(center)
	local item = tile and tile:getItemById(WARRIOR.grand.item)
	if item then
		item:remove()
	end
	center:sendMagicEffect(CONST_ME_POFF)
end

function WARRIOR.grandTick(playerId)
	local grand = state().grand[playerId]
	if not grand then
		return
	end
	local player = Player(playerId)
	if not player or grand.expires <= now() then
		WARRIOR.finishGrand(playerId)
		return
	end
	local center = Position(grand.x, grand.y, grand.z)
	if GROUND_FX and BANNERS and BANNERS.effects then
		GROUND_FX.replace(GROUND_FX.viewers(center), grand.owner, BANNERS.effects.zone, shifted(grand.tiles),
			{color = WARRIOR.grand.color, deep = true, loop = true, offsetX = -1, offsetY = -1})
	end
	local kinds = {}
	for id, name in pairs(WARRIOR.banners) do
		local kind = BANNERS and BANNERS.kinds[name]
		if kind and WARRIOR.knows(player, id) then
			kinds[#kinds + 1] = {kind = kind, points = math.max(1, BANNERS.points(player, kind))}
		end
	end
	local party = player:getParty()
	for _, position in ipairs(grand.tiles) do
		local tile = Tile(position)
		for _, creature in ipairs(tile and tile:getCreatures() or {}) do
			local ally = creature:isPlayer() and (creature:getId() == playerId or (party ~= nil and creature:getParty() == party))
			for _, entry in ipairs(kinds) do
				if ally and not entry.kind.slow then
					WARRIOR.applyBanner(creature, entry.kind, entry.points, 100)
				end
			end
		end
	end
	for _, entry in ipairs(kinds) do
		if entry.kind.slow then
			WARRIOR.slowAround(player, center, WARRIOR.grand.radius, entry.kind, entry.points, 100)
		end
	end
	addEvent(WARRIOR.grandTick, WARRIOR.grand.tick, playerId)
end

function WARRIOR.supremeCommander(player, position)
	local pid = player:getId()
	WARRIOR.finishGrand(pid)
	local item = Game.createItem(WARRIOR.grand.item, 1, position)
	if not item then
		player:sendCancelMessage("You cannot place it there.")
		return false
	end
	item:decay()
	local seconds = WARRIOR.value(player, 612, "duration")
	state().grand[pid] = {
		x = position.x, y = position.y, z = position.z,
		expires = now() + seconds * 1000,
		tiles = WARRIOR.zoneTiles(position, WARRIOR.grand.radius),
		owner = GROUND_FX and GROUND_FX.newOwner(1) or 0,
	}
	position:sendMagicEffect(CONST_ME_GROUNDSHAKER)
	tell(player, string.format("The Grand Standard is raised for %s seconds.", num(seconds)))
	WARRIOR.grandTick(pid)
	return true
end

-- ------------------------------------------------------------------
-- Haki wspolnej bazy (PROFESSION_SPELLS)
-- ------------------------------------------------------------------

function WARRIOR.refresh(player)
	local subId = WARRIOR.subIds.bedrock
	if WARRIOR.knows(player, 405) then
		PROFESSION_SPELLS.setPassive(player, subId,
			{[CONDITION_PARAM_STAT_MAXHITPOINTSPERCENT] = 100 + math.floor(WARRIOR.value(player, 405, "life"))})
	else
		PROFESSION_SPELLS.clearPassive(player, subId)
	end
end

function WARRIOR.armourOf(player)
	if not player.getArmorValue then
		return 0, 0
	end
	local armour, percent = player:getArmorValue()
	return armour or 0, percent or 0
end

-- Mnoznik obrazen: armor wiekszy o bonus % (Jade, Shield Wall) - tylko tam, gdzie armor dziala
-- (fizyczne wrecz i z dystansu). Wzor jak Iron Skin Maraudera.
function WARRIOR.armourFactor(player, combatType, origin)
	if combatType ~= COMBAT_PHYSICALDAMAGE or (origin ~= ORIGIN_MELEE and origin ~= ORIGIN_RANGED) then
		return 1
	end
	local bonus = WARRIOR.jadeOf(player) * WARRIOR.jade.armourPerStack + WARRIOR.shieldWallPercent(player)
	if bonus <= 0 then
		return 1
	end
	local _, percent = WARRIOR.armourOf(player)
	if percent <= 0 or percent >= WARRIOR.armourReductionMax then
		return 1
	end
	local boosted = math.min(WARRIOR.armourReductionMax, percent * (1 + bonus / 100))
	return (100 - boosted) / (100 - percent)
end

function WARRIOR.onDealDamage(player, target, primary, primaryType, secondary, secondaryType, origin, source)
	if source and source ~= player and source.getId and source:getId() ~= player:getId() then
		return primary, primaryType, secondary, secondaryType
	end
	if origin == ORIGIN_CONDITION then
		return primary, primaryType, secondary, secondaryType
	end
	local counter = WARRIOR.takeCounter(player)
	if counter > 0 then
		primary, secondary = primary * (1 + counter / 100), secondary * (1 + counter / 100)
	end
	if origin == ORIGIN_MELEE and target then
		local exert = WARRIOR.consumeExert(player)
		if exert then
			local factor = 1 + exert.damage / 100
			primary, secondary = primary * factor, secondary * factor
			local at = target:getPosition()
			addEvent(WARRIOR.afterExert, 0, player:getId(), target:getId(), at.x, at.y, at.z,
				math.floor(primary + secondary), exert)
		end
		if WARRIOR.buffActive(player, 412) then
			addEvent(WARRIOR.wrathShove, 0, player:getId(), target:getId())
		end
	end
	return primary, primaryType, secondary, secondaryType
end

function WARRIOR.onTakeDamage(player, attacker, primary, primaryType, secondary, secondaryType, origin)
	-- Deafening Shout: oglusony potwor nie trafia czarem (zwykle ataki dzialaja)
	if attacker and origin == ORIGIN_SPELL and attacker:isMonster() and WARRIOR.isDeaf(attacker) then
		return 0, primaryType, 0, secondaryType
	end
	if primaryType ~= COMBAT_HEALING then
		primary = primary * WARRIOR.armourFactor(player, primaryType, origin)
	end
	if secondaryType ~= COMBAT_HEALING then
		secondary = secondary * WARRIOR.armourFactor(player, secondaryType, origin)
	end
	local total = (primaryType ~= COMBAT_HEALING and primary or 0) + (secondaryType ~= COMBAT_HEALING and secondary or 0)
	if total > 0 and total * 100 >= player:getMaxHealth() * WARRIOR.jade.crackPercent then
		WARRIOR.crack(player, attacker)
	end
	if origin == ORIGIN_MELEE and attacker and WARRIOR.buffActive(player, 402) then
		addEvent(WARRIOR.hideShove, 0, player:getId(), attacker:getId())
	end
	return primary, primaryType, secondary, secondaryType
end

function WARRIOR.forget(playerId)
	local s = state()
	for _, key in ipairs({"buff", "jade", "exert", "roar", "herald", "hymn", "slow", "bedrock", "counter", "shieldWall", "carry"}) do
		s[key][playerId] = nil
	end
	WARRIOR.endOrder(playerId)
	WARRIOR.finishGrand(playerId)
	for cid, info in pairs(s.totemOwner) do
		if info.owner == playerId then
			s.totemOwner[cid] = nil
		end
	end
	local prefix = playerId .. ":"
	for key in pairs(s.shoved) do
		if key:sub(1, #prefix) == prefix then
			s.shoved[key] = nil
		end
	end
end

-- Wpisy potworow (cisza, skorupa, odrzuty) gina z potworami - co jakis czas wyrzucamy wygasle.
function WARRIOR.sweep()
	local t = now()
	for cid, expires in pairs(state().deaf) do
		if expires < t then state().deaf[cid] = nil end
	end
	for cid, crust in pairs(state().crust) do
		if crust.expires < t then state().crust[cid] = nil end
	end
	for key, expires in pairs(state().shoved) do
		if expires < t then state().shoved[key] = nil end
	end
end

-- ------------------------------------------------------------------
-- Rodzaje totemow (wspolny system lib/core/totems.lua) i rejestracja
-- ------------------------------------------------------------------

if TOTEMS and TOTEMS.define then
	TOTEMS.define(WARRIOR.boulder.kind, {
		name = "Boulder",
		outfit = {lookTypeEx = WARRIOR.boulder.look},
		durationMs = WARRIOR.boulder.durationMs,
		intervalMs = 1000,
		lifePercent = WARRIOR.boulder.lifePercent,
		group = WARRIOR.boulder.kind,
		effect = CONST_ME_GROUNDSHAKER,
		limit = function() return WARRIOR.boulder.limit end,
	})
	TOTEMS.define(WARRIOR.totems.jade.kind, {
		name = "Jade Totem",
		outfit = {lookTypeEx = WARRIOR.totems.jade.look},
		durationMs = WARRIOR.totems.jade.durationMs,
		intervalMs = 1000,
		lifePercent = function(owner) return WARRIOR.value(owner, 502, "life") * WARRIOR.totemLifeFactor(owner) end,
		group = WARRIOR.totems.group,
		effect = CONST_ME_MAGIC_GREEN,
		limit = WARRIOR.totemLimit,
		onPlace = function(totem, owner, entry) WARRIOR.totemPlaced(totem, owner, entry) end,
		onTick = function(totem, owner, entry) WARRIOR.totemTick(totem, owner, entry, false) end,
		onRemove = function(totem) state().totemOwner[totem:getId()] = nil end,
	})
	TOTEMS.define(WARRIOR.totems.earthbound.kind, {
		name = "Earthbound Totem",
		outfit = {lookTypeEx = WARRIOR.totems.earthbound.look},
		durationMs = WARRIOR.totems.earthbound.durationMs,
		intervalMs = 1000,
		lifePercent = function(owner) return WARRIOR.totems.earthbound.lifePercent * WARRIOR.totemLifeFactor(owner) end,
		group = WARRIOR.totems.group,
		effect = CONST_ME_STONES,
		limit = WARRIOR.totemLimit,
		onPlace = function(totem, owner, entry) WARRIOR.totemPlaced(totem, owner, entry) end,
		onTick = function(totem, owner, entry) WARRIOR.totemTick(totem, owner, entry, true) end,
		onRemove = function(totem) state().totemOwner[totem:getId()] = nil end,
	})
end

WARRIOR.installBannerHook()

PROFESSION_SPELLS.register({
	key = WARRIOR.key,
	vocations = WARRIOR.vocations,
	refresh = WARRIOR.refresh,
	onDealDamage = WARRIOR.onDealDamage,
	onTakeDamage = WARRIOR.onTakeDamage,
	forget = WARRIOR.forget,
})
