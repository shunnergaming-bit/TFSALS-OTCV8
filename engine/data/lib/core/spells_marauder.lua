-- Czary Maraudera - wszystkie 36 czarow drzewek (notes/28-czary-marauder.md): pomocniki dla skryptow
-- w data/spells/scripts/marauder/, pasywy i haki obrazen przez wspolna baze PROFESSION_SPELLS
-- (lib/core/profession_spells.lua; wczytuje ten plik sama).
--
--   Juggernaut: ladunki Endurance (mniej obrazen, max 3 + Iron Will + Indomitable), armour -> obrazenia,
--               aura Iron Skin, ogluszenie (daze), Immovable, Unbreakable, Colossus.
--   Chieftain:  Ignite, totemy (lib/core/totems.lua: Searing i Warchief), Ancestral Ward przerzuca
--               obrazenia na totem, popiol (Infernal Cry), Blazing Fury, Volcanic Fissure, Living Volcano.
--   Berserker:  Rage (+1 za trafienie wrecz, +1% obrazen za punkt), Bleeding, Frenzy, Rampage, Berserk.
--
-- Czar drzewka da sie rzucic od 1 punktu (bramka w PROFESSION_SPELLS.checkCast); pasywy dzialaja
-- od 1 punktu (refresh po logowaniu i po zmianie punktow). Stan zyje w pamieci procesu: po wylogowaniu,
-- smierci i restarcie przepada.

-- /reload global wykonuje ten plik ponownie - stan graczy musi przezyc podmiane tabeli.
local previous = rawget(_G, "MARAUDER")

MARAUDER = {
	-- id czaru w drzewku -> nazwa (taka jak w SPELL_TREE.trees i w spells.xml)
	spells = {
		[101] = "Crushing Blow", [102] = "Iron Skin", [103] = "Shield Bash", [104] = "Ground Slam",
		[105] = "Stone Hide", [106] = "Immovable", [107] = "Earthquake", [108] = "Unbreakable",
		[109] = "Iron Will", [110] = "Unstoppable Charge", [111] = "Indomitable", [112] = "Colossus",
		[201] = "Flame Strike", [202] = "Ancestral Ward", [203] = "Molten Strike", [204] = "Searing Totem",
		[205] = "Ancestral Guard", [206] = "Infernal Cry", [207] = "Warchief Totem", [208] = "Ancestral Bond",
		[209] = "Blazing Fury", [210] = "Volcanic Fissure", [211] = "Pyre Keeper", [212] = "Living Volcano",
		[301] = "Rage Strike", [302] = "Blood Rage", [303] = "Frenzy", [304] = "Cleave",
		[305] = "Battle Cry", [306] = "Bloodlust", [307] = "Whirlwind", [308] = "Unbound Fury",
		[309] = "Blood Frenzy", [310] = "Rampage", [311] = "Red Mist", [312] = "Berserk",
	},
	-- pasywy: bez wpisu w spells.xml
	passives = {[105] = true, [108] = true, [109] = true, [111] = true, [205] = true, [208] = true,
		[211] = true, [306] = true, [308] = true, [311] = true},

	-- Skalowanie z punktow: wartosc = base + perPoint * punkty (pary {base, perPoint}, notes/28-czary-marauder.md).
	values = {
		[101] = {damage = {120, 5}, armour = {0, 5}, charge = {20, 5}},           -- Crushing Blow
		[102] = {armour = {20, 2}},                                               -- Iron Skin (aura)
		[103] = {damage = {100, 5}, daze = {1.0, 0.1}},                           -- Shield Bash (daze w s)
		[104] = {damage = {110, 5}},                                              -- Ground Slam
		[105] = {armour = {0, 3}, life = {0, 1}},                                 -- Stone Hide
		[106] = {duration = {6, 0.5}, reduction = {10, 1}},                       -- Immovable
		[107] = {damage = {80, 2}, aftershock = {140, 8}},                        -- Earthquake
		[108] = {elemental = {0, 6}, hitCap = {63, -3}},                          -- Unbreakable
		[109] = {perCharge = {1, 0.5}},                                           -- Iron Will
		[110] = {damage = {150, 10}, around = {40, 4}, perCharge = {8, 1}},       -- Unstoppable Charge
		[111] = {duration = {0, 1}, regen = {0, 0.05}},                           -- Indomitable
		[112] = {duration = {10, 1}, life = {20, 2}, armour = {30, 3}},           -- Colossus
		[201] = {damage = {115, 5}, ignite = {20, 5}},                            -- Flame Strike
		[202] = {redirect = {20, 2}, fireResist = {10, 2}},                       -- Ancestral Ward
		[203] = {damage = {100, 5}, ball = {40, 2}},                              -- Molten Strike
		[204] = {shot = {30, 3}},                                                 -- Searing Totem
		[205] = {totemLife = {0, 10}, reduction = {1, 0.5}},                      -- Ancestral Guard
		[206] = {fire = {10, 1}},                                                 -- Infernal Cry
		[207] = {damage = {60, 3}},                                               -- Warchief Totem
		[208] = {totemDamage = {0, 5}},                                           -- Ancestral Bond
		[209] = {burst = {100, 10}},                                              -- Blazing Fury
		[210] = {damage = {130, 10}, ground = {10, 1}, eruption = {50, 5}},       -- Volcanic Fissure
		[211] = {fire = {0, 3}, ignite = {0, 0.2}},                               -- Pyre Keeper
		[212] = {duration = {10, 1}, fire = {20, 2}, eruption = {40, 4}},         -- Living Volcano
		[301] = {damage = {110, 5}, rage = {2, 0.2}},                             -- Rage Strike
		[302] = {attackSpeed = {5, 1}},                                           -- Blood Rage (aura)
		[303] = {damage = {90, 5}},                                               -- Frenzy
		[304] = {damage = {100, 5}, bleed = {20, 5}},                             -- Cleave
		[305] = {intimidate = {5, 1}},                                            -- Battle Cry
		[306] = {damage = {0, 3}, bleed = {0, 0.3}},                              -- Bloodlust
		[307] = {damage = {42, 3}},                                               -- Whirlwind
		[308] = {rage = {0, 2}, slower = {0, 5}},                                 -- Unbound Fury
		[309] = {heal = {2, 0.5}, attackSpeed = {2, 0.2}},                        -- Blood Frenzy
		[310] = {perStack = {1, 0.1}},                                            -- Rampage
		[311] = {perTenth = {0, 0.5}},                                            -- Red Mist
		[312] = {damage = {30, 3}, reduction = {10, 1}},                          -- Berserk
	},

	-- Aury za rezerwacje many: procent maksymalnej many i subId warunku, ktory ja zabiera.
	reservations = {
		[102] = {percent = 15, subId = 10102},
	},

	-- Czary z celownikiem: koszt i cooldown placi sie dopiero po wskazaniu kratki (jak sztandary),
	-- dlatego spells.xml ma u nich mana="0" i krotki cooldown na spam.
	aimed = {
		[107] = {mana = 45, cooldown = 10000, cast = 800, size = 2},  -- Earthquake 5x5
		[204] = {mana = 30, cooldown = 8000, cast = 500, size = 0},   -- Searing Totem
		[207] = {mana = 40, cooldown = 10000, cast = 600, size = 0},  -- Warchief Totem
	},

	endurance = {max = 3, durationMs = 10000, reductionPerCharge = 4},  -- % mniej obrazen za ladunek
	rage = {max = 30, damagePerRage = 1, decayDelayMs = 4000, decayIntervalMs = 500},
	igniteRules = {percentOfHit = 40, rounds = 4, periodMs = 1000},       -- MARAUDER.ignite()
	bleedRules = {percentOfHit = 50, rounds = 5, periodMs = 1000},        -- MARAUDER.bleed()
	ancestralWard = {durationMs = 12000, range = 5},
	bloodRage = {lifePercentPerTick = 0.5, minLifePercent = 20, ragePerTick = 1, attackSpeedSubId = 10302},
	daze = {slowPercent = 50, weakenPercent = 30, shieldBonusSeconds = 1},
	groundSlam = {length = 3, slowPercent = 25, slowMs = 3000},
	immovable = {perChargePercent = 2, chargeEveryMs = 1000},
	earthquake = {aftershockDelayMs = 1500, aftershockPerCharge = 10},
	charge = {range = 5},
	-- lookType: wyglad postaci na czas Colossusa (prosba usera 25.11.2026); zaklada go warunek CONDITION_OUTFIT
	colossus = {splashRadius = 1, lookType = 1593},
	molten = {balls = 3, extraBallsAt = {5, 10}, spread = 2},
	totems = {durationMs = 20000, lifePercent = 30, searingRange = 5, searingIntervalMs = 1000,
		warchiefIntervalMs = 1500, pyreIgniteChance = 25},
	ancestralGuard = {range = 3},
	infernalCry = {radius = 2, durationMs = 6000, slowPercent = 15},
	ancestralBond = {weakerPercent = 10, weakerFromTotems = 2},
	blazingFury = {durationMs = 10000, embers = 5, radius = 1},
	fissure = {length = 6, burnMs = 4000, eruptionCooldownMs = 1000},
	livingVolcano = {eruptEveryMs = 2000, radius = 1},
	frenzy = {durationMs = 8000, perStack = 4, maxStacks = 3, extraStacksAt = {5, 10}},
	-- effect: fala okrzyku z Tibia.dat (wybor usera 24.11.2026 zamiast bialych nutek; podglad: /effect 1611).
	-- 7x7 kratek, rysowana w lewo i w gore od swojej kratki - effectAnchor ustawia srodek na postaci.
	battleCry = {radius = 2, ragePerEnemy = 4, rageMax = 20, durationMs = 6000, effect = 1611, effectAnchor = 3},
	-- runeEffect: "Tornado" (lib/core/runeeffects.lua) na postaci na czas wiru (prosba usera 24.11.2026)
	whirlwind = {hits = 4, intervalMs = 500, radius = 1, bleedChance = 15, runeEffect = 62},
	unboundFury = {maxBonusPercent = 10},
	bloodFrenzy = {durationMs = 6000},
	rampage = {durationMs = 20000, extendMs = 2000, maxStacks = 20, speedPerStack = 1},
	berserk = {requiredRage = 20, attackSpeed = 20},

	-- Armor: kopia stalej z server/src/const.h (ARMOR_REDUCTION_MAX) - bonusy armoru licza, ile
	-- scialby wiekszy armor. Wzor armoru sam w sobie zostaje w silniku (player:getArmorValue()).
	armourReductionMax = 80,
	-- Szybkosc ataku: punkt w slocie 0 skraca interwal o attackSpeedPerPoint ms (config.lua, domyslnie 10).
	attackSpeedPerPoint = 10,

	-- Marauder i jego podklasy (vocations.xml).
	vocations = {[1] = true, [10] = true, [11] = true, [12] = true},
	elements = {[COMBAT_FIREDAMAGE or -1] = true, [COMBAT_ENERGYDAMAGE or -2] = true,
		[COMBAT_EARTHDAMAGE or -3] = true, [COMBAT_ICEDAMAGE or -4] = true},
}

-- Warunki: glowny subId czaru = 10000 + id (PROFESSION_SPELLS.subIdBase).
local SUB = {
	stoneHide = 10105, colossusLife = 10112, colossusLook = 10113, bloodRageSpeed = 10302, frenzySpeed = 10303,
	bloodFrenzySpeed = 10309, berserkSpeed = 10312,
}
MARAUDER.subIds = SUB

MARAUDER.state = type(previous) == "table" and previous.state or {}
do
	local s = MARAUDER.state
	for _, field in ipairs({"endurance", "rage", "ward", "buffs", "ticker", "frenzy", "fissures",
			"chargeGate", "sureIgnite", "erupted"}) do
		s[field] = s[field] or {}
	end
end

local function now()
	return os.mtime()
end

local function state()
	return MARAUDER.state
end

local function tell(player, text)
	player:sendTextMessage(MESSAGE_STATUS_SMALL, text)
end

-- ------------------------------------------------------------------
-- Punkty i liczby
-- ------------------------------------------------------------------

function MARAUDER.isMarauder(player)
	local vocation = player and player:getVocation()
	return vocation ~= nil and MARAUDER.vocations[vocation:getId()] == true
end

-- Surowe punkty (0..10) - pasywy.
function MARAUDER.rawPoints(player, spellId)
	if PROFESSION_SPELLS and PROFESSION_SPELLS.points then
		return PROFESSION_SPELLS.points(player, spellId)
	end
	if SPELL_TREE and SPELL_TREE.treesFor then
		local node = SPELL_TREE.findNode(SPELL_TREE.treesFor(player), spellId)
		return node and SPELL_TREE.points(player, node) or 0
	end
	return 0
end

-- Punkty czaru aktywnego: bez punktu czar sie nie rzuci, wiec liczy sie co najmniej 1.
function MARAUDER.points(player, spellId)
	return math.max(1, math.min(SPELL_TREE and SPELL_TREE.maxPoints or 10, MARAUDER.rawPoints(player, spellId)))
end

function MARAUDER.value(player, spellId, key)
	local pair = MARAUDER.values[spellId][key]
	return pair[1] + pair[2] * MARAUDER.points(player, spellId)
end

-- Wartosc pasywu: 0, gdy czar nie ma punktow.
function MARAUDER.passive(player, spellId, key)
	local points = MARAUDER.rawPoints(player, spellId)
	if points < 1 then
		return 0
	end
	local pair = MARAUDER.values[spellId][key]
	return pair[1] + pair[2] * math.min(SPELL_TREE and SPELL_TREE.maxPoints or 10, points)
end

-- Obrazenia czaru: przedzial z broni i Strength (spell_damage.lua) razy % z punktow (klucz key),
-- razy premia z Rage, plus stala dokladka (np. armour). Wartosci ujemne, jak SPELL_DAMAGE.values.
function MARAUDER.damageOf(player, spellId, key, element, flat)
	local minimum, maximum = SPELL_DAMAGE.values(player, "strength", element)
	local percent = MARAUDER.value(player, spellId, key)
	local rage = 1 + MARAUDER.rageOf(player) * MARAUDER.rage.damagePerRage / 100
	flat = math.floor(flat or 0)
	return math.floor(minimum * percent / 100 * rage) - flat, math.floor(maximum * percent / 100 * rage) - flat
end

function MARAUDER.damage(player, spellId, element, flat)
	return MARAUDER.damageOf(player, spellId, "damage", element, flat)
end

-- Armor postaci (pierwsza wartosc player:getArmorValue(), 0 gdy silnik jej nie ma).
function MARAUDER.armourOf(player)
	if not player.getArmorValue then
		return 0, 0
	end
	local armour, percent = player:getArmorValue()
	return armour or 0, percent or 0
end

function MARAUDER.auraActive(player, name)
	return AURAS ~= nil and AURAS.isActive(player, name)
end

-- ------------------------------------------------------------------
-- Buffy czasowe (stan w pamieci): MARAUDER.buff(player, "colossus") -> wpis albo nil
-- ------------------------------------------------------------------

function MARAUDER.buff(player, key)
	local buffs = state().buffs[player:getId()]
	local entry = buffs and buffs[key]
	if entry and entry.expires >= now() then
		return entry
	end
	if buffs then
		buffs[key] = nil
	end
	return nil
end

function MARAUDER.setBuff(player, key, durationMs, data)
	local id = player:getId()
	local buffs = state().buffs[id] or {}
	local entry = data or {}
	entry.expires = now() + durationMs
	buffs[key] = entry
	state().buffs[id] = buffs
	MARAUDER.ensureTicker(player)
	return entry
end

function MARAUDER.clearBuff(player, key)
	local buffs = state().buffs[player:getId()]
	if buffs then
		buffs[key] = nil
	end
end

-- Warunek atrybutow na czas (szybkosc ataku, zycie) - ticks = durationMs.
local function timedAttributes(player, subId, durationMs, params)
	player:removeCondition(CONDITION_ATTRIBUTES, CONDITIONID_DEFAULT, subId)
	local condition = Condition(CONDITION_ATTRIBUTES, CONDITIONID_DEFAULT)
	condition:setParameter(CONDITION_PARAM_SUBID, subId)
	condition:setParameter(CONDITION_PARAM_TICKS, durationMs)
	for key, value in pairs(params) do
		condition:setParameter(key, value)
	end
	player:addCondition(condition)
end
MARAUDER.timedAttributes = timedAttributes

-- Ile punktow szybkosci ataku (slot 0) daje "+X% attack speed" przy obecnym interwale ataku.
function MARAUDER.attackSpeedPoints(player, percent)
	local interval = player.getAttackSpeedValue and player:getAttackSpeedValue() or 2000
	local faster = interval / (1 + percent / 100)
	return math.max(1, math.ceil((interval - faster) / MARAUDER.attackSpeedPerPoint))
end

function MARAUDER.attackSpeedFor(player, subId, percent, durationMs)
	if percent <= 0 then
		player:removeCondition(CONDITION_ATTRIBUTES, CONDITIONID_DEFAULT, subId)
		return
	end
	timedAttributes(player, subId, durationMs, {[CONDITION_PARAM_SKILL_FIST] = MARAUDER.attackSpeedPoints(player, percent)})
end

-- Spowolnienie stwora o percent % na durationMs (warunek paralyze silnika).
function MARAUDER.slow(creature, percent, durationMs)
	if not creature or not creature.addCondition then
		return
	end
	local condition = Condition(CONDITION_PARALYZE)
	condition:setParameter(CONDITION_PARAM_TICKS, durationMs)
	condition:setFormula(-percent / 100, 0, -percent / 100, 0)
	creature:addCondition(condition)
end

-- ------------------------------------------------------------------
-- Endurance (Juggernaut)
-- ------------------------------------------------------------------

function MARAUDER.maxEndurance(player)
	local max = MARAUDER.endurance.max
	local willPoints = MARAUDER.rawPoints(player, 109)
	if willPoints >= 10 then
		max = max + 2
	elseif willPoints >= 5 then
		max = max + 1
	end
	if MARAUDER.rawPoints(player, 111) >= 1 then
		max = max + 1
	end
	return max
end

function MARAUDER.enduranceDuration(player)
	return MARAUDER.endurance.durationMs + math.floor(MARAUDER.passive(player, 111, "duration") * 1000)
end

function MARAUDER.enduranceOf(player)
	local entry = state().endurance[player:getId()]
	if not entry or entry.expires < now() then
		state().endurance[player:getId()] = nil
		return 0
	end
	return entry.charges
end

-- Nowy ladunek odswieza czas wszystkich (jak w PoE).
function MARAUDER.addEndurance(player, count, quiet)
	local max = MARAUDER.maxEndurance(player)
	local charges = math.min(max, MARAUDER.enduranceOf(player) + (count or 1))
	state().endurance[player:getId()] = {charges = charges, expires = now() + MARAUDER.enduranceDuration(player)}
	MARAUDER.ensureTicker(player)
	if not quiet then
		player:getPosition():sendMagicEffect(CONST_ME_BLOCKHIT)
		tell(player, string.format("Endurance Charges: %d/%d.", charges, max))
	end
	return charges
end

function MARAUDER.consumeEndurance(player)
	local charges = MARAUDER.enduranceOf(player)
	state().endurance[player:getId()] = nil
	return charges
end

-- ------------------------------------------------------------------
-- Rage (Berserker)
-- ------------------------------------------------------------------

function MARAUDER.maxRage(player)
	return MARAUDER.rage.max + math.floor(MARAUDER.passive(player, 308, "rage"))
end

local function decayInterval(player)
	local slower = math.min(90, MARAUDER.passive(player, 308, "slower"))
	return MARAUDER.rage.decayIntervalMs / (1 - slower / 100)
end

-- Rage traci 1 punkt co decayIntervalMs, gdy przez decayDelayMs nie przybylo nic nowego.
-- Podczas Rampage nie zanika. Berserk pali Rage sam (tick).
function MARAUDER.rageOf(player)
	local entry = state().rage[player:getId()]
	if not entry then
		return 0
	end
	if MARAUDER.buff(player, "rampage") then
		entry.last = now()
		return entry.amount
	end
	local idle = now() - entry.last
	if idle <= MARAUDER.rage.decayDelayMs then
		return entry.amount
	end
	local lost = math.floor((idle - MARAUDER.rage.decayDelayMs) / decayInterval(player)) + 1
	local amount = math.max(0, entry.amount - lost)
	if amount == 0 then
		state().rage[player:getId()] = nil
	end
	return amount
end

function MARAUDER.setRage(player, amount)
	amount = math.max(0, math.min(MARAUDER.maxRage(player), math.floor(amount)))
	if amount == 0 then
		state().rage[player:getId()] = nil
	else
		state().rage[player:getId()] = {amount = amount, last = now()}
	end
	return amount
end

function MARAUDER.addRage(player, amount, quiet)
	amount = math.floor(amount)
	local current = MARAUDER.rageOf(player)
	local total = math.min(MARAUDER.maxRage(player), current + math.max(0, amount))
	state().rage[player:getId()] = {amount = total, last = now()}
	if not quiet and amount > 0 then
		tell(player, string.format("Rage: %d/%d.", total, MARAUDER.maxRage(player)))
	end
	return total
end

-- ------------------------------------------------------------------
-- Ignite (Chieftain) i Bleeding (Berserker)
-- ------------------------------------------------------------------

-- Podpalenie: lacznie percentOfHit % obrazen trafienia w turach co periodMs (Pyre Keeper wydluza).
-- `hit` to wartosc dodatnia (srednia z przedzialu czaru albo faktyczne trafienie).
function MARAUDER.ignite(player, target, hit)
	if not target or not target.addCondition then
		return false
	end
	local rounds = MARAUDER.igniteRules.rounds + math.floor(MARAUDER.passive(player, 211, "ignite"))
	local perRound = math.floor(hit * MARAUDER.igniteRules.percentOfHit / 100 / MARAUDER.igniteRules.rounds)
	if perRound < 1 then
		return false
	end
	local condition = Condition(CONDITION_FIRE)
	condition:setParameter(CONDITION_PARAM_OWNER, player:getId())
	condition:setParameter(CONDITION_PARAM_DELAYED, true)
	condition:addDamage(rounds, MARAUDER.igniteRules.periodMs, -perRound)
	target:addCondition(condition)
	target:getPosition():sendMagicEffect(CONST_ME_HITBYFIRE)
	return true
end

function MARAUDER.bleed(player, target, hit)
	if not target or not target.addCondition then
		return false
	end
	local rounds = MARAUDER.bleedRules.rounds + math.floor(MARAUDER.passive(player, 306, "bleed"))
	local perRound = math.floor(hit * MARAUDER.bleedRules.percentOfHit / 100 / MARAUDER.bleedRules.rounds)
	if perRound < 1 then
		return false
	end
	local condition = Condition(CONDITION_BLEEDING)
	condition:setParameter(CONDITION_PARAM_OWNER, player:getId())
	condition:setParameter(CONDITION_PARAM_DELAYED, true)
	condition:addDamage(rounds, MARAUDER.bleedRules.periodMs, -perRound)
	target:addCondition(condition)
	target:getPosition():sendMagicEffect(CONST_ME_DRAWBLOOD)
	return true
end

-- Srednia z przedzialu obrazen (wartosc dodatnia) - podstawa do podpalen i krwawienia.
function MARAUDER.averageHit(minimum, maximum)
	return math.floor(math.abs(minimum + maximum) / 2)
end

-- ------------------------------------------------------------------
-- Trafienia czarow (wspolne dla skryptow)
-- ------------------------------------------------------------------

local function enemiesOnTile(player, position)
	local tile = Tile(position)
	local result = {}
	local creatures = tile and tile:getCreatures() or {}
	for _, creature in ipairs(creatures) do
		if PROFESSION_SPELLS.isEnemy(player, creature) then
			result[#result + 1] = creature
		end
	end
	return result
end
MARAUDER.enemiesOnTile = enemiesOnTile

-- Trafia jednego stwora od gracza (min, max ujemne). Fizyczne trafienia przechodza przez armor
-- celu (jak cios bronia). Zwraca true, gdy trafienie poszlo.
function MARAUDER.hit(player, target, combatType, minimum, maximum, effect)
	if not target or (target.isRemoved and target:isRemoved()) then
		return false
	end
	doTargetCombat(player:getId(), target, combatType, minimum, maximum, effect or CONST_ME_NONE, ORIGIN_SPELL,
		combatType == COMBAT_PHYSICALDAMAGE)
	return true
end

function MARAUDER.hasShield(player)
	for _, slot in ipairs({CONST_SLOT_LEFT, CONST_SLOT_RIGHT}) do
		local item = player:getSlotItem(slot)
		if item and item:getType():getWeaponType() == WEAPON_SHIELD then
			return true
		end
	end
	return false
end

-- Kratka obok celu najblizej gracza, na ktora da sie wejsc (szarza). nil = brak miejsca.
function MARAUDER.landingNear(player, target)
	local from, center = player:getPosition(), target:getPosition()
	local best, bestDistance
	for dx = -1, 1 do
		for dy = -1, 1 do
			if dx ~= 0 or dy ~= 0 then
				local position = Position(center.x + dx, center.y + dy, center.z)
				local tile = Tile(position)
				if tile and tile:queryAdd(player) == RETURNVALUE_NOERROR and from:isSightClear(position) then
					-- najblizej gracza, a przy remisie na wprost (mniejsza suma odleglosci w osiach)
					local d = math.max(math.abs(position.x - from.x), math.abs(position.y - from.y)) * 100
						+ math.abs(position.x - from.x) + math.abs(position.y - from.y)
					if not bestDistance or d < bestDistance then
						best, bestDistance = position, d
					end
				end
			end
		end
	end
	return best
end

-- Trafia wrogow na liscie kratek; zwraca liste trafionych.
function MARAUDER.hitTiles(player, tiles, combatType, minimum, maximum, effect)
	local hit = {}
	for _, position in ipairs(tiles) do
		if effect then
			position:sendMagicEffect(effect)
		end
		for _, enemy in ipairs(enemiesOnTile(player, position)) do
			MARAUDER.hit(player, enemy, combatType, minimum, maximum)
			hit[#hit + 1] = enemy
		end
	end
	return hit
end

-- Kratki w promieniu (kwadrat) wokol pozycji.
function MARAUDER.square(center, radius)
	local tiles = {}
	for dx = -radius, radius do
		for dy = -radius, radius do
			tiles[#tiles + 1] = Position(center.x + dx, center.y + dy, center.z)
		end
	end
	return tiles
end

local DIRS = {
	[DIRECTION_NORTH or 0] = {0, -1}, [DIRECTION_EAST or 1] = {1, 0},
	[DIRECTION_SOUTH or 2] = {0, 1}, [DIRECTION_WEST or 3] = {-1, 0},
}

local function forward(player)
	local d = DIRS[player:getDirection()] or {0, 1}
	return d[1], d[2]
end

-- Linia length kratek przed postacia (zatrzymuje sie na scianie).
function MARAUDER.line(player, length)
	local dx, dy = forward(player)
	local origin = player:getPosition()
	local tiles = {}
	for i = 1, length do
		local position = Position(origin.x + dx * i, origin.y + dy * i, origin.z)
		local tile = Tile(position)
		if not tile or tile:hasProperty(CONST_PROP_BLOCKPROJECTILE) then
			break
		end
		tiles[#tiles + 1] = position
	end
	return tiles
end

-- Luk 3 kratek przed postacia (przod i dwie kratki po bokach przodu).
function MARAUDER.arc(player)
	local dx, dy = forward(player)
	local origin = player:getPosition()
	local front = Position(origin.x + dx, origin.y + dy, origin.z)
	if dx == 0 then
		return {Position(front.x - 1, front.y, front.z), front, Position(front.x + 1, front.y, front.z)}
	end
	return {Position(front.x, front.y - 1, front.z), front, Position(front.x, front.y + 1, front.z)}
end

-- Colossus: czary wrecz trafiaja tez wrogow wokol celu.
function MARAUDER.colossusSplash(player, target, combatType, minimum, maximum)
	if not MARAUDER.buff(player, "colossus") or not target then
		return
	end
	local center = target:getPosition()
	for _, enemy in ipairs(PROFESSION_SPELLS.enemiesAround(player, center, MARAUDER.colossus.splashRadius)) do
		if enemy:getId() ~= target:getId() then
			MARAUDER.hit(player, enemy, combatType, minimum, maximum, CONST_ME_GROUNDSHAKER)
		end
	end
end

-- Czar z celownikiem (Earthquake, totemy): kratka -> mana i cooldown -> ladowanie -> efekt.
function MARAUDER.aimCast(player, spellId, onTarget)
	local config = MARAUDER.aimed[spellId]
	local name = MARAUDER.spells[spellId]
	if not GROUND_FX then
		return false
	end
	GROUND_FX.requestAim(player, name, config.size, function(caster, position)
		if caster:getMana() < config.mana then
			caster:sendCancelMessage("You do not have enough mana.")
			caster:getPosition():sendMagicEffect(CONST_ME_POFF)
			return
		end
		local spell = Spell(name)
		if spell and caster:hasCondition(CONDITION_SPELLCOOLDOWN, spell:id()) then
			caster:sendCancelMessage(RETURNVALUE_YOUAREEXHAUSTED)
			return
		end
		caster:addMana(-config.mana)
		caster:addManaSpent(config.mana)
		if spell then
			local condition = Condition(CONDITION_SPELLCOOLDOWN, CONDITIONID_DEFAULT)
			condition:setParameter(CONDITION_PARAM_SUBID, spell:id())
			condition:setParameter(CONDITION_PARAM_TICKS, config.cooldown)
			caster:addCondition(condition)
		end
		local run = function(c)
			onTarget(c, position)
			return true
		end
		if CASTING and config.cast and config.cast > 0 then
			CASTING.start(caster, {spell = name, time = config.cast}, Variant(position), run)
		else
			run(caster)
		end
	end)
	return true
end

-- ------------------------------------------------------------------
-- Ancestral Ward (Chieftain) i aury
-- ------------------------------------------------------------------

function MARAUDER.wardActive(player)
	local expires = state().ward[player:getId()]
	if not expires or expires < now() then
		state().ward[player:getId()] = nil
		return false
	end
	return true
end

function MARAUDER.placeWard(player)
	state().ward[player:getId()] = now() + MARAUDER.ancestralWard.durationMs
	player:getPosition():sendMagicEffect(CONST_ME_MAGIC_RED)
	tell(player, string.format("Ancestral spirits guard you for %d seconds: %d%% of damage goes to your nearest totem, or +%d%% fire resistance without one.",
		MARAUDER.ancestralWard.durationMs / 1000, MARAUDER.value(player, 202, "redirect"), MARAUDER.value(player, 202, "fireResist")))
end

-- Rezerwacja = warunek, ktory zmniejsza maksymalna mane o procent (ticks -1: nie zapisuje sie
-- w bazie, wiec po wylogowaniu i smierci nie zostaje).
function MARAUDER.reserve(player, spellId)
	local reservation = MARAUDER.reservations[spellId]
	local condition = Condition(CONDITION_ATTRIBUTES, CONDITIONID_DEFAULT)
	condition:setParameter(CONDITION_PARAM_SUBID, reservation.subId)
	condition:setParameter(CONDITION_PARAM_TICKS, -1)
	condition:setParameter(CONDITION_PARAM_STAT_MAXMANAPOINTSPERCENT, 100 - reservation.percent)
	player:addCondition(condition)
end

function MARAUDER.unreserve(player, spellId)
	player:removeCondition(CONDITION_ATTRIBUTES, CONDITIONID_DEFAULT, MARAUDER.reservations[spellId].subId)
end

function MARAUDER.bloodRageStart(player)
	local condition = Condition(CONDITION_ATTRIBUTES, CONDITIONID_DEFAULT)
	condition:setParameter(CONDITION_PARAM_SUBID, MARAUDER.bloodRage.attackSpeedSubId)
	condition:setParameter(CONDITION_PARAM_TICKS, -1)
	condition:setParameter(CONDITION_PARAM_SKILL_FIST,
		MARAUDER.attackSpeedPoints(player, MARAUDER.value(player, 302, "attackSpeed")))
	player:addCondition(condition)
end

function MARAUDER.bloodRageStop(player)
	player:removeCondition(CONDITION_ATTRIBUTES, CONDITIONID_DEFAULT, MARAUDER.bloodRage.attackSpeedSubId)
end

-- Tick aury: placi zyciem (nigdy nie zabija), daje Rage; ponizej progu zycia gasnie.
function MARAUDER.bloodRageTick(player)
	local maxHealth = math.max(1, player:getMaxHealth())
	if player:getHealth() * 100 < maxHealth * MARAUDER.bloodRage.minLifePercent then
		tell(player, "Your Blood Rage subsides - you are too wounded.")
		return false
	end
	local cost = math.max(1, math.floor(maxHealth * MARAUDER.bloodRage.lifePercentPerTick / 100))
	player:addHealth(-math.min(cost, player:getHealth() - 1))
	MARAUDER.addRage(player, MARAUDER.bloodRage.ragePerTick, true)
	return true
end

-- ------------------------------------------------------------------
-- Totemy Chieftaina (TOTEMS)
-- ------------------------------------------------------------------

function MARAUDER.totemLimit(player)
	local points = MARAUDER.rawPoints(player, 208)
	if points >= 10 then
		return 3
	elseif points >= 1 then
		return 2
	end
	return 1
end

function MARAUDER.totemLife(owner)
	return MARAUDER.totems.lifePercent * (1 + MARAUDER.passive(owner, 205, "totemLife") / 100)
end

-- Obrazenia totemu: % obrazen broni wlasciciela, + Ancestral Bond (ogien z Pyre Keeper w haku).
function MARAUDER.totemDamage(owner, spellId, key, element)
	local minimum, maximum = MARAUDER.damageOf(owner, spellId, key, element)
	local factor = 1 + MARAUDER.passive(owner, 208, "totemDamage") / 100
	return math.floor(minimum * factor), math.floor(maximum * factor)
end

local function totemIgnite(owner, target, minimum, maximum)
	if MARAUDER.rawPoints(owner, 211) >= 1 and math.random(100) <= MARAUDER.totems.pyreIgniteChance then
		MARAUDER.ignite(owner, target, MARAUDER.averageHit(minimum, maximum))
	end
end

if TOTEMS then
	TOTEMS.define("searing", {
		name = "Searing Totem", outfit = {lookTypeEx = 1447}, group = "chieftain",
		durationMs = MARAUDER.totems.durationMs, intervalMs = MARAUDER.totems.searingIntervalMs,
		lifePercent = MARAUDER.totemLife, limit = MARAUDER.totemLimit, effect = CONST_ME_FIREAREA,
		onTick = function(totem, owner)
			local target = TOTEMS.nearestEnemy(totem, owner, MARAUDER.totems.searingRange)
			if not target then
				return
			end
			local minimum, maximum = MARAUDER.totemDamage(owner, 204, "shot", "fire")
			TOTEMS.strike(totem, owner, target, COMBAT_FIREDAMAGE, minimum, maximum, CONST_ME_FIREATTACK, CONST_ANI_FIRE)
			totemIgnite(owner, target, minimum, maximum)
		end,
	})
	TOTEMS.define("warchief", {
		name = "Warchief Totem", outfit = {lookTypeEx = 1446}, group = "chieftain",
		durationMs = MARAUDER.totems.durationMs, intervalMs = MARAUDER.totems.warchiefIntervalMs,
		lifePercent = MARAUDER.totemLife, limit = MARAUDER.totemLimit, effect = CONST_ME_GROUNDSHAKER,
		onTick = function(totem, owner)
			local enemies = PROFESSION_SPELLS.enemiesAround(owner, totem:getPosition(), 1, 1)
			totem:getPosition():sendMagicEffect(CONST_ME_GROUNDSHAKER)
			if #enemies == 0 then
				return
			end
			local minimum, maximum = MARAUDER.totemDamage(owner, 207, "damage", "physical")
			local half1, half2 = math.floor(minimum / 2), math.floor(maximum / 2)
			for _, enemy in ipairs(enemies) do
				TOTEMS.strike(totem, owner, enemy, COMBAT_PHYSICALDAMAGE, half1, half2, CONST_ME_NONE)
				TOTEMS.strike(totem, owner, enemy, COMBAT_FIREDAMAGE, half1, half2, CONST_ME_FIREAREA)
				totemIgnite(owner, enemy, half1, half2)
			end
		end,
	})
end

-- ------------------------------------------------------------------
-- Tick gracza (regeneracja z ladunkow, Berserk, Living Volcano, Colossus, szczeliny)
-- ------------------------------------------------------------------

local TICK_MS = 1000

local function tick(playerId, token)
	if state().ticker[playerId] ~= token then
		return
	end
	local player = Player(playerId)
	if not player then
		state().ticker[playerId] = nil
		return
	end
	local busy = false

	-- Indomitable: kazdy ladunek leczy Y% zycia na sekunde.
	local charges = MARAUDER.enduranceOf(player)
	if charges > 0 then
		busy = true
		local regen = MARAUDER.passive(player, 111, "regen")
		if regen > 0 then
			player:addHealth(math.max(1, math.floor(player:getMaxHealth() * regen * charges / 100)))
		end
	end

	-- Colossus: bez spowolnien.
	if MARAUDER.buff(player, "colossus") then
		busy = true
		player:removeCondition(CONDITION_PARALYZE)
	end

	-- Berserk: pali Rage coraz szybciej, konczy sie razem z Rage.
	local berserk = MARAUDER.buff(player, "berserk")
	if berserk then
		busy = true
		berserk.drain = (berserk.drain or 0) + 1
		local left = MARAUDER.setRage(player, MARAUDER.rageOf(player) - berserk.drain)
		if left <= 0 then
			MARAUDER.endBerserk(player)
		end
	end

	-- Living Volcano: erupcja co 2 s wokol postaci, bez podpalenia na sobie.
	local volcano = MARAUDER.buff(player, "volcano")
	if volcano then
		busy = true
		if now() >= (volcano.nextEruption or 0) then
			volcano.nextEruption = now() + MARAUDER.livingVolcano.eruptEveryMs
			local minimum, maximum = MARAUDER.damageOf(player, 212, "eruption", "fire")
			MARAUDER.hitTiles(player, MARAUDER.square(player:getPosition(), MARAUDER.livingVolcano.radius),
				COMBAT_FIREDAMAGE, minimum, maximum, CONST_ME_FIREAREA)
		end
		player:removeCondition(CONDITION_FIRE)
	end

	-- Plonace szczeliny (Volcanic Fissure).
	local fissure = state().fissures[playerId]
	if fissure then
		if fissure.expires < now() then
			state().fissures[playerId] = nil
		else
			busy = true
			MARAUDER.hitTiles(player, fissure.tiles, COMBAT_FIREDAMAGE, fissure.groundMin, fissure.groundMax, CONST_ME_HITBYFIRE)
		end
	end

	local buffs = state().buffs[playerId]
	if buffs and next(buffs) then
		busy = true
	end

	if busy then
		addEvent(tick, TICK_MS, playerId, token)
	else
		state().ticker[playerId] = nil
	end
end

function MARAUDER.ensureTicker(player)
	local id = player:getId()
	if state().ticker[id] then
		return
	end
	local token = {}
	state().ticker[id] = token
	addEvent(tick, TICK_MS, id, token)
end

function MARAUDER.endBerserk(player)
	MARAUDER.clearBuff(player, "berserk")
	player:removeCondition(CONDITION_ATTRIBUTES, CONDITIONID_DEFAULT, SUB.berserkSpeed)
	tell(player, "Your Berserk ends.")
end

-- ------------------------------------------------------------------
-- Pasywy (PROFESSION_SPELLS.refresh)
-- ------------------------------------------------------------------

function MARAUDER.refresh(player)
	if not MARAUDER.isMarauder(player) then
		return
	end
	-- Stone Hide: +Y% maksymalnego zycia (armour liczy hak obrazen).
	local life = math.floor(MARAUDER.passive(player, 105, "life"))
	if life > 0 then
		PROFESSION_SPELLS.setPassive(player, SUB.stoneHide, {[CONDITION_PARAM_STAT_MAXHITPOINTSPERCENT] = 100 + life})
	else
		PROFESSION_SPELLS.clearPassive(player, SUB.stoneHide)
	end
	-- Ladunki ponad nowy limit (np. po zdjeciu punktow z Iron Will) przepadaja.
	local entry = state().endurance[player:getId()]
	if entry then
		entry.charges = math.min(entry.charges, MARAUDER.maxEndurance(player))
	end
end

-- ------------------------------------------------------------------
-- Haki obrazen
-- ------------------------------------------------------------------

-- Laczny bonus armoru w % (Iron Skin, Stone Hide, Colossus).
function MARAUDER.armourBonus(player)
	local bonus = MARAUDER.passive(player, 105, "armour")
	if MARAUDER.auraActive(player, "Iron Skin") then
		bonus = bonus + MARAUDER.value(player, 102, "armour")
	end
	local colossus = MARAUDER.buff(player, "colossus")
	if colossus then
		bonus = bonus + colossus.armour
	end
	return bonus
end

-- Ile mniej obrazen daje armor wiekszy o bonus % (percent = redukcja z obecnego armoru).
local function armourFactor(percent, bonus)
	if percent <= 0 or bonus <= 0 or percent >= MARAUDER.armourReductionMax then
		return 1
	end
	local boosted = math.min(MARAUDER.armourReductionMax, percent * (1 + bonus / 100))
	return (100 - boosted) / (100 - percent)
end

-- Totem, na ktory Ancestral Ward przerzuca obrazenia (nil = brak w zasiegu).
function MARAUDER.wardTotem(player)
	if not TOTEMS then
		return nil
	end
	local entry = TOTEMS.nearest(player, MARAUDER.ancestralWard.range, "chieftain")
	return entry and TOTEMS.creature(entry) or nil
end

-- Mnoznik obrazen jednego typu dla Maraudera (wszystkie obrony).
function MARAUDER.damageFactor(player, combatType, origin)
	if combatType == COMBAT_HEALING or combatType == COMBAT_NONE then
		return 1
	end
	local factor = 1
	local physical = combatType == COMBAT_PHYSICALDAMAGE
	local elemental = MARAUDER.elements[combatType] == true
	local charges = MARAUDER.enduranceOf(player)
	if charges > 0 and (physical or elemental) then
		factor = factor * (1 - charges * MARAUDER.endurance.reductionPerCharge / 100)
	end
	local _, percent = MARAUDER.armourOf(player)
	-- Armor (z bonusami) tam, gdzie dziala: melee i dystans.
	if physical and (origin == ORIGIN_MELEE or origin == ORIGIN_RANGED) then
		factor = factor * armourFactor(percent, MARAUDER.armourBonus(player))
	end
	-- Unbreakable: X% redukcji z armoru dziala tez na zywioly.
	if elemental then
		local share = MARAUDER.passive(player, 108, "elemental")
		if share > 0 and percent > 0 then
			factor = factor * (1 - percent * share / 100 / 100)
		end
	end
	if combatType == COMBAT_FIREDAMAGE and MARAUDER.wardActive(player) and not MARAUDER.wardTotem(player) then
		factor = factor * (1 - MARAUDER.value(player, 202, "fireResist") / 100)
	end
	local immovable = MARAUDER.buff(player, "immovable")
	if immovable then
		factor = factor * (1 - (immovable.reduction + charges * MARAUDER.immovable.perChargePercent) / 100)
	end
	local berserk = MARAUDER.buff(player, "berserk")
	if berserk then
		factor = factor * (1 - berserk.reduction / 100)
	end
	-- Ancestral Guard: blisko wlasnego totemu mniej obrazen.
	local guard = MARAUDER.passive(player, 205, "reduction")
	if guard > 0 and TOTEMS and TOTEMS.nearest(player, MARAUDER.ancestralGuard.range, "chieftain") then
		factor = factor * (1 - guard / 100)
	end
	return math.max(0, factor)
end

function MARAUDER.onTakeDamage(player, attacker, primary, primaryType, secondary, secondaryType, origin)
	-- Living Volcano: nie da sie go podpalic.
	if origin == ORIGIN_CONDITION and primaryType == COMBAT_FIREDAMAGE and MARAUDER.buff(player, "volcano") then
		return 0, primaryType, secondary, secondaryType
	end
	if primary > 0 and primaryType ~= COMBAT_HEALING then
		primary = primary * MARAUDER.damageFactor(player, primaryType, origin)
	end
	if secondary > 0 and secondaryType ~= COMBAT_HEALING then
		secondary = secondary * MARAUDER.damageFactor(player, secondaryType, origin)
	end
	-- Ancestral Ward: czesc obrazen bierze najblizszy totem.
	if MARAUDER.wardActive(player) then
		local totem = MARAUDER.wardTotem(player)
		if totem then
			local share = MARAUDER.value(player, 202, "redirect") / 100
			local moved = math.floor((primary + secondary) * share)
			if moved > 0 then
				primary = primary * (1 - share)
				secondary = secondary * (1 - share)
				totem:addHealth(-moved)
				totem:getPosition():sendMagicEffect(CONST_ME_DRAWBLOOD)
			end
		end
	end
	-- Unbreakable: jeden cios nie zabierze wiecej niz Y% maksymalnego zycia.
	local cap = MARAUDER.passive(player, 108, "hitCap")
	if cap > 0 then
		local limit = math.floor(player:getMaxHealth() * cap / 100)
		local total = primary + secondary
		if total > limit and total > 0 then
			local scale = limit / total
			primary, secondary = primary * scale, secondary * scale
		end
	end
	-- Immovable: kazde trafienie daje ladunek (raz na sekunde).
	if MARAUDER.buff(player, "immovable") and primary + secondary > 0 then
		local gate = state().chargeGate[player:getId()] or 0
		if now() >= gate then
			state().chargeGate[player:getId()] = now() + MARAUDER.immovable.chargeEveryMs
			MARAUDER.addEndurance(player, 1, true)
		end
	end
	return math.floor(primary + 0.5), primaryType, math.floor(secondary + 0.5), secondaryType
end

-- Mnoznik zadawanych obrazen (wszystkie zrodla gracza; totemy maja swoje w totemDamage).
function MARAUDER.outgoingFactor(player, target, combatType, origin)
	local factor = 1
	-- Rage wzmacnia trafienia wrecz (czary maja Rage w MARAUDER.damageOf).
	local rage = MARAUDER.rageOf(player)
	if origin == ORIGIN_MELEE and rage > 0 then
		factor = factor * (1 + rage * MARAUDER.rage.damagePerRage / 100)
	end
	if rage > 0 and rage >= MARAUDER.maxRage(player) and MARAUDER.rawPoints(player, 308) >= 1 then
		factor = factor * (1 + MARAUDER.unboundFury.maxBonusPercent / 100)
	end
	local willBonus = MARAUDER.passive(player, 109, "perCharge")
	if willBonus > 0 then
		factor = factor * (1 + willBonus * MARAUDER.enduranceOf(player) / 100)
	end
	local frenzy = state().frenzy[player:getId()]
	if frenzy and frenzy.expires >= now() then
		factor = factor * (1 + frenzy.stacks * MARAUDER.frenzy.perStack / 100)
	end
	local rampage = MARAUDER.buff(player, "rampage")
	if rampage and (rampage.stacks or 0) > 0 then
		factor = factor * (1 + rampage.stacks * MARAUDER.value(player, 310, "perStack") / 100)
	end
	local berserk = MARAUDER.buff(player, "berserk")
	if berserk then
		factor = factor * (1 + berserk.damage / 100)
	end
	local mist = MARAUDER.passive(player, 311, "perTenth")
	if mist > 0 then
		local missing = 1 - player:getHealth() / math.max(1, player:getMaxHealth())
		factor = factor * (1 + mist * math.floor(missing * 10) / 100)
	end
	local bloodlust = MARAUDER.passive(player, 306, "damage")
	if bloodlust > 0 and target and target.hasCondition and target:hasCondition(CONDITION_BLEEDING) then
		factor = factor * (1 + bloodlust / 100)
	end
	if combatType == COMBAT_FIREDAMAGE then
		factor = factor * (1 + MARAUDER.passive(player, 211, "fire") / 100)
		local volcano = MARAUDER.buff(player, "volcano")
		if volcano then
			factor = factor * (1 + volcano.fire / 100)
		end
	end
	-- Ancestral Bond: slabszy, gdy stoja 2+ totemy.
	if TOTEMS and MARAUDER.rawPoints(player, 208) >= 1
			and TOTEMS.count(player, "chieftain") >= MARAUDER.ancestralBond.weakerFromTotems then
		factor = factor * (1 - MARAUDER.ancestralBond.weakerPercent / 100)
	end
	return factor
end

function MARAUDER.onDealDamage(player, target, primary, primaryType, secondary, secondaryType, origin, source)
	-- Trafienia totemow licza sie same (totemDamage) - tu tylko Pyre Keeper przez ogien.
	local fromTotem = source and source.getId and source:getId() ~= player:getId()
	if fromTotem then
		if primaryType == COMBAT_FIREDAMAGE then
			primary = primary * (1 + MARAUDER.passive(player, 211, "fire") / 100)
		end
		return primary, primaryType, secondary, secondaryType
	end
	if origin == ORIGIN_CONDITION then
		return primary, primaryType, secondary, secondaryType
	end
	-- Living Volcano: obrazenia fizyczne zamieniaja sie w ogien.
	if MARAUDER.buff(player, "volcano") then
		if primaryType == COMBAT_PHYSICALDAMAGE then primaryType = COMBAT_FIREDAMAGE end
		if secondaryType == COMBAT_PHYSICALDAMAGE then secondaryType = COMBAT_FIREDAMAGE end
	end
	primary = primary * MARAUDER.outgoingFactor(player, target, primaryType, origin)
	if secondary > 0 then
		secondary = secondary * MARAUDER.outgoingFactor(player, target, secondaryType, origin)
	end

	-- Rage: +1 za trafienie wrecz zwyklym atakiem, Red Mist: +1 za kazde trafienie (drzewko Berserkera).
	local gain = 0
	if origin == ORIGIN_MELEE then gain = gain + 1 end
	if MARAUDER.rawPoints(player, 311) >= 1 then gain = gain + 1 end
	if gain > 0 and (MARAUDER.rawPoints(player, 301) >= 1 or MARAUDER.rawPoints(player, 302) >= 1) then
		MARAUDER.addRage(player, gain, true)
	end

	-- Blazing Fury: zar za kazde trafienie, 5 zarow wybucha.
	local fury = MARAUDER.buff(player, "blazing")
	if fury then
		fury.embers = (fury.embers or 0) + 1
		if fury.embers >= MARAUDER.blazingFury.embers then
			fury.embers = 0
			local playerId = player:getId()
			addEvent(function()
				local p = Player(playerId)
				if p then MARAUDER.emberBurst(p) end
			end, 0)
		end
	end

	-- Volcanic Fissure: trafiony wrog stojacy na szczelinie wybucha (raz na sekunde).
	local fissure = state().fissures[player:getId()]
	if fissure and fissure.expires >= now() and target then
		local pos = target:getPosition()
		for _, tile in ipairs(fissure.tiles) do
			if tile.x == pos.x and tile.y == pos.y and tile.z == pos.z then
				local key = target:getId()
				local gate = state().erupted[key] or 0
				if now() >= gate then
					state().erupted[key] = now() + MARAUDER.fissure.eruptionCooldownMs
					local playerId, targetId = player:getId(), target:getId()
					addEvent(function()
						local p, t = Player(playerId), Creature(targetId)
						if p and t then
							local minimum, maximum = MARAUDER.damageOf(p, 210, "eruption", "fire")
							MARAUDER.hit(p, t, COMBAT_FIREDAMAGE, minimum, maximum, CONST_ME_FIREAREA)
						end
					end, 0)
				end
				break
			end
		end
	end
	return primary, primaryType, secondary, secondaryType
end

function MARAUDER.emberBurst(player)
	local minimum, maximum = MARAUDER.damageOf(player, 209, "burst", "fire")
	local hit = MARAUDER.hitTiles(player, MARAUDER.square(player:getPosition(), MARAUDER.blazingFury.radius),
		COMBAT_FIREDAMAGE, minimum, maximum, CONST_ME_FIREAREA)
	for _, enemy in ipairs(hit) do
		MARAUDER.ignite(player, enemy, MARAUDER.averageHit(minimum, maximum))
	end
end

function MARAUDER.onKill(player, target)
	local rampage = MARAUDER.buff(player, "rampage")
	if rampage and target and target.isMonster and target:isMonster() then
		rampage.stacks = math.min(MARAUDER.rampage.maxStacks, (rampage.stacks or 0) + 1)
		rampage.expires = rampage.expires + MARAUDER.rampage.extendMs
		local speed = Condition(CONDITION_HASTE)
		speed:setParameter(CONDITION_PARAM_TICKS, math.max(1000, rampage.expires - now()))
		speed:setParameter(CONDITION_PARAM_SPEED, rampage.stacks * MARAUDER.rampage.speedPerStack * 2)
		player:addCondition(speed)
		tell(player, string.format("Rampage: %d.", rampage.stacks))
	end
end

function MARAUDER.forget(playerId)
	for _, field in pairs(state()) do
		if type(field) == "table" then
			field[playerId] = nil
		end
	end
end

-- Stary hak (do 22.11.2026 osobny creaturescript) - teraz tylko obrony, dla zgodnosci z testami.
function MARAUDER.onHealthChange(creature, attacker, primary, primaryType, secondary, secondaryType, origin)
	local player = creature:getPlayer()
	if not player or not MARAUDER.isMarauder(player) then
		return primary, primaryType, secondary, secondaryType
	end
	return MARAUDER.onTakeDamage(player, attacker, primary, primaryType, secondary, secondaryType, origin)
end

if PROFESSION_SPELLS then
	PROFESSION_SPELLS.register({
		key = "marauder",
		vocations = MARAUDER.vocations,
		refresh = MARAUDER.refresh,
		onDealDamage = MARAUDER.onDealDamage,
		onTakeDamage = MARAUDER.onTakeDamage,
		onKill = MARAUDER.onKill,
		forget = MARAUDER.forget,
	})
end
