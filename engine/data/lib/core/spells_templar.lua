-- Czary Templara (notes/28-czary-templar.md): Inquisitor 2201-2212, Hierophant 2301-2312,
-- Guardian 2401-2412. Cala logika siedzi tu; skrypty w data/spells/scripts/templar/ wolaja tylko
-- TEMPLAR.cast(creature, variant, id). Wczytuje ten plik PROFESSION_SPELLS.loadModules.
--
--   Inquisitor (Strength, holy): Judgment - wyrok zapisuje czesc zadanych obrazen i wybucha nimi
--               w 3x3; poswiecona ziemia - kratki, ktore co sekunde bija wrogow.
--   Hierophant (Intelligence, holy): sigile - pietna na wrogach i znaki na ziemi, ktore pulsuja;
--               Mana Shield (aura na siebie) i mana jako drugi pasek zycia; totemy (TOTEMS)
--               jako wieze sigili - same nie bija.
--   Guardian   (Strength, holy/fizyczne): aury druzyny za rezerwacje many (AURAS) i przejmowanie
--               obrazen sojusznikow (hak TemplarAllyGuard, data/scripts/creaturescripts/templar_guard.lua).
--
-- Wspolna baza: lib/core/profession_spells.lua (nauka z drzewka, pasywy, haki obrazen).
-- Stan zyje w pamieci procesu (TEMPLAR.state) - po wylogowaniu, smierci i restarcie przepada.
-- Na hosta: lua5.4 tests/templar_spells.lua. Silnik: LuaJIT (Lua 5.1).

-- /reload global wykonuje ten plik ponownie - stan graczy musi przezyc podmiane tabeli.
local previous = rawget(_G, "TEMPLAR")

TEMPLAR = {
	key = "templar",
	-- Templar i jego podklasy (vocations.xml).
	vocations = {[8] = true, [31] = true, [32] = true, [33] = true},

	-- id w drzewku -> nazwa czaru (spells.xml: spellid = 10000 + id; pasywy bez wpisu)
	spells = {
		[2201] = "Smite", [2202] = "Holy Armor", [2203] = "Judgment", [2204] = "Verdict",
		[2205] = "Hallowed Ground", [2206] = "Consecrate", [2207] = "Condemn", [2208] = "Absolution",
		[2209] = "Scourge", [2210] = "Inquisition", [2211] = "Incorruptible", [2212] = "Final Judgment",
		[2301] = "Arcane Bolt", [2302] = "Mana Shield", [2303] = "Holy Totem", [2304] = "Brand of Light",
		[2305] = "Mana Tithe", [2306] = "Spirit Totem", [2307] = "Outpouring", [2308] = "Sigil of Power",
		[2309] = "Sacred Geometry", [2310] = "Divine Conduit", [2311] = "Reliquary", [2312] = "Grand Hierophant",
		[2401] = "Shield Strike", [2402] = "Guardian Aura", [2403] = "Intervene", [2404] = "Rebuke",
		[2405] = "Aura of Purity", [2406] = "Refuge", [2407] = "Aura of Vigilance", [2408] = "Aura of Resolve",
		[2409] = "Divine Guardian", [2410] = "Bastion", [2411] = "Oathkeeper", [2412] = "Unbreakable Faith",
	},
	passives = {[2205] = true, [2211] = true, [2305] = true, [2309] = true, [2311] = true, [2411] = true},

	-- Skalowanie z punktow: wartosc = base + perPoint * punkty (pary {base, perPoint} z rozpiski).
	values = {
		-- Inquisitor
		[2201] = {damage = {115, 5}, ground = {2, 0.2}},          -- Smite: % obr., s poswiecenia
		[2202] = {reduction = {10, 1}},                           -- Holy Armor: % mniej obrazen
		[2203] = {record = {20, 5}},                              -- Judgment: % zapisu
		[2204] = {damage = {100, 5}, verdict = {20, 2}},          -- Verdict: % obr., % wiecej z wyroku
		[2205] = {ground = {0, 0.3}, regen = {0.1, 0.05}},        -- Hallowed Ground: +s, % zycia/s
		[2206] = {damage = {20, 2}},                              -- Consecrate: % obr./s
		[2207] = {damage = {80, 2}, record = {25, 3}},            -- Condemn: % obr., % normalnego zapisu
		[2208] = {heal = {25, 3}, cap = {10, 2}},                 -- Absolution: % zapisu, limit % zycia
		[2209] = {damage = {110, 5}, ground = {3, 0.3}},          -- Scourge: % obr., s poswiecenia
		[2210] = {duration = {10, 1}, transfer = {20, 2}},        -- Inquisition: s, % przeniesienia
		[2211] = {dot = {0, 5}, life = {0, 1}},                   -- Incorruptible: % mniej DoT, % zycia
		[2212] = {duration = {6, 0.5}, record = {50, 5}},         -- Final Judgment: s, % zapisu
		-- Hierophant
		[2301] = {damage = {105, 5}, pulse = {30, 3}},            -- Arcane Bolt
		[2302] = {share = {20, 5}, manaPerPoint = {1.5, -0.05}},  -- Mana Shield
		[2303] = {pulse = {20, 2}},                               -- Holy Totem
		[2304] = {pulse = {25, 3}},                               -- Brand of Light
		[2305] = {mana = {0, 3}, restore = {0.1, 0.02}},          -- Mana Tithe: % maks. many, % za puls
		[2306] = {mana = {0.5, 0.1}, pulse = {15, 1.5}},          -- Spirit Totem
		[2307] = {damage = {25, 3}},                              -- Outpouring: % wydanej many na sigil
		[2308] = {discount = {10, 1}, speed = {10, 1}},           -- Sigil of Power
		[2309] = {damage = {10, 1}},                              -- Sacred Geometry: % obr./s
		[2310] = {damage = {40, 4}},                              -- Divine Conduit: % obr. za tick
		[2311] = {drain = {0, 3}, restore = {4, 0.5}},            -- Reliquary
		[2312] = {duration = {10, 1}, speed = {20, 2}, pulse = {30, 3}}, -- Grand Hierophant
		-- Guardian
		[2401] = {damage = {110, 5}, perAura = {10, 1}},          -- Shield Strike
		[2402] = {life = {5, 0.5}, redirect = {10, 1}},           -- Guardian Aura
		[2403] = {damage = {50, 5}, redirect = {20, 2}},          -- Intervene
		[2404] = {damage = {80, 5}},                              -- Rebuke
		[2405] = {resist = {5, 1}, redirected = {10, 1}},         -- Aura of Purity
		[2406] = {reduction = {20, 2}, damage = {20, 2}},         -- Refuge
		[2407] = {damage = {30, 3}},                              -- Aura of Vigilance
		[2408] = {reduction = {5, 0.5}, link = {2, 0.2}},         -- Aura of Resolve: %, s
		[2409] = {damage = {25, 3}, absorb = {30, 3}},            -- Divine Guardian
		[2410] = {damage = {25, 3}, reduction = {20, 2}},         -- Bastion
		[2411] = {reservation = {0, 3}, redirected = {0, 2}},     -- Oathkeeper
		[2412] = {duration = {6, 0.5}, reduction = {20, 2}},      -- Unbreakable Faith
	},

	-- Stat obrazen drzewka (SPELL_DAMAGE.values): pierwsze dwie cyfry id czaru.
	stats = {[22] = "strength", [23] = "intelligence", [24] = "strength"},

	-- Stale reguly (bez skalowania z punktow).
	rules = {
		loopMs = 250,                                  -- petla stanu gracza
		ground = {damage = 10, tickMs = 1000},         -- poswiecona ziemia: % obr./s
		holyArmor = {durationMs = 12000, trailMs = 3000},
		judgment = {durationMs = 8000, capMultiplier = 10, consecrateFactor = 2, radius = 1, range = 5},
		verdict = {castMs = 400},
		consecrate = {durationMs = 8000, size = 5, castMs = 600, mana = 35, cooldownMs = 12000},
		condemn = {targets = 3, range = 4, durationMs = 6000, castMs = 500},
		absolution = {manaPercent = 10},
		scourge = {length = 4},
		finalJudgment = {range = 4, castMs = 1000},
		sigils = {limit = 3, radius = 1, pulseMs = 1000},
		arcaneBolt = {delayMs = 1500, castMs = 600},
		manaShield = {sigilOfPowerFactor = 0.75},
		holyTotem = {durationMs = 20000, intervalMs = 2000, range = 5, pulses = 3, mana = 30,
			cooldownMs = 10000, castMs = 600, lifePercent = 20, lookTypeEx = 1447},
		brand = {durationMs = 10000, max = 2, leapRange = 3, castMs = 500},
		spiritTotem = {durationMs = 20000, intervalMs = 2000, range = 5, brandMs = 4000, mana = 35,
			cooldownMs = 15000, castMs = 600, lifePercent = 20, lookTypeEx = 1447},
		outpouring = {manaPercent = 20, castMs = 400},
		sigilOfPower = {durationMs = 12000, radius = 1, castMs = 500},
		sacredGeometry = {linkRange = 5, extraTotemAt = 5, tickMs = 1000},
		divineConduit = {tickMs = 500, ticks = 6, mana = 12, rampPerTick = 10, range = 6},
		reliquary = {manaPercent = 15, cooldownMs = 60000},
		grandHierophant = {pulses = 3, extraSigils = 2, extraTotems = 1, castMs = 1000},
		totems = {limit = 1},
		aura = {range = 4, reservations = {[2402] = 25, [2405] = 25, [2407] = 30, [2408] = 20},
			vigilanceEveryTicks = 2, vigilanceRange = 7},
		redirect = {permanentCap = 60},
		resolve = {below = 50, linkBelow = 35, cooldownMs = 20000},
		intervene = {range = 6, durationMs = 8000, braceMs = 4000},
		rebuke = {range = 4, castMs = 400},
		refuge = {radius = 2, durationMs = 6000, castMs = 500},
		divineGuardian = {durationMs = 10000, shatterPercent = 15, mana = 30, cooldownMs = 15000, range = 7},
		bastion = {durationMs = 8000, castMs = 500},
		oathkeeper = {rangeAt5 = 1, rangeAt10 = 2},
		unbreakable = {rangeBonus = 2},
	},

	-- Aury Guardiana (druzynowe, za rezerwacje many) i Mana Shield (na siebie, bez kosztu).
	guardianAuras = {[2402] = "Guardian Aura", [2405] = "Aura of Purity", [2407] = "Aura of Vigilance",
		[2408] = "Aura of Resolve"},
	-- Wspolna rezerwacja aur Guardiana: jeden warunek z suma (warunki procentowe many mnoza sie
	-- ze soba, wiec 25% + 25% w dwoch warunkach dawaloby 43,75%, a nie 50%).
	reserveSlot = 2402,

	-- Zywioly dla Aura of Purity ("elemental resistances").
	elements = {},

	effects = {
		ground = CONST_ME_HOLYDAMAGE,       -- poswiecona kratka
		judged = CONST_ME_YELLOW_RINGS,     -- wyrok nad celem (co sekunde)
		detonate = CONST_ME_HOLYAREA,
		wave = CONST_ME_HOLYDAMAGE,
		sigil = CONST_ME_PURPLEENERGY,      -- puls sigilu
		brand = CONST_ME_MAGIC_BLUE,
		beam = CONST_ANI_HOLY,              -- promien Sacred Geometry i Divine Conduit
		bolt = CONST_ANI_SMALLHOLY,
		guard = CONST_ME_BLOCKHIT,          -- przejete obrazenia, tarcze
		aura = CONST_ME_YELLOW_RINGS,
		vigilance = CONST_ANI_HOLY,
	},

	-- Komunikaty dla gracza (po angielsku).
	text = {
		noJudgment = "You have no Judgment to absolve.",
		noSigils = "You have no sigils.",
		noAura = "Bastion needs an active aura.",
		reserved = "You do not have enough unreserved mana for this aura.",
		noMana = "You do not have enough mana.",
		noAlly = "Click yourself or a member of your party.",
		outOfReach = "Your target is out of reach.",
		noRoom = "There is no room next to your ally.",
	},
}

local T = TEMPLAR
local R = T.rules

for _, name in ipairs({"COMBAT_FIREDAMAGE", "COMBAT_ENERGYDAMAGE", "COMBAT_EARTHDAMAGE", "COMBAT_ICEDAMAGE",
		"COMBAT_HOLYDAMAGE", "COMBAT_DEATHDAMAGE"}) do
	local value = rawget(_G, name)
	if value then
		T.elements[value] = true
	end
end

T.state = type(previous) == "table" and previous.state or {}
local S = T.state
for _, field in ipairs({
	"loops", "nextSecond", "ground", "holyArmor", "judgment", "condemned", "final", "inquisition",
	"sigils", "sigilOfPower", "grand", "reliquary", "conduit", "geometryAt",
	"lifeBuff", "watched", "vigilance", "intervene", "brace", "refuge", "resolveLink", "resolveCd",
	"divine", "divineOn", "bastion", "unbreakable",
}) do
	S[field] = S[field] or {}
end

local function now()
	return os.mtime()
end

local function tell(player, text)
	if player and player.sendTextMessage then
		player:sendTextMessage(MESSAGE_STATUS_SMALL, text)
	end
end

local function distance(a, b)
	if not a or not b or a.z ~= b.z then
		return math.huge
	end
	return math.max(math.abs(a.x - b.x), math.abs(a.y - b.y))
end
T.distance = distance

local function posKey(pos)
	return pos.x .. ":" .. pos.y .. ":" .. pos.z
end

local function newPosition(x, y, z)
	return Position(x, y, z)
end

local function effect(pos, id)
	if pos and id then
		pos:sendMagicEffect(id)
	end
end

-- Napis SMITE! (lib/core/text_effects.lua wczytuje sie po modulach profesji - bierzemy go w locie).
local function smiteEffect()
	return TEXT_EFFECTS and TEXT_EFFECTS.smite or CONST_ME_HOLYDAMAGE
end

local function alive(creature)
	return creature ~= nil and (not creature.isRemoved or not creature:isRemoved()) and creature:getHealth() > 0
end

-- ------------------------------------------------------------------
-- Punkty, liczby, obrazenia
-- ------------------------------------------------------------------

function T.isTemplar(player)
	local vocation = player and player.getVocation and player:getVocation()
	return vocation ~= nil and T.vocations[vocation:getId()] == true
end

-- Surowe punkty (0..10). Czar aktywny rzuca sie dopiero od 1 punktu (bramka w onSpellCheck),
-- wiec przy rzucaniu liczymy najmniej 1; pasyw z 0 punktami nie dziala.
function T.rawPoints(player, id)
	return PROFESSION_SPELLS.points(player, id)
end

function T.points(player, id)
	return math.max(1, math.min(SPELL_TREE and SPELL_TREE.maxPoints or 10, T.rawPoints(player, id)))
end

function T.value(player, id, key, points)
	local pair = T.values[id][key]
	return pair[1] + pair[2] * (points or T.points(player, id))
end

-- Wartosc pasywu: nil, gdy pasyw nie ma punktow.
function T.passive(player, id, key)
	local points = T.rawPoints(player, id)
	if points < 1 then
		return nil
	end
	return T.value(player, id, key, math.min(SPELL_TREE and SPELL_TREE.maxPoints or 10, points))
end

function T.statOf(id)
	return T.stats[math.floor(id / 100)] or "strength"
end

-- Przedzial obrazen: percent % "obrazen broni" ze statu drzewka (wartosci ujemne) minus flat.
function T.range(player, stat, element, percent, flat)
	local minimum, maximum = SPELL_DAMAGE.values(player, stat, element)
	flat = math.floor(flat or 0)
	return math.floor(minimum * percent / 100) - flat, math.floor(maximum * percent / 100) - flat
end

function T.damage(player, id, key, element, flat)
	return T.range(player, T.statOf(id), element or "holy", T.value(player, id, key), flat)
end

-- Trafienie jednego celu (origin spell - widza je haki onDealDamage, wiec Judgment zapisuje).
function T.hit(player, target, combatType, minimum, maximum, effectId, origin)
	if not target or minimum >= 0 and maximum >= 0 then
		return false
	end
	return doTargetCombat(player:getId(), target, combatType, minimum, maximum, effectId or CONST_ME_NONE,
		origin or ORIGIN_SPELL)
end

function T.holy(player, target, minimum, maximum, effectId)
	return T.hit(player, target, COMBAT_HOLYDAMAGE, minimum, maximum, effectId)
end

function T.enemiesAround(player, pos, radius)
	return PROFESSION_SPELLS.enemiesAround(player, pos, radius, radius)
end

-- Wrogowie stojacy dokladnie na kratce.
function T.enemiesOn(player, pos)
	return PROFESSION_SPELLS.enemiesAround(player, pos, 0, 0)
end

-- Gracz i czlonkowie jego druzyny w zasiegu (to samo pietro). range nil = bez limitu odleglosci.
function T.allies(player, range)
	local result = {player}
	local party = player.getParty and player:getParty()
	if not party then
		return result
	end
	local origin = player:getPosition()
	local members = party:getMembers() or {}
	members[#members + 1] = party:getLeader()
	local seen = {[player:getId()] = true}
	for _, member in ipairs(members) do
		if member and not seen[member:getId()] then
			seen[member:getId()] = true
			if not range or distance(origin, member:getPosition()) <= range then
				result[#result + 1] = member
			end
		end
	end
	return result
end

function T.isAlly(player, other)
	if not other or not other.getId then
		return false
	end
	if other:getId() == player:getId() then
		return true
	end
	local party = player.getParty and player:getParty()
	return party ~= nil and other.getParty ~= nil and other:getParty() == party
end

-- Kratki w linii (Bresenham) od a do b, bez a.
function T.line(a, b)
	local result = {}
	local x, y = a.x, a.y
	local dx, dy = math.abs(b.x - a.x), math.abs(b.y - a.y)
	local sx, sy = a.x < b.x and 1 or -1, a.y < b.y and 1 or -1
	local err = dx - dy
	while x ~= b.x or y ~= b.y do
		local e2 = 2 * err
		if e2 > -dy then
			err = err - dy
			x = x + sx
		end
		if e2 < dx then
			err = err + dx
			y = y + sy
		end
		result[#result + 1] = newPosition(x, y, a.z)
	end
	return result
end

local DIRECTIONS = {[0] = {0, -1}, [1] = {1, 0}, [2] = {0, 1}, [3] = {-1, 0}}

-- Kratki przed postacia: widths[d] = szerokosc rzedu w odleglosci d (1, 3, 3 = fala Verdict).
function T.frontTiles(player, widths)
	local origin = player:getPosition()
	local dir = DIRECTIONS[player:getDirection()] or DIRECTIONS[2]
	local result = {}
	for d, width in ipairs(widths) do
		local half = math.floor(width / 2)
		for side = -half, half do
			local x = origin.x + dir[1] * d + (dir[2] ~= 0 and side or 0)
			local y = origin.y + dir[2] * d + (dir[1] ~= 0 and side or 0)
			result[#result + 1] = newPosition(x, y, origin.z)
		end
	end
	return result
end

local function walkable(pos)
	local tile = Tile(pos)
	if not tile or not tile:getGround() then
		return false
	end
	if tile:hasProperty(CONST_PROP_BLOCKSOLID) then
		return false
	end
	return true
end
T.walkable = walkable

-- ------------------------------------------------------------------
-- Mana, cooldown, celownik
-- ------------------------------------------------------------------

-- Gracz stoi na swoim Sigil of Power (3x3).
function T.sigilOfPowerOf(player)
	local entry = S.sigilOfPower[player:getId()]
	if not entry or entry.expires <= now() then
		S.sigilOfPower[player:getId()] = nil
		return nil
	end
	if distance(player:getPosition(), entry.pos) > R.sigilOfPower.radius then
		return nil
	end
	return entry
end

-- Mana placona przez skrypt (czary z celownikiem i kosztem liczonym w locie maja mana="0"
-- w spells.xml). Sigil of Power obniza koszt.
function T.payMana(player, cost)
	cost = math.floor(cost)
	local sop = T.sigilOfPowerOf(player)
	if sop then
		cost = math.floor(cost * (100 - sop.discount) / 100)
	end
	if player:getMana() < cost then
		player:sendCancelMessage(T.text.noMana)
		effect(player:getPosition(), CONST_ME_POFF)
		return false
	end
	if cost > 0 then
		player:addMana(-cost)
		player:addManaSpent(cost)
	end
	return true
end

-- Cooldown nakladany recznie (po kliknieciu w celowniku) - ten sam warunek, ktory sprawdza silnik.
function T.cooldown(player, id, ms)
	local condition = Condition(CONDITION_SPELLCOOLDOWN, CONDITIONID_DEFAULT)
	condition:setParameter(CONDITION_PARAM_SUBID, PROFESSION_SPELLS.spellIdOf(id))
	condition:setParameter(CONDITION_PARAM_TICKS, ms)
	player:addCondition(condition)
end

local function spellMana(id)
	if type(Spell) ~= "function" and type(Spell) ~= "table" then
		return 0
	end
	local ok, spell = pcall(Spell, T.spells[id])
	if not ok or not spell then
		return 0
	end
	return spell:mana() or 0
end

-- Wspolny koniec kazdego czaru, ktory naprawde zadzialal: zwrot many z Sigil of Power (gdy
-- koszt zdjal silnik z spells.xml) i znak Grand Hierophanta w miejscu celu.
function T.finish(player, id, targetPos, manualCost)
	if not manualCost then
		local sop = T.sigilOfPowerOf(player)
		local mana = spellMana(id)
		if sop and mana > 0 then
			local refund = math.floor(mana * sop.discount / 100)
			if refund > 0 then
				player:addMana(refund)
			end
		end
	end
	if id ~= 2312 and T.grandOf(player) then
		T.inscribe(player, targetPos or player:getPosition(), {
			spell = 2312, pulses = R.grandHierophant.pulses, percent = T.grandOf(player).pulse,
		})
	end
	T.wake(player)
	return true
end

-- Czas rzucania (lib/core/casting.lua): bez CASTING od razu.
local function cast(player, name, ms, variant, fn)
	if not CASTING or not ms or ms <= 0 then
		return fn(player, variant)
	end
	return CASTING.start(player, {spell = name, time = ms}, variant, fn)
end
T.castWithTime = cast

-- Celownik na kratke (GROUND_FX). Bez modulu - kratka rzucajacego.
local function aim(player, id, size, fn)
	if not GROUND_FX or not GROUND_FX.requestAim then
		fn(player, player:getPosition())
		return true
	end
	GROUND_FX.requestAim(player, T.spells[id], size, fn)
	return true
end
T.aim = aim

-- Sojusznik albo sam gracz na kliknietej kratce.
function T.allyOnTile(player, position)
	local tile = Tile(position)
	for _, creature in ipairs(tile and tile:getCreatures() or {}) do
		if creature:isPlayer() and T.isAlly(player, creature) then
			return creature
		end
	end
	return nil
end

-- ------------------------------------------------------------------
-- Inquisitor: poswiecona ziemia
-- ------------------------------------------------------------------

-- Poswieca kratke na durationMs (+ Hallowed Ground). Jeden stan na kratke: nowe poswiecenie
-- odswieza czas, mocniejsze (Consecrate) podnosi obrazenia.
function T.consecrate(player, pos, durationMs, percent, consecrateArea)
	if not walkable(pos) then
		return false
	end
	local tile = Tile(pos)
	if tile and tile:hasFlag(TILESTATE_PROTECTIONZONE) then
		return false
	end
	local id = player:getId()
	local bonus = T.passive(player, 2205, "ground") or 0
	local expires = now() + math.floor(durationMs + bonus * 1000)
	local tiles = S.ground[id] or {}
	S.ground[id] = tiles
	local key = posKey(pos)
	local entry = tiles[key]
	if not entry or entry.expires <= now() then
		entry = {pos = newPosition(pos.x, pos.y, pos.z), expires = expires, percent = percent or R.ground.damage}
		tiles[key] = entry
	else
		entry.expires = math.max(entry.expires, expires)
		entry.percent = math.max(entry.percent, percent or R.ground.damage)
	end
	if consecrateArea then
		entry.consecrateUntil = math.max(entry.consecrateUntil or 0, expires)
	end
	effect(entry.pos, T.effects.ground)
	T.wake(player)
	return true
end

function T.groundAt(ownerId, pos)
	local tiles = pos and S.ground[ownerId]
	local entry = tiles and tiles[posKey(pos)]
	if entry and entry.expires > now() then
		return entry
	end
	return nil
end

function T.onOwnGround(player)
	return T.groundAt(player:getId(), player:getPosition()) ~= nil
end

local function groundTick(player)
	local id = player:getId()
	local tiles = S.ground[id]
	if not tiles then
		return
	end
	local t = now()
	local any = false
	for key, entry in pairs(tiles) do
		if entry.expires <= t then
			tiles[key] = nil
		else
			any = true
			local enemies = T.enemiesOn(player, entry.pos)
			if #enemies > 0 then
				local minimum, maximum = T.range(player, "strength", "holy", entry.percent)
				for _, enemy in ipairs(enemies) do
					T.holy(player, enemy, minimum, maximum)
				end
			end
			effect(entry.pos, T.effects.ground)
		end
	end
	if not any then
		S.ground[id] = nil
	end
end

-- ------------------------------------------------------------------
-- Inquisitor: Judgment
-- ------------------------------------------------------------------

function T.judgmentCap(player)
	local _, maximum = SPELL_DAMAGE.range(player, "strength", "holy")
	return math.max(1, maximum) * R.judgment.capMultiplier
end

function T.judgmentOf(player)
	return S.judgment[player:getId()]
end

-- Naklada wyrok (zastepuje poprzedni - stary wybucha). record = zapis na start (Inquisition).
function T.judge(player, target, record, quiet)
	local id = player:getId()
	local old = S.judgment[id]
	if old and old.cid == target:getId() and old.expires > now() then
		-- ten sam cel: wyrok trwa dalej z dotychczasowym zapisem, czas od nowa
		old.expires = now() + R.judgment.durationMs
		old.record = math.min(old.cap, old.record + (record or 0))
		effect(target:getPosition(), T.effects.judged)
		T.wake(player)
		return old
	end
	if old then
		T.detonateJudgment(player, 0)
	end
	S.judgment[id] = {
		cid = target:getId(), pos = target:getPosition(), record = record or 0,
		expires = now() + R.judgment.durationMs, rate = T.value(player, 2203, "record"),
		cap = T.judgmentCap(player), nextEffect = 0,
	}
	effect(target:getPosition(), T.effects.judged)
	if not quiet then
		tell(player, string.format("Judgment is passed on %s.", target:getName()))
	end
	T.wake(player)
	return S.judgment[id]
end

-- Czy wrog stoi na kratce Consecrate gracza (podwojny zapis).
local function onConsecrate(ownerId, target)
	local entry = T.groundAt(ownerId, target:getPosition())
	return entry ~= nil and (entry.consecrateUntil or 0) > now()
end

local function addRecord(entry, amount)
	entry.record = math.min(entry.cap, entry.record + amount)
end

-- Zapis obrazen: zwykly wyrok, Condemn (czesc zapisu do wyroku) i Final Judgment.
function T.record(player, target, amount)
	if T.detonating or amount <= 0 or not target then
		return
	end
	local id, tid = player:getId(), target:getId()
	local factor = onConsecrate(id, target) and R.judgment.consecrateFactor or 1
	local judgment = S.judgment[id]
	if judgment and judgment.expires > now() then
		if judgment.cid == tid then
			addRecord(judgment, amount * judgment.rate / 100 * factor)
		else
			local condemned = S.condemned[id]
			local entry = condemned and condemned.targets[tid]
			if entry and entry > now() then
				addRecord(judgment, amount * judgment.rate / 100 * condemned.rate / 100 * factor)
			end
		end
	end
	local final = S.final[id]
	local entry = final and final.targets[tid]
	if entry and final.expires > now() then
		addRecord(entry, amount * final.rate / 100 * factor)
	end
end

-- Wybuch wyroku: zapis (x bonus) jako holy w celu i wrogach wokol (3x3). Zwraca liste
-- trafionych i kwote. Wyrok znika.
function T.detonate(player, entry, bonusPercent, keepEntry)
	local id = player:getId()
	if not keepEntry and S.judgment[id] == entry then
		S.judgment[id] = nil
	end
	local amount = math.floor(entry.record * (1 + (bonusPercent or 0) / 100))
	local target = Creature(entry.cid)
	local center = alive(target) and target:getPosition() or entry.pos
	if amount < 1 then
		effect(center, CONST_ME_POFF)
		return {}, 0
	end
	local hit = T.enemiesAround(player, center, R.judgment.radius)
	T.detonating = true
	for _, enemy in ipairs(hit) do
		-- w onKill cel jeszcze stoi na mapie z 0 zycia - nie bijemy go drugi raz
		if alive(enemy) then
			local ok, err = pcall(T.holy, player, enemy, -amount, -amount)
			if not ok then
				print("[TEMPLAR] detonate: " .. tostring(err))
			end
		end
	end
	T.detonating = false
	effect(center, T.effects.detonate)
	effect(center, smiteEffect())
	tell(player, string.format("Judgment detonates for %d.", amount))
	return hit, amount
end

-- Inquisition: po wybuchu najgrubszy zywy wrog z wybuchu dostaje nowy wyrok z czescia obrazen.
local function inquisition(player, hit, amount)
	local active = S.inquisition[player:getId()]
	if not active or active.expires <= now() or amount < 1 then
		return
	end
	local best
	for _, enemy in ipairs(hit) do
		local creature = Creature(enemy:getId())
		if alive(creature) and (not best or creature:getHealth() > best:getHealth()) then
			best = creature
		end
	end
	if best then
		T.judge(player, best, math.floor(amount * active.transfer / 100), true)
		tell(player, string.format("Inquisition: Judgment passes to %s.", best:getName()))
	end
end

function T.detonateJudgment(player, bonusPercent)
	local entry = S.judgment[player:getId()]
	if not entry then
		return false
	end
	local hit, amount = T.detonate(player, entry, bonusPercent)
	inquisition(player, hit, amount)
	return true
end

local function judgmentTick(player)
	local id = player:getId()
	local entry = S.judgment[id]
	local t = now()
	if entry then
		local target = Creature(entry.cid)
		if alive(target) then
			entry.pos = target:getPosition()
		end
		if not alive(target) or entry.expires <= t then
			T.detonateJudgment(player, 0)
		elseif t >= entry.nextEffect then
			entry.nextEffect = t + 1000
			effect(entry.pos, T.effects.judged)
		end
	end
	local final = S.final[id]
	if final then
		for cid, target in pairs(final.targets) do
			local creature = Creature(cid)
			if alive(creature) then
				target.pos = creature:getPosition()
			end
		end
		if final.expires <= t then
			S.final[id] = nil
			local best, bestAmount = nil, 0
			for _, target in pairs(final.targets) do
				local hit, amount = T.detonate(player, target, 0, true)
				if amount > bestAmount then
					best, bestAmount = hit, amount
				end
			end
			if best then
				inquisition(player, best, bestAmount)
			end
		end
	end
	local condemned = S.condemned[id]
	if condemned then
		local any = false
		for cid, expires in pairs(condemned.targets) do
			if expires <= t then
				condemned.targets[cid] = nil
			else
				any = true
			end
		end
		if not any then
			S.condemned[id] = nil
		end
	end
end

-- ------------------------------------------------------------------
-- Hierophant: sigile (pietna na wrogach, znaki na ziemi)
-- ------------------------------------------------------------------
-- Wpis sigilu: {kind = "brand" | "sigil" | "fading", spell, cid (pietno), pos, expires,
-- pulsesLeft (nil = do konca czasu), percent, nextPulse, counted (liczy sie do limitu)}.

function T.grandOf(player)
	local entry = S.grand[player:getId()]
	if entry and entry.expires > now() then
		return entry
	end
	S.grand[player:getId()] = nil
	return nil
end

function T.sigilsOf(player)
	return S.sigils[player:getId()] or {}
end

function T.sigilLimit(player)
	return R.sigils.limit + (T.grandOf(player) and R.grandHierophant.extraSigils or 0)
end

-- Szybkosc pulsow: Sigil of Power (stojac na nim) i Grand Hierophant, jak "increased" w PoE.
function T.pulseSpeed(player)
	local percent = 0
	local sop = T.sigilOfPowerOf(player)
	if sop then
		percent = percent + sop.speed
	end
	local grand = T.grandOf(player)
	if grand then
		percent = percent + grand.speed
	end
	return 1 + percent / 100
end

local function removeSigil(player, entry)
	local list = S.sigils[player:getId()]
	if not list then
		return
	end
	for i = #list, 1, -1 do
		if list[i] == entry then
			table.remove(list, i)
		end
	end
	if #list == 0 then
		S.sigils[player:getId()] = nil
	end
end

local function addSigil(player, entry)
	local id = player:getId()
	local list = S.sigils[id] or {}
	S.sigils[id] = list
	if entry.counted then
		local counted = {}
		for _, other in ipairs(list) do
			if other.counted then
				counted[#counted + 1] = other
			end
		end
		local limit = T.sigilLimit(player)
		local i = 1
		while #counted - (i - 1) >= limit do
			removeSigil(player, counted[i])
			i = i + 1
		end
		list = S.sigils[id] or {}
		S.sigils[id] = list
	end
	list[#list + 1] = entry
	T.wake(player)
	return entry
end

function T.brandOn(player, cid, spell)
	for _, entry in ipairs(T.sigilsOf(player)) do
		if entry.kind == "brand" and entry.cid == cid and (not spell or entry.spell == spell) then
			return entry
		end
	end
	return nil
end

-- Pietno na wrogu: idzie za nim, pulsuje co sekunde 3x3, po smierci przeskakuje.
-- opts: counted (domyslnie tak), max (najwiecej pietn tego czaru naraz).
function T.brand(player, target, spell, durationMs, percent, opts)
	opts = opts or {}
	local existing = T.brandOn(player, target:getId(), spell)
	if existing then
		existing.expires = now() + durationMs
		existing.percent = percent
		return existing
	end
	if opts.max then
		local same = {}
		for _, entry in ipairs(T.sigilsOf(player)) do
			if entry.kind == "brand" and entry.spell == spell then
				same[#same + 1] = entry
			end
		end
		for i = 1, #same - opts.max + 1 do
			removeSigil(player, same[i])
		end
	end
	effect(target:getPosition(), T.effects.brand)
	return addSigil(player, {
		kind = "brand", spell = spell, cid = target:getId(), pos = target:getPosition(),
		expires = now() + durationMs, percent = percent, nextPulse = now() + R.sigils.pulseMs,
		counted = opts.counted ~= false,
	})
end

-- Znak na ziemi: pulses pulsow (co sekunde) albo do konca durationMs.
function T.inscribe(player, pos, opts)
	local pulses = opts.pulses or 3
	effect(pos, T.effects.sigil)
	return addSigil(player, {
		kind = opts.kind or "sigil", spell = opts.spell, cid = opts.cid, pos = newPosition(pos.x, pos.y, pos.z),
		expires = now() + (opts.durationMs or (pulses + 1) * R.sigils.pulseMs * 2),
		pulsesLeft = pulses, percent = opts.percent,
		nextPulse = now() + (opts.delayMs or R.sigils.pulseMs),
		counted = opts.counted ~= false,
	})
end

local function sigilCenter(entry)
	if entry.cid then
		local creature = Creature(entry.cid)
		if alive(creature) then
			entry.pos = creature:getPosition()
		end
	end
	return entry.pos
end

-- Puls sigilu: percent % obrazen broni (Intelligence) + flat w 3x3. Mana Tithe oddaje mane,
-- gdy puls trafil choc jednego wroga. Zwraca liczbe trafionych.
function T.pulse(player, entry, flat)
	local center = sigilCenter(entry)
	local enemies = T.enemiesAround(player, center, R.sigils.radius)
	effect(center, T.effects.sigil)
	if #enemies == 0 then
		return 0
	end
	local minimum, maximum = T.range(player, "intelligence", "holy", entry.percent or 0, flat)
	for _, enemy in ipairs(enemies) do
		T.holy(player, enemy, minimum, maximum)
	end
	local restore = T.passive(player, 2305, "restore")
	if restore then
		local mana = math.max(1, math.floor(player:getMaxMana() * restore / 100))
		player:addMana(mana)
	end
	return #enemies
end

-- Wszystkie sigile pulsuja naraz (Outpouring); flat = dodatkowe obrazenia na sigil.
function T.pulseAll(player, flat, filter)
	local count = 0
	local list = {}
	for _, entry in ipairs(T.sigilsOf(player)) do
		list[#list + 1] = entry
	end
	for _, entry in ipairs(list) do
		if not filter or filter(entry) then
			T.pulse(player, entry, flat)
			count = count + 1
		end
	end
	return count
end

local function leap(player, entry)
	local enemies = T.enemiesAround(player, entry.pos, R.brand.leapRange)
	local best, bestDistance
	for _, enemy in ipairs(enemies) do
		local d = distance(entry.pos, enemy:getPosition())
		if not T.brandOn(player, enemy:getId(), entry.spell) and (not bestDistance or d < bestDistance) then
			best, bestDistance = enemy, d
		end
	end
	if not best then
		return false
	end
	entry.cid = best:getId()
	entry.pos = best:getPosition()
	effect(entry.pos, T.effects.brand)
	return true
end

local function sigilTick(player)
	local list = S.sigils[player:getId()]
	if not list then
		return
	end
	local t = now()
	local speed = T.pulseSpeed(player)
	local snapshot = {}
	for _, entry in ipairs(list) do
		snapshot[#snapshot + 1] = entry
	end
	for _, entry in ipairs(snapshot) do
		local remove = entry.expires <= t
		if not remove and entry.kind == "brand" and not alive(Creature(entry.cid)) then
			remove = not leap(player, entry)
		end
		if not remove and t >= entry.nextPulse then
			T.pulse(player, entry)
			entry.nextPulse = t + math.floor(R.sigils.pulseMs / speed)
			if entry.pulsesLeft then
				entry.pulsesLeft = entry.pulsesLeft - 1
				remove = entry.pulsesLeft <= 0
			end
		end
		if remove then
			removeSigil(player, entry)
		end
	end
end

-- ------------------------------------------------------------------
-- Hierophant: totemy (wieze sigili, wspolny TOTEMS)
-- ------------------------------------------------------------------

function T.totemLimit(owner)
	local limit = R.totems.limit
	if T.rawPoints(owner, 2309) >= R.sacredGeometry.extraTotemAt then
		limit = limit + 1
	end
	if T.grandOf(owner) then
		limit = limit + R.grandHierophant.extraTotems
	end
	return limit
end

function T.defineTotems()
	if not TOTEMS or not TOTEMS.define then
		return
	end
	TOTEMS.define("holy_totem", {
		name = "Holy Totem", outfit = {lookTypeEx = R.holyTotem.lookTypeEx},
		durationMs = R.holyTotem.durationMs, intervalMs = R.holyTotem.intervalMs,
		lifePercent = R.holyTotem.lifePercent, group = "hierophant", effect = CONST_ME_HOLYAREA,
		limit = function(owner) return T.totemLimit(owner) end,
		-- co 2 s znak (3 pulsy) pod najblizszym wrogiem w 5 kratkach; totem sam nie bije
		onTick = function(totem, owner, entry)
			local enemy = TOTEMS.nearestEnemy(totem, owner, R.holyTotem.range)
			if enemy then
				totem:getPosition():sendDistanceEffect(enemy:getPosition(), T.effects.bolt)
				T.inscribe(owner, enemy:getPosition(), {spell = 2303, pulses = R.holyTotem.pulses,
					percent = entry.data.percent, counted = false})
			end
		end,
	})
	TOTEMS.define("spirit_totem", {
		name = "Spirit Totem", outfit = {lookTypeEx = R.spiritTotem.lookTypeEx},
		durationMs = R.spiritTotem.durationMs, intervalMs = R.spiritTotem.intervalMs,
		lifePercent = R.spiritTotem.lifePercent, group = "hierophant", effect = CONST_ME_MAGIC_BLUE,
		limit = function(owner) return T.totemLimit(owner) end,
		-- co 2 s: mana dla Hierophanta w 5 kratkach i krotkie pietno na wrogu bez pietna
		onTick = function(totem, owner, entry)
			local pos = totem:getPosition()
			if distance(pos, owner:getPosition()) <= R.spiritTotem.range then
				owner:addMana(math.max(1, math.floor(owner:getMaxMana() * entry.data.mana / 100)))
				effect(owner:getPosition(), CONST_ME_MAGIC_BLUE)
			end
			local best, bestDistance
			for _, enemy in ipairs(T.enemiesAround(owner, pos, R.spiritTotem.range)) do
				local d = distance(pos, enemy:getPosition())
				if not T.brandOn(owner, enemy:getId()) and (not bestDistance or d < bestDistance) then
					best, bestDistance = enemy, d
				end
			end
			if best then
				pos:sendDistanceEffect(best:getPosition(), T.effects.bolt)
				T.brand(owner, best, 2306, R.spiritTotem.brandMs, entry.data.pulse, {counted = false})
			end
		end,
	})
end

-- ------------------------------------------------------------------
-- Hierophant: Sacred Geometry, Reliquary, Mana Shield
-- ------------------------------------------------------------------

-- Kotwice promieni: totemy, znaki na ziemi i wrogowie z pietnem.
function T.anchorsOf(player)
	local anchors = {}
	if TOTEMS and TOTEMS.list then
		for _, entry in ipairs(TOTEMS.list(player, "hierophant")) do
			local creature = Creature(entry.cid)
			if creature then
				anchors[#anchors + 1] = creature:getPosition()
			end
		end
	end
	for _, entry in ipairs(T.sigilsOf(player)) do
		if entry.kind == "sigil" or entry.kind == "brand" then
			anchors[#anchors + 1] = sigilCenter(entry)
		end
	end
	return anchors
end

-- Co sekunde: promien miedzy kazda para kotwic w 5 kratkach bije wrogow na swoich kratkach
-- (wrog raz na sekunde, nawet gdy stoi na kilku promieniach).
local function geometryTick(player)
	local percent = T.passive(player, 2309, "damage")
	if not percent then
		return
	end
	local anchors = T.anchorsOf(player)
	if #anchors < 2 then
		return
	end
	local hit, targets = {}, {}
	for i = 1, #anchors - 1 do
		for j = i + 1, #anchors do
			local a, b = anchors[i], anchors[j]
			local d = distance(a, b)
			if d >= 1 and d <= R.sacredGeometry.linkRange then
				a:sendDistanceEffect(b, T.effects.beam)
				local tiles = T.line(a, b)
				table.insert(tiles, 1, a)
				for _, tile in ipairs(tiles) do
					for _, enemy in ipairs(T.enemiesOn(player, tile)) do
						if not hit[enemy:getId()] then
							hit[enemy:getId()] = true
							targets[#targets + 1] = enemy
						end
					end
				end
			end
		end
	end
	if #targets > 0 then
		local minimum, maximum = T.range(player, "intelligence", "holy", percent)
		for _, enemy in ipairs(targets) do
			T.holy(player, enemy, minimum, maximum)
		end
	end
end

-- Reliquary: raz na 60 s, gdy mana spadnie ponizej 15%, wszystkie sigile gasna i oddaja mane.
function T.checkReliquary(player)
	local restore = T.passive(player, 2311, "restore")
	if not restore then
		return false
	end
	local maxMana = player:getMaxMana()
	if maxMana <= 0 or player:getMana() * 100 >= maxMana * R.reliquary.manaPercent then
		return false
	end
	local id = player:getId()
	if (S.reliquary[id] or 0) > now() then
		return false
	end
	local list = S.sigils[id]
	local count = 0
	for _, entry in ipairs(list or {}) do
		if entry.kind ~= "fading" then
			count = count + 1
			effect(sigilCenter(entry), CONST_ME_MAGIC_BLUE)
		end
	end
	if count == 0 then
		return false
	end
	S.sigils[id] = nil
	S.reliquary[id] = now() + R.reliquary.cooldownMs
	player:addMana(math.floor(maxMana * restore / 100 * count))
	tell(player, string.format("Reliquary: %d sigils collapse into mana.", count))
	return true
end

-- Mana Shield: share % obrazen schodzi z many (manaPerPoint many za punkt). Reliquary i Sigil
-- of Power obnizaja koszt. Brak many = aura gasnie. Zwraca obrazenia, ktore zostaja dla zycia.
function T.manaShield(player, total)
	if total <= 0 or not AURAS or not AURAS.isActive(player, "Mana Shield") then
		return total
	end
	local share = T.value(player, 2302, "share") / 100
	local rate = T.value(player, 2302, "manaPerPoint")
	local drain = T.passive(player, 2311, "drain")
	if drain then
		rate = rate * (1 - drain / 100)
	end
	if T.sigilOfPowerOf(player) then
		rate = rate * R.manaShield.sigilOfPowerFactor
	end
	local absorbed = math.floor(total * share)
	if absorbed <= 0 or rate <= 0 then
		return total
	end
	local mana = player:getMana()
	local cost = math.ceil(absorbed * rate)
	if cost > mana then
		absorbed = math.floor(mana / rate)
		cost = mana
	end
	if cost > 0 then
		player:addMana(-cost)
	end
	if player:getMana() <= 0 then
		AURAS.disable(player, "Mana Shield", "Your Mana Shield collapses.")
	end
	T.checkReliquary(player)
	return total - absorbed
end

-- ------------------------------------------------------------------
-- Guardian: aury druzyny, rezerwacja many
-- ------------------------------------------------------------------

local LIFE_SUBID = PROFESSION_SPELLS.subIdBase.second + 2402

local function timed(map, id)
	local entry = map[id]
	if entry and entry.expires > now() then
		return entry
	end
	map[id] = nil
	return nil
end

function T.unbreakableOf(player)
	return timed(S.unbreakable, player:getId())
end

function T.refugeOf(player)
	return timed(S.refuge, player:getId())
end

function T.bastionOf(player)
	return timed(S.bastion, player:getId())
end

-- Zasieg aur: 4 kratki, Oathkeeper +1 (5 pkt) / +2 (10 pkt), Unbreakable Faith +2.
function T.auraRange(player)
	local range = R.aura.range
	local oath = T.rawPoints(player, 2411)
	if oath >= 10 then
		range = range + R.oathkeeper.rangeAt10
	elseif oath >= 5 then
		range = range + R.oathkeeper.rangeAt5
	end
	if T.unbreakableOf(player) then
		range = range + R.unbreakable.rangeBonus
	end
	return range
end

function T.auraActive(player, id)
	return AURAS ~= nil and AURAS.isActive(player, T.guardianAuras[id] or T.spells[id])
end

-- Liczba aktywnych aur Guardiana (Shield Strike, Bastion).
function T.activeAuras(player)
	local count = 0
	for id in pairs(T.guardianAuras) do
		if T.auraActive(player, id) then
			count = count + 1
		end
	end
	return count
end

-- Rezerwacja jednej aury (% maks. many) po Oathkeeperze.
function T.reservationOf(player, id)
	local cut = T.passive(player, 2411, "reservation") or 0
	return (R.aura.reservations[id] or 0) * (1 - cut / 100)
end

function T.reservedTotal(player)
	local total = 0
	for id in pairs(T.guardianAuras) do
		if T.auraActive(player, id) then
			total = total + T.reservationOf(player, id)
		end
	end
	return total
end

-- Jeden warunek rezerwacji z suma wszystkich aktywnych aur.
function T.updateReservation(player)
	local total = T.reservedTotal(player)
	if total > 0 then
		PROFESSION_SPELLS.reserveMana(player, T.reserveSlot, math.floor(total + 0.5))
	else
		PROFESSION_SPELLS.releaseMana(player, T.reserveSlot)
	end
end

-- Hak TemplarAllyGuard na stworze (idempotentnie; wpis znika przy logowaniu/wylogowaniu).
function T.watch(creature)
	local id = creature:getId()
	if not S.watched[id] then
		creature:registerEvent("TemplarAllyGuard")
		S.watched[id] = true
	end
end

-- Czy gracz chroni teraz druzyne (aura albo krotki czar Guardiana).
function T.isGuarding(player)
	if not T.isTemplar(player) then
		return false
	end
	if T.activeAuras(player) > 0 then
		return true
	end
	local id = player:getId()
	return T.unbreakableOf(player) ~= nil or T.refugeOf(player) ~= nil or T.bastionOf(player) ~= nil
		or timed(S.intervene, id) ~= nil
end

-- Guardianowie chroniacy ofiare: czlonkowie jej druzyny (i ona sama) w zasiegu swoich aur.
function T.guardiansFor(victim)
	local result = {}
	local pos = victim:getPosition()
	for _, member in ipairs(T.allies(victim)) do
		if T.isGuarding(member) and distance(member:getPosition(), pos) <= T.auraRange(member) then
			result[#result + 1] = member
		end
	end
	return result
end

local function lifeBuffFromOther(guardianId, memberId)
	for gid, applied in pairs(S.lifeBuff) do
		if gid ~= guardianId and applied[memberId] then
			return true
		end
	end
	return false
end

-- Guardian Aura: +X% maks. zycia czlonkom w zasiegu. Warunek nakladany raz przy wejsciu
-- w zasieg i zdejmowany przy wyjsciu (ponowne nakladanie co tick obcinaloby zycie).
function T.updateLifeBuff(guardian, members)
	local gid = guardian:getId()
	local percent = math.floor(100 + T.value(guardian, 2402, "life"))
	local applied = S.lifeBuff[gid] or {}
	S.lifeBuff[gid] = applied
	local inRange = {}
	for _, member in ipairs(members) do
		local mid = member:getId()
		inRange[mid] = true
		if applied[mid] ~= percent and not lifeBuffFromOther(gid, mid) then
			PROFESSION_SPELLS.setPassive(member, LIFE_SUBID, {[CONDITION_PARAM_STAT_MAXHITPOINTSPERCENT] = percent})
			applied[mid] = percent
		end
	end
	for mid in pairs(applied) do
		if not inRange[mid] then
			local member = Player(mid)
			if member then
				PROFESSION_SPELLS.clearPassive(member, LIFE_SUBID)
			end
			applied[mid] = nil
		end
	end
end

function T.clearLifeBuff(guardianId)
	local applied = S.lifeBuff[guardianId]
	if not applied then
		return
	end
	for mid in pairs(applied) do
		local member = Player(mid)
		if member then
			PROFESSION_SPELLS.clearPassive(member, LIFE_SUBID)
		end
	end
	S.lifeBuff[guardianId] = nil
end

-- Aura of Vigilance: co 2 s promien w najblizszego wroga, ktory atakuje kogos z druzyny.
local function vigilance(guardian, members)
	local gid = guardian:getId()
	S.vigilance[gid] = (S.vigilance[gid] or 0) + 1
	if S.vigilance[gid] % R.aura.vigilanceEveryTicks ~= 1 and R.aura.vigilanceEveryTicks > 1 then
		return 0
	end
	local minimum, maximum = T.damage(guardian, 2407, "damage")
	local count = 0
	for _, member in ipairs(members) do
		local mpos = member:getPosition()
		local best, bestDistance
		for _, enemy in ipairs(T.enemiesAround(guardian, mpos, R.aura.vigilanceRange)) do
			local target = enemy.getTarget and enemy:getTarget()
			if target and target:getId() == member:getId() then
				local epos = enemy:getPosition()
				local d = distance(mpos, epos)
				if (not bestDistance or d < bestDistance) and mpos:isSightClear(epos) then
					best, bestDistance = enemy, d
				end
			end
		end
		if best then
			mpos:sendDistanceEffect(best:getPosition(), T.effects.vigilance)
			T.holy(guardian, best, minimum, maximum, CONST_ME_HOLYDAMAGE)
			count = count + 1
		end
	end
	return count
end

-- Wspolny tick aury druzyny: hak na czlonkach w zasiegu + wlasne dzialanie aury.
function T.auraTick(guardian, id)
	local members = T.allies(guardian, T.auraRange(guardian))
	for _, member in ipairs(members) do
		T.watch(member)
	end
	if id == 2402 then
		T.updateLifeBuff(guardian, members)
	elseif id == 2407 then
		vigilance(guardian, members)
	end
	return true
end

function T.toggleAura(player, id)
	local name = T.guardianAuras[id]
	if not AURAS.isActive(player, name) and T.reservedTotal(player) + T.reservationOf(player, id) > 100.0001 then
		tell(player, T.text.reserved)
		effect(player:getPosition(), CONST_ME_POFF)
		return false
	end
	return AURAS.toggle(player, name)
end

local AURA_TEXT = {
	[2402] = {"A guardian aura surrounds your party.", "Your Guardian Aura fades."},
	[2405] = {"An aura of purity wards your party.", "Your Aura of Purity fades."},
	[2407] = {"Your aura keeps vigil over your party.", "Your Aura of Vigilance fades."},
	[2408] = {"An aura of resolve steels your party.", "Your Aura of Resolve fades."},
}

function T.registerAuras()
	if not AURAS or not AURAS.register then
		return
	end
	for id, name in pairs(T.guardianAuras) do
		AURAS.register({
			name = name, tick = 1000, mana = 0,
			messageOn = AURA_TEXT[id][1], messageOff = AURA_TEXT[id][2],
			onStart = function(player)
				TEMPLAR.updateReservation(player)
				effect(player:getPosition(), TEMPLAR.effects.aura)
			end,
			onStop = function(player)
				TEMPLAR.updateReservation(player)
				if id == 2402 then
					TEMPLAR.clearLifeBuff(player:getId())
				end
			end,
			onTick = function(player)
				return TEMPLAR.auraTick(player, id)
			end,
		})
	end
	AURAS.register({
		name = "Mana Shield", tick = 1000, mana = 0,
		runeEffect = 44, -- "Mana Bubble" (lib/core/runeeffects.lua), prosba usera 24.11.2026
		messageOn = "Your mana shields you.", messageOff = "Your Mana Shield fades.",
		onStart = function(player)
			effect(player:getPosition(), CONST_ME_MAGIC_BLUE)
		end,
		-- bez many aura gasnie (rozpiska: "Turns off when your mana runs out")
		onTick = function(player)
			return player:getMana() > 0
		end,
	})
end

-- ------------------------------------------------------------------
-- Guardian: przejmowanie obrazen (hak TemplarAllyGuard)
-- ------------------------------------------------------------------

local function redirectEvent(guardianId, attackerId, combatType, amount)
	if TEMPLAR then
		TEMPLAR.applyRedirect(guardianId, attackerId, combatType, amount)
	end
end

-- Przejeta czesc trafia w Guardiana tym samym typem obrazen (jego odpornosci i haki dzialaja),
-- zdarzeniem tuz po trafieniu - nie wewnatrz haka cudzej postaci. Flaga redirecting: przejete
-- obrazenia nie przechodza dalej (dwoch Guardianow nie odbija ich miedzy soba).
function T.applyRedirect(guardianId, attackerId, combatType, amount)
	local guardian = Player(guardianId)
	if not guardian or amount < 1 then
		return
	end
	local attacker = attackerId ~= 0 and Creature(attackerId) or nil
	T.redirecting = true
	local ok, err = pcall(doTargetCombat, attacker and attackerId or 0, guardian, combatType, -amount, -amount,
		T.effects.guard, ORIGIN_SPELL)
	T.redirecting = false
	if not ok then
		print("[TEMPLAR] redirect: " .. tostring(err))
	end
end

-- Liczy przejeta kwote po Oathkeeperze, Refuge i Aura of Purity i planuje trafienie Guardiana.
function T.redirect(guardian, attacker, combatType, amount, refuge)
	local cut = T.passive(guardian, 2411, "redirected")
	if cut then
		amount = amount * (1 - cut / 100)
	end
	if refuge then
		amount = amount * (1 - refuge.reduction / 100)
	end
	if T.elements[combatType] and T.auraActive(guardian, 2405) then
		amount = amount * (1 - T.value(guardian, 2405, "redirected") / 100)
	end
	amount = math.floor(amount)
	if amount < 1 then
		return 0
	end
	addEvent(redirectEvent, 0, guardian:getId(), attacker and attacker:getId() or 0, combatType, amount)
	return amount
end

-- Ulamek obrazen ofiary, ktory przejmuje Guardian: stale zrodla (Guardian Aura + Intervene)
-- najwyzej 60%, krotkie (Refuge, link Aura of Resolve) do 100%.
function T.redirectFraction(guardian, victim)
	local gid, vid = guardian:getId(), victim:getId()
	local permanent = 0
	if T.auraActive(guardian, 2402) then
		permanent = permanent + T.value(guardian, 2402, "redirect")
	end
	local intervene = timed(S.intervene, gid)
	if intervene and intervene.ally == vid then
		permanent = permanent + intervene.redirect
	end
	local fraction = math.min(R.redirect.permanentCap, permanent)
	local refuge = T.refugeOf(guardian)
	local insideRefuge = refuge and distance(victim:getPosition(), refuge.pos) <= R.refuge.radius
	if insideRefuge then
		fraction = 100
	end
	local link = timed(S.resolveLink, vid)
	if link and link.guardian == gid then
		fraction = 100
	end
	return fraction, insideRefuge and refuge or nil
end

local function scale(primary, secondary, total, wanted)
	if total <= 0 then
		return 0, 0
	end
	return primary * wanted / total, secondary * wanted / total
end

function T.onAllyHealthChange(creature, attacker, primary, primaryType, secondary, secondaryType, origin)
	if T.redirecting or primaryType == COMBAT_HEALING or (primary <= 0 and secondary <= 0) then
		return primary, primaryType, secondary, secondaryType
	end
	local victim = creature.getPlayer and creature:getPlayer()
	if not victim then
		return primary, primaryType, secondary, secondaryType
	end
	local vid = victim:getId()
	local guardians = T.guardiansFor(victim)
	local divine = timed(S.divineOn, vid)
	if #guardians == 0 and not divine then
		return primary, primaryType, secondary, secondaryType
	end
	local health, maxHealth = victim:getHealth(), math.max(1, victim:getMaxHealth())

	-- 1. Oslabienia od aur: Purity (zywioly), Resolve (ponizej 50% zycia), Bastion (wrog spoza aury).
	local function factor(combatType)
		local purity, resolve, bastion = 0, 0, 0
		for _, guardian in ipairs(guardians) do
			if T.elements[combatType] and T.auraActive(guardian, 2405) then
				purity = math.max(purity, T.value(guardian, 2405, "resist"))
			end
			if T.auraActive(guardian, 2408) and health * 100 < maxHealth * R.resolve.below then
				resolve = math.max(resolve, T.value(guardian, 2408, "reduction"))
			end
			local bulwark = T.bastionOf(guardian)
			if bulwark and attacker and distance(attacker:getPosition(), guardian:getPosition()) > T.auraRange(guardian) then
				bastion = math.max(bastion, bulwark.reduction)
			end
		end
		return (1 - purity / 100) * (1 - resolve / 100) * (1 - bastion / 100)
	end
	primary = primary * factor(primaryType)
	secondary = secondary * factor(secondaryType)

	-- 2. Divine Guardian: pierwsze trafienie powyzej 15% maks. zycia rozbija tarcze.
	if divine and primary + secondary >= maxHealth * R.divineGuardian.shatterPercent / 100 then
		local keep = 1 - divine.absorb / 100
		primary, secondary = primary * keep, secondary * keep
		S.divineOn[vid] = nil
		local caster = Player(divine.caster)
		if caster and S.divine[divine.caster] == vid then
			S.divine[divine.caster] = nil
		end
		effect(victim:getPosition(), T.effects.guard)
		tell(victim, "Your divine shield shatters.")
	end

	-- 3. Przejecie: najmocniejszy Guardian (poza sama ofiara) bierze swoj ulamek.
	local best, bestFraction, bestRefuge = nil, 0, nil
	for _, guardian in ipairs(guardians) do
		if guardian:getId() ~= vid then
			local fraction, refuge = T.redirectFraction(guardian, victim)
			if fraction > bestFraction then
				best, bestFraction, bestRefuge = guardian, fraction, refuge
			end
		end
	end
	if best then
		local f = bestFraction / 100
		if primary > 0 then
			T.redirect(best, attacker, primaryType, primary * f, bestRefuge)
		end
		if secondary > 0 then
			T.redirect(best, attacker, secondaryType, secondary * f, bestRefuge)
		end
		primary, secondary = primary * (1 - f), secondary * (1 - f)
	end

	-- 4. Aura of Resolve: sojusznik spada ponizej 35% - Guardian bierze 100% jego obrazen przez Y s
	-- (od nastepnego trafienia; raz na 20 s na sojusznika).
	local remaining = primary + secondary
	if (health - remaining) * 100 < maxHealth * R.resolve.linkBelow and not timed(S.resolveLink, vid) then
		for _, guardian in ipairs(guardians) do
			local gid = guardian:getId()
			local key = gid .. ":" .. vid
			if gid ~= vid and T.auraActive(guardian, 2408) and (S.resolveCd[key] or 0) <= now() then
				S.resolveLink[vid] = {guardian = gid, expires = now() + math.floor(T.value(guardian, 2408, "link") * 1000)}
				S.resolveCd[key] = now() + R.resolve.cooldownMs
				effect(victim:getPosition(), T.effects.guard)
				tell(guardian, string.format("You shield %s with your resolve.", victim:getName()))
				break
			end
		end
	end

	-- 5. Unbreakable Faith: smiertelna czesc ciosu przechodzi na Guardiana.
	remaining = primary + secondary
	if remaining >= health then
		for _, guardian in ipairs(guardians) do
			if guardian:getId() ~= vid and T.unbreakableOf(guardian) then
				local keep = math.max(0, health - 1)
				local excess = remaining - keep
				local ep, es = scale(primary, secondary, remaining, excess)
				if ep > 0 then
					T.redirect(guardian, attacker, primaryType, ep)
				end
				if es > 0 then
					T.redirect(guardian, attacker, secondaryType, es)
				end
				primary, secondary = scale(primary, secondary, remaining, keep)
				effect(victim:getPosition(), CONST_ME_HOLYAREA)
				break
			end
		end
	end
	return math.max(0, math.floor(primary)), primaryType, math.max(0, math.floor(secondary)), secondaryType
end

-- ------------------------------------------------------------------
-- Haki modulu (PROFESSION_SPELLS): zadane i otrzymane obrazenia, zabicia
-- ------------------------------------------------------------------

function T.onDealDamage(player, target, primary, primaryType, secondary, secondaryType, origin, source)
	T.record(player, target, primary + secondary)
	return primary, primaryType, secondary, secondaryType
end

-- Efekty na samego Templara: Unbreakable Faith, Intervene (oslona), Holy Armor, Incorruptible,
-- na koncu Mana Shield.
function T.onTakeDamage(player, attacker, primary, primaryType, secondary, secondaryType, origin)
	local id = player:getId()
	local factor = 1
	local unbreakable = T.unbreakableOf(player)
	if unbreakable then
		factor = factor * (1 - unbreakable.reduction / 100)
	end
	local brace = timed(S.brace, id)
	if brace then
		factor = factor * (1 - brace.percent / 100)
	end
	local armor = timed(S.holyArmor, id)
	if armor and attacker and T.groundAt(id, attacker:getPosition()) then
		factor = factor * (1 - armor.reduction / 100)
	end
	if origin == ORIGIN_CONDITION and T.onOwnGround(player) then
		local dot = T.passive(player, 2211, "dot")
		if dot then
			factor = factor * (1 - dot / 100)
		end
	end
	primary, secondary = primary * factor, secondary * factor
	local total = primary + secondary
	local left = T.manaShield(player, total)
	if left < total then
		primary, secondary = scale(primary, secondary, total, left)
	end
	return primary, primaryType, secondary, secondaryType
end

function T.onKill(player, target)
	local entry = S.judgment[player:getId()]
	if entry and target and entry.cid == target:getId() then
		entry.pos = target:getPosition()
		T.detonateJudgment(player, 0)
	end
	local final = S.final[player:getId()]
	local judged = final and target and final.targets[target:getId()]
	if judged then
		judged.pos = target:getPosition()
	end
end

-- ------------------------------------------------------------------
-- Petla stanu gracza (co 250 ms, dopoki cos trwa)
-- ------------------------------------------------------------------

local function loopEvent(id, token)
	if TEMPLAR then
		TEMPLAR.loop(id, token)
	end
end

function T.wake(player)
	local id = player:getId()
	if S.loops[id] then
		return
	end
	S.loopToken = (S.loopToken or 0) + 1
	S.loops[id] = S.loopToken
	addEvent(loopEvent, R.loopMs, id, S.loopToken)
end

function T.busy(player)
	local id = player:getId()
	if S.ground[id] or S.holyArmor[id] or S.judgment[id] or S.final[id] or S.condemned[id] or S.sigils[id]
			or S.refuge[id] or S.bastion[id] or S.divine[id] or S.unbreakable[id] or S.intervene[id]
			or S.inquisition[id] or S.sigilOfPower[id] or S.grand[id] or S.brace[id] then
		return true
	end
	if TOTEMS and TOTEMS.count and T.rawPoints(player, 2309) >= 1 and TOTEMS.count(player, "hierophant") > 0 then
		return true
	end
	return false
end

local function holyArmorTick(player)
	local entry = timed(S.holyArmor, player:getId())
	if not entry then
		return
	end
	local pos = player:getPosition()
	local key = posKey(pos)
	if key ~= entry.lastKey then
		entry.lastKey = key
		T.consecrate(player, pos, R.holyArmor.trailMs)
	end
end

local CLEANSE = {"CONDITION_POISON", "CONDITION_FIRE", "CONDITION_BLEEDING", "CONDITION_PARALYZE"}

local function secondTick(player)
	local id = player:getId()
	groundTick(player)
	if T.onOwnGround(player) then
		local regen = T.passive(player, 2205, "regen")
		if regen then
			player:addHealth(math.max(1, math.floor(player:getMaxHealth() * regen / 100)))
		end
		if T.rawPoints(player, 2211) >= 1 then
			for _, name in ipairs(CLEANSE) do
				local kind = rawget(_G, name)
				if kind then
					player:removeCondition(kind, CONDITIONID_COMBAT)
				end
			end
		end
	end
	geometryTick(player)
	T.checkReliquary(player)
	-- wygasle krotkie stany znikaja tu, zeby petla nie krecila sie bez potrzeby
	timed(S.brace, id)
	timed(S.inquisition, id)
	T.grandOf(player)
	local sop = S.sigilOfPower[id]
	if sop and sop.expires <= now() then
		S.sigilOfPower[id] = nil
	end

	-- Guardian: Refuge i Bastion bija co sekunde, Divine Guardian tnie sasiadow celu.
	local refuge = T.refugeOf(player)
	if refuge then
		local minimum, maximum = T.range(player, "strength", "holy", refuge.damage)
		for _, enemy in ipairs(T.enemiesAround(player, refuge.pos, R.refuge.radius)) do
			T.holy(player, enemy, minimum, maximum)
		end
		effect(refuge.pos, CONST_ME_HOLYAREA)
	end
	local bastion = T.bastionOf(player)
	if bastion then
		local minimum, maximum = T.range(player, "strength", "holy", bastion.damage)
		for _, enemy in ipairs(T.enemiesAround(player, player:getPosition(), T.auraRange(player))) do
			T.holy(player, enemy, minimum, maximum, CONST_ME_HOLYDAMAGE)
		end
	end
	local targetId = S.divine[id]
	if targetId then
		local shield = timed(S.divineOn, targetId)
		local target = Creature(targetId)
		if not shield or shield.caster ~= id or not alive(target) then
			S.divine[id] = nil
		else
			local minimum, maximum = T.range(player, "strength", "holy", shield.damage)
			for _, enemy in ipairs(T.enemiesAround(player, target:getPosition(), 1)) do
				T.holy(player, enemy, minimum, maximum, CONST_ME_HOLYDAMAGE)
			end
		end
	end
	if refuge or bastion or T.unbreakableOf(player) or timed(S.intervene, id) then
		for _, member in ipairs(T.allies(player, T.auraRange(player))) do
			T.watch(member)
		end
	end
end

function T.loop(id, token)
	if S.loops[id] ~= token then
		return
	end
	local player = Player(id)
	if not player then
		S.loops[id] = nil
		return
	end
	local ok, err = pcall(function()
		holyArmorTick(player)
		judgmentTick(player)
		sigilTick(player)
		local t = now()
		if t >= (S.nextSecond[id] or 0) then
			S.nextSecond[id] = t + R.ground.tickMs
			secondTick(player)
		end
	end)
	if not ok then
		print("[TEMPLAR] loop: " .. tostring(err))
	end
	if T.busy(player) then
		addEvent(loopEvent, R.loopMs, id, token)
	else
		S.loops[id] = nil
	end
end

-- ------------------------------------------------------------------
-- Divine Conduit (kanal: pasek CASTING na 3 s, tick co 0,5 s)
-- ------------------------------------------------------------------

local function conduitEvent(id, token)
	if TEMPLAR then
		TEMPLAR.conduitStep(id, token)
	end
end

-- Jeden tick kanalu: 12 many, obrazenia rosnace o 10% za tick, pietna na celu pulsuja.
function T.conduitTick(player)
	local entry = S.conduit[player:getId()]
	if not entry or entry.ticks >= R.divineConduit.ticks then
		return false
	end
	local target = Creature(entry.target)
	if not alive(target) or distance(player:getPosition(), target:getPosition()) > R.divineConduit.range then
		S.conduit[player:getId()] = nil
		return false
	end
	if not T.payMana(player, R.divineConduit.mana) then
		S.conduit[player:getId()] = nil
		if CASTING and CASTING.interrupt then
			CASTING.interrupt(player, T.text.noMana)
		end
		return false
	end
	entry.ticks = entry.ticks + 1
	local percent = T.value(player, 2310, "damage") * (1 + R.divineConduit.rampPerTick * (entry.ticks - 1) / 100)
	local minimum, maximum = T.range(player, "intelligence", "holy", percent)
	player:getPosition():sendDistanceEffect(target:getPosition(), T.effects.beam)
	T.holy(player, target, minimum, maximum, CONST_ME_PURPLEENERGY)
	local tid = target:getId()
	T.pulseAll(player, 0, function(sigil)
		return sigil.kind == "brand" and sigil.cid == tid
	end)
	return true
end

function T.conduitStep(id, token)
	local entry = S.conduit[id]
	local player = Player(id)
	if not entry or entry.token ~= token or not player then
		return
	end
	local channeling = not CASTING or (CASTING.isCasting(player) and CASTING.getSpellName(player) == "Divine Conduit")
	if not channeling then
		S.conduit[id] = nil
		return
	end
	if T.conduitTick(player) and entry.ticks < R.divineConduit.ticks - (CASTING and 1 or 0) then
		addEvent(conduitEvent, R.divineConduit.tickMs, id, token)
	end
end

-- ------------------------------------------------------------------
-- Czary aktywne: TEMPLAR.casts[id](player, variant) -> true = czar poszedl
-- ------------------------------------------------------------------

T.casts = {}
local C = T.casts

local function targetOf(variant)
	local number = variant and variant.getNumber and variant:getNumber()
	local target = number and number ~= 0 and Creature(number) or nil
	return alive(target) and target or nil
end

local function selfVariant(player)
	return Variant(player:getPosition())
end

local function uniqueEnemiesOn(player, tiles, radius)
	local seen, result = {}, {}
	for _, pos in ipairs(tiles) do
		local list = radius and T.enemiesAround(player, pos, radius) or T.enemiesOn(player, pos)
		for _, enemy in ipairs(list) do
			if not seen[enemy:getId()] then
				seen[enemy:getId()] = true
				result[#result + 1] = enemy
			end
		end
	end
	return result
end

-- 2201 Smite: cios wrecz holy, kratka celu poswiecona.
C[2201] = function(player, variant)
	local target = targetOf(variant)
	if not target then
		return false
	end
	local minimum, maximum = T.damage(player, 2201, "damage")
	T.holy(player, target, minimum, maximum, smiteEffect())
	T.consecrate(player, target:getPosition(), T.value(player, 2201, "ground") * 1000)
	return T.finish(player, 2201, target:getPosition())
end

-- 2202 Holy Armor: 12 s sladu poswieconej ziemi i mniej obrazen od wrogow na niej.
C[2202] = function(player)
	S.holyArmor[player:getId()] = {expires = now() + R.holyArmor.durationMs,
		reduction = T.value(player, 2202, "reduction")}
	T.consecrate(player, player:getPosition(), R.holyArmor.trailMs)
	S.holyArmor[player:getId()].lastKey = posKey(player:getPosition())
	effect(player:getPosition(), CONST_ME_HOLYAREA)
	tell(player, "Holy light hallows your every step.")
	return T.finish(player, 2202)
end

-- 2203 Judgment: wyrok na celu (5 kratek, 8 s).
C[2203] = function(player, variant)
	local target = targetOf(variant)
	if not target then
		return false
	end
	T.judge(player, target)
	return T.finish(player, 2203, target:getPosition())
end

-- 2204 Verdict: fala 3 kratki przed postacia; trafiony wyrok wybucha od razu z premia.
C[2204] = function(player, variant)
	return cast(player, "Verdict", R.verdict.castMs, variant, function(caster)
		local tiles = T.frontTiles(caster, {1, 3, 3})
		for _, pos in ipairs(tiles) do
			effect(pos, T.effects.wave)
		end
		local minimum, maximum = T.damage(caster, 2204, "damage")
		local judgment = T.judgmentOf(caster)
		local verdict = false
		for _, enemy in ipairs(uniqueEnemiesOn(caster, tiles)) do
			T.holy(caster, enemy, minimum, maximum)
			if judgment and enemy:getId() == judgment.cid then
				verdict = true
			end
		end
		if verdict and T.judgmentOf(caster) then
			T.detonateJudgment(caster, T.value(caster, 2204, "verdict"))
		end
		return T.finish(caster, 2204, tiles[1])
	end)
end

-- 2206 Consecrate: celownik 5x5, 8 s mocnej poswieconej ziemi, podwojny zapis wyroku.
C[2206] = function(player)
	return aim(player, 2206, R.consecrate.size, function(caster, center)
		cast(caster, "Consecrate", R.consecrate.castMs, selfVariant(caster), function(c)
			if not T.payMana(c, R.consecrate.mana) then
				return false
			end
			local half = math.floor(R.consecrate.size / 2)
			local percent = T.value(c, 2206, "damage")
			for dx = -half, half do
				for dy = -half, half do
					T.consecrate(c, newPosition(center.x + dx, center.y + dy, center.z), R.consecrate.durationMs, percent, true)
				end
			end
			effect(center, CONST_ME_HOLYAREA)
			T.cooldown(c, 2206, R.consecrate.cooldownMs)
			return T.finish(c, 2206, center, true)
		end)
	end)
end

-- 2207 Condemn: do 3 wrogow w 4 kratkach (najpierw cel), 6 s czesciowego zapisu do wyroku.
C[2207] = function(player, variant)
	return cast(player, "Condemn", R.condemn.castMs, variant, function(caster)
		local pos = caster:getPosition()
		local chosen, seen = {}, {}
		local target = caster.getTarget and caster:getTarget()
		if target and PROFESSION_SPELLS.isEnemy(caster, target) and distance(pos, target:getPosition()) <= R.condemn.range then
			chosen[1] = target
			seen[target:getId()] = true
		end
		local others = T.enemiesAround(caster, pos, R.condemn.range)
		table.sort(others, function(a, b)
			return distance(pos, a:getPosition()) < distance(pos, b:getPosition())
		end)
		for _, enemy in ipairs(others) do
			if #chosen >= R.condemn.targets then
				break
			end
			if not seen[enemy:getId()] then
				seen[enemy:getId()] = true
				chosen[#chosen + 1] = enemy
			end
		end
		if #chosen == 0 then
			tell(caster, "There is no one to condemn.")
			return false
		end
		local minimum, maximum = T.damage(caster, 2207, "damage")
		local entry = {rate = T.value(caster, 2207, "record"), targets = {}}
		for _, enemy in ipairs(chosen) do
			pos:sendDistanceEffect(enemy:getPosition(), T.effects.bolt)
			T.holy(caster, enemy, minimum, maximum, CONST_ME_HOLYDAMAGE)
			entry.targets[enemy:getId()] = now() + R.condemn.durationMs
		end
		S.condemned[caster:getId()] = entry
		return T.finish(caster, 2207, chosen[1]:getPosition())
	end)
end

-- 2208 Absolution: wyrok konczy sie bez wybuchu, leczy czesc zapisu i oddaje 10% many.
C[2208] = function(player)
	local entry = T.judgmentOf(player)
	if not entry then
		tell(player, T.text.noJudgment)
		return false
	end
	S.judgment[player:getId()] = nil
	local heal = math.min(entry.record * T.value(player, 2208, "heal") / 100,
		player:getMaxHealth() * T.value(player, 2208, "cap") / 100)
	heal = math.floor(heal)
	if heal > 0 then
		player:addHealth(heal)
	end
	player:addMana(math.floor(player:getMaxMana() * R.absolution.manaPercent / 100))
	effect(player:getPosition(), CONST_ME_MAGIC_BLUE)
	tell(player, string.format("Absolution: you are healed for %d.", heal))
	return T.finish(player, 2208)
end

-- 2209 Scourge: linia 4 kratek; kratki poswiecone, wrogowie juz stojacy na poswieconej ziemi
-- dostaja dwa razy.
C[2209] = function(player)
	local id = player:getId()
	local tiles = {}
	for _, pos in ipairs(T.frontTiles(player, {1, 1, 1, 1})) do
		if not walkable(pos) then
			break
		end
		tiles[#tiles + 1] = pos
	end
	local minimum, maximum = T.damage(player, 2209, "damage")
	local groundMs = T.value(player, 2209, "ground") * 1000
	for _, pos in ipairs(tiles) do
		local hallowed = T.groundAt(id, pos) ~= nil
		for _, enemy in ipairs(T.enemiesOn(player, pos)) do
			T.holy(player, enemy, minimum, maximum, CONST_ME_HOLYDAMAGE)
			if hallowed and alive(Creature(enemy:getId())) then
				T.holy(player, enemy, minimum, maximum, CONST_ME_HOLYDAMAGE)
			end
		end
		T.consecrate(player, pos, groundMs)
	end
	return T.finish(player, 2209, tiles[1])
end

-- 2210 Inquisition: przez X s wybuch wyroku przenosi czesc obrazen na najgrubszego wroga.
C[2210] = function(player)
	S.inquisition[player:getId()] = {expires = now() + math.floor(T.value(player, 2210, "duration") * 1000),
		transfer = T.value(player, 2210, "transfer")}
	effect(player:getPosition(), CONST_ME_HOLYAREA)
	tell(player, "The Inquisition begins.")
	return T.finish(player, 2210)
end

-- 2212 Final Judgment: wszyscy wrogowie w 4 kratkach naznaczeni naraz, wybuchaja razem.
C[2212] = function(player, variant)
	return cast(player, "Final Judgment", R.finalJudgment.castMs, variant, function(caster)
		local enemies = T.enemiesAround(caster, caster:getPosition(), R.finalJudgment.range)
		if #enemies == 0 then
			tell(caster, "There is no one to judge.")
			return false
		end
		local entry = {expires = now() + math.floor(T.value(caster, 2212, "duration") * 1000),
			rate = T.value(caster, 2212, "record"), targets = {}}
		local cap = T.judgmentCap(caster)
		for _, enemy in ipairs(enemies) do
			entry.targets[enemy:getId()] = {cid = enemy:getId(), record = 0, pos = enemy:getPosition(), cap = cap}
			effect(enemy:getPosition(), T.effects.judged)
		end
		S.final[caster:getId()] = entry
		effect(caster:getPosition(), CONST_ME_HOLYAREA)
		tell(caster, string.format("Final Judgment: %d enemies are judged.", #enemies))
		return T.finish(caster, 2212)
	end)
end

-- 2301 Arcane Bolt: pocisk z Intelligence, gasnacy sigil na celu pulsuje raz po 1,5 s.
C[2301] = function(player, variant)
	return cast(player, "Arcane Bolt", R.arcaneBolt.castMs, variant, function(caster, var)
		local target = targetOf(var)
		if not target then
			return false
		end
		caster:getPosition():sendDistanceEffect(target:getPosition(), T.effects.bolt)
		local minimum, maximum = T.damage(caster, 2301, "damage")
		T.holy(caster, target, minimum, maximum, CONST_ME_PURPLEENERGY)
		T.inscribe(caster, target:getPosition(), {kind = "fading", cid = target:getId(), spell = 2301, pulses = 1,
			percent = T.value(caster, 2301, "pulse"), counted = false, delayMs = R.arcaneBolt.delayMs})
		return T.finish(caster, 2301, target:getPosition())
	end)
end

-- 2302 Mana Shield: aura na siebie (bez kosztu).
C[2302] = function(player)
	return AURAS.toggle(player, "Mana Shield")
end

local function placeTotem(player, id, key, rules, data)
	return aim(player, id, 1, function(caster, pos)
		cast(caster, T.spells[id], rules.castMs, selfVariant(caster), function(c)
			if c:getMana() < rules.mana then
				c:sendCancelMessage(T.text.noMana)
				return false
			end
			local totem, err = TOTEMS.place(c, key, pos, data(c))
			if not totem then
				c:sendCancelMessage(err or "You cannot place a totem there.")
				return false
			end
			T.payMana(c, rules.mana)
			T.cooldown(c, id, rules.cooldownMs)
			return T.finish(c, id, pos, true)
		end)
	end)
end

-- 2303 Holy Totem: wieza sigili - co 2 s znak pod najblizszym wrogiem.
C[2303] = function(player)
	return placeTotem(player, 2303, "holy_totem", R.holyTotem, function(c)
		return {percent = T.value(c, 2303, "pulse")}
	end)
end

-- 2304 Brand of Light: pietno 10 s (najwyzej 2 naraz).
C[2304] = function(player, variant)
	return cast(player, "Brand of Light", R.brand.castMs, variant, function(caster, var)
		local target = targetOf(var)
		if not target then
			return false
		end
		caster:getPosition():sendDistanceEffect(target:getPosition(), T.effects.bolt)
		T.brand(caster, target, 2304, R.brand.durationMs, T.value(caster, 2304, "pulse"), {max = R.brand.max})
		return T.finish(caster, 2304, target:getPosition())
	end)
end

-- 2306 Spirit Totem: mana dla Hierophanta i krotkie pietna na wrogach.
C[2306] = function(player)
	return placeTotem(player, 2306, "spirit_totem", R.spiritTotem, function(c)
		return {mana = T.value(c, 2306, "mana"), pulse = T.value(c, 2306, "pulse")}
	end)
end

-- 2307 Outpouring: 20% obecnej many, wszystkie sigile pulsuja z dokladka z wydanej many.
C[2307] = function(player, variant)
	if #T.sigilsOf(player) == 0 then
		tell(player, T.text.noSigils)
		return false
	end
	return cast(player, "Outpouring", R.outpouring.castMs, variant, function(caster)
		if #T.sigilsOf(caster) == 0 then
			tell(caster, T.text.noSigils)
			return false
		end
		local spent = math.floor(caster:getMana() * R.outpouring.manaPercent / 100)
		if spent < 1 or not T.payMana(caster, spent) then
			return false
		end
		local flat = spent * T.value(caster, 2307, "damage") / 100
		local count = T.pulseAll(caster, flat)
		effect(caster:getPosition(), CONST_ME_MAGIC_BLUE)
		tell(caster, string.format("Outpouring: %d mana flows into %d sigils.", spent, count))
		return T.finish(caster, 2307, nil, true)
	end)
end

-- 2308 Sigil of Power: znak pod soba 3x3 na 12 s (tansze czary, szybsze pulsy, tanszy Mana Shield).
C[2308] = function(player, variant)
	return cast(player, "Sigil of Power", R.sigilOfPower.castMs, variant, function(caster)
		local pos = caster:getPosition()
		S.sigilOfPower[caster:getId()] = {pos = newPosition(pos.x, pos.y, pos.z),
			expires = now() + R.sigilOfPower.durationMs,
			discount = T.value(caster, 2308, "discount"), speed = T.value(caster, 2308, "speed")}
		for dx = -1, 1 do
			for dy = -1, 1 do
				effect(newPosition(pos.x + dx, pos.y + dy, pos.z), CONST_ME_PURPLEENERGY)
			end
		end
		tell(caster, "A Sigil of Power glows beneath you.")
		return T.finish(caster, 2308, nil, true)
	end)
end

-- 2310 Divine Conduit: kanal do 3 s (ruch przerywa), tick co 0,5 s.
C[2310] = function(player, variant)
	local target = targetOf(variant)
	if not target then
		return false
	end
	local id = player:getId()
	S.conduitToken = (S.conduitToken or 0) + 1
	local token = S.conduitToken
	S.conduit[id] = {target = target:getId(), ticks = 0, token = token}
	if not CASTING then
		addEvent(conduitEvent, 0, id, token)
		return T.finish(player, 2310, target:getPosition())
	end
	local started = CASTING.start(player, {spell = "Divine Conduit", time = R.divineConduit.tickMs * R.divineConduit.ticks},
		variant, function(caster)
			-- ostatni tick w chwili konca kanalu
			T.conduitTick(caster)
			S.conduit[caster:getId()] = nil
			return T.finish(caster, 2310, nil, true)
		end)
	if started then
		addEvent(conduitEvent, R.divineConduit.tickMs, id, token)
	else
		S.conduit[id] = nil
	end
	return started
end

-- 2312 Grand Hierophant: +2 sigile, +1 totem, kazdy czar zostawia znak, szybsze pulsy.
C[2312] = function(player, variant)
	return cast(player, "Grand Hierophant", R.grandHierophant.castMs, variant, function(caster)
		S.grand[caster:getId()] = {expires = now() + math.floor(T.value(caster, 2312, "duration") * 1000),
			speed = T.value(caster, 2312, "speed"), pulse = T.value(caster, 2312, "pulse")}
		effect(caster:getPosition(), CONST_ME_HOLYAREA)
		tell(caster, "You ascend as the Grand Hierophant.")
		return T.finish(caster, 2312)
	end)
end

-- 2401 Shield Strike: cios wrecz (fizyczny) + holy za kazda aktywna aure.
C[2401] = function(player, variant)
	local target = targetOf(variant)
	if not target then
		return false
	end
	local minimum, maximum = T.damage(player, 2401, "damage", "physical")
	T.hit(player, target, COMBAT_PHYSICALDAMAGE, minimum, maximum, CONST_ME_BLOCKHIT)
	local auras = T.activeAuras(player)
	if auras > 0 and alive(Creature(target:getId())) then
		local holyMin, holyMax = T.range(player, "strength", "holy", auras * T.value(player, 2401, "perAura"))
		T.holy(player, target, holyMin, holyMax, CONST_ME_HOLYDAMAGE)
	end
	return T.finish(player, 2401, target:getPosition())
end

for id in pairs(T.guardianAuras) do
	C[id] = function(player)
		return T.toggleAura(player, id)
	end
end

-- Wolna kratka obok sojusznika, najblizej Guardiana, w linii wzroku.
function T.landingNear(player, ally)
	local from, center = player:getPosition(), ally:getPosition()
	local candidates = {}
	for dx = -1, 1 do
		for dy = -1, 1 do
			if dx ~= 0 or dy ~= 0 then
				candidates[#candidates + 1] = newPosition(center.x + dx, center.y + dy, center.z)
			end
		end
	end
	table.sort(candidates, function(a, b)
		return distance(from, a) < distance(from, b)
	end)
	for _, pos in ipairs(candidates) do
		local tile = Tile(pos)
		if distance(from, pos) == 0 then
			return pos
		end
		if walkable(pos) and not tile:hasFlag(TILESTATE_PROTECTIONZONE) and #(tile:getCreatures() or {}) == 0
				and from:isSightClear(pos) then
			return pos
		end
	end
	return nil
end

-- 2403 Intervene: doskok do najbardziej rannego sojusznika w 6 kratkach; bez sojusznika oslona.
C[2403] = function(player)
	local id = player:getId()
	local best, bestRatio
	for _, ally in ipairs(T.allies(player, R.intervene.range)) do
		if ally:getId() ~= id then
			local ratio = ally:getHealth() / math.max(1, ally:getMaxHealth())
			if not bestRatio or ratio < bestRatio then
				best, bestRatio = ally, ratio
			end
		end
	end
	local redirect = T.value(player, 2403, "redirect")
	if not best then
		S.brace[id] = {expires = now() + R.intervene.braceMs, percent = redirect / 2}
		effect(player:getPosition(), T.effects.guard)
		tell(player, "You brace yourself.")
		return T.finish(player, 2403)
	end
	local landing = T.landingNear(player, best)
	if not landing then
		tell(player, T.text.noRoom)
		return false
	end
	if distance(player:getPosition(), landing) > 0 then
		effect(player:getPosition(), CONST_ME_POFF)
		player:teleportTo(landing)
		effect(landing, CONST_ME_TELEPORT)
	end
	local minimum, maximum = T.damage(player, 2403, "damage", "physical")
	for _, enemy in ipairs(T.enemiesAround(player, best:getPosition(), 1)) do
		T.hit(player, enemy, COMBAT_PHYSICALDAMAGE, minimum, maximum, CONST_ME_GROUNDSHAKER)
	end
	S.intervene[id] = {ally = best:getId(), expires = now() + R.intervene.durationMs, redirect = redirect}
	T.watch(best)
	tell(player, string.format("You stand guard over %s.", best:getName()))
	return T.finish(player, 2403, best:getPosition())
end

-- 2404 Rebuke: fala 3x3 wokol ciebie i kazdego czlonka druzyny w 4 kratkach (wrog raz).
C[2404] = function(player, variant)
	return cast(player, "Rebuke", R.rebuke.castMs, variant, function(caster)
		local centers = {}
		for _, ally in ipairs(T.allies(caster, R.rebuke.range)) do
			centers[#centers + 1] = ally:getPosition()
			effect(ally:getPosition(), CONST_ME_HOLYAREA)
		end
		local minimum, maximum = T.damage(caster, 2404, "damage")
		for _, enemy in ipairs(uniqueEnemiesOn(caster, centers, 1)) do
			T.holy(caster, enemy, minimum, maximum, CONST_ME_HOLYDAMAGE)
		end
		return T.finish(caster, 2404)
	end)
end

-- 2406 Refuge: kopula (promien 2) na 6 s - obrazenia sojusznikow w srodku idzie na Guardiana.
C[2406] = function(player, variant)
	return cast(player, "Refuge", R.refuge.castMs, variant, function(caster)
		local pos = caster:getPosition()
		S.refuge[caster:getId()] = {pos = newPosition(pos.x, pos.y, pos.z), expires = now() + R.refuge.durationMs,
			reduction = T.value(caster, 2406, "reduction"), damage = T.value(caster, 2406, "damage")}
		for _, ally in ipairs(T.allies(caster, T.auraRange(caster))) do
			T.watch(ally)
		end
		effect(pos, CONST_ME_HOLYAREA)
		tell(caster, "A dome of light shelters your allies.")
		return T.finish(caster, 2406)
	end)
end

-- 2409 Divine Guardian: klik w siebie albo sojusznika - duchowa tarcza na 10 s.
C[2409] = function(player)
	return aim(player, 2409, 1, function(caster, pos)
		local ally = T.allyOnTile(caster, pos)
		if not ally then
			caster:sendCancelMessage(T.text.noAlly)
			return
		end
		if distance(caster:getPosition(), ally:getPosition()) > R.divineGuardian.range then
			caster:sendCancelMessage(T.text.outOfReach)
			return
		end
		if not T.payMana(caster, R.divineGuardian.mana) then
			return
		end
		local cid = caster:getId()
		local old = S.divine[cid]
		if old and S.divineOn[old] and S.divineOn[old].caster == cid then
			S.divineOn[old] = nil
		end
		S.divine[cid] = ally:getId()
		S.divineOn[ally:getId()] = {caster = cid, expires = now() + R.divineGuardian.durationMs,
			absorb = T.value(caster, 2409, "absorb"), damage = T.value(caster, 2409, "damage")}
		T.watch(ally)
		effect(ally:getPosition(), T.effects.guard)
		tell(ally, "A spectral shield circles you.")
		T.cooldown(caster, 2409, R.divineGuardian.cooldownMs)
		T.finish(caster, 2409, ally:getPosition(), true)
	end)
end

-- 2410 Bastion: 8 s, wymaga aktywnej aury.
C[2410] = function(player, variant)
	if T.activeAuras(player) == 0 then
		tell(player, T.text.noAura)
		return false
	end
	return cast(player, "Bastion", R.bastion.castMs, variant, function(caster)
		if T.activeAuras(caster) == 0 then
			tell(caster, T.text.noAura)
			return false
		end
		S.bastion[caster:getId()] = {expires = now() + R.bastion.durationMs,
			reduction = T.value(caster, 2410, "reduction"), damage = T.value(caster, 2410, "damage")}
		effect(caster:getPosition(), CONST_ME_HOLYAREA)
		tell(caster, "Your auras become a bastion.")
		return T.finish(caster, 2410)
	end)
end

-- 2412 Unbreakable Faith: nikt w zasiegu aur nie spada ponizej 1 zycia.
C[2412] = function(player)
	S.unbreakable[player:getId()] = {expires = now() + math.floor(T.value(player, 2412, "duration") * 1000),
		reduction = T.value(player, 2412, "reduction")}
	for _, ally in ipairs(T.allies(player, T.auraRange(player))) do
		T.watch(ally)
		effect(ally:getPosition(), CONST_ME_HOLYAREA)
	end
	tell(player, "Your faith is unbreakable.")
	return T.finish(player, 2412)
end

-- Wejscie ze skryptow data/spells/scripts/templar/*.lua.
function T.cast(creature, variant, id)
	local player = creature and creature.getPlayer and creature:getPlayer()
	local fn = T.casts[id]
	if not player or not fn then
		return false
	end
	local ok, result = pcall(fn, player, variant)
	if not ok then
		print("[TEMPLAR] cast " .. tostring(id) .. ": " .. tostring(result))
		return false
	end
	return result == true
end

-- ------------------------------------------------------------------
-- Pasywy, porzadki, rejestracja
-- ------------------------------------------------------------------

local SUB = PROFESSION_SPELLS.subIdBase

-- Po logowaniu i po kazdej zmianie punktow: Incorruptible (+zycie), Mana Tithe (+mana),
-- rezerwacja aur (Oathkeeper). Hallowed Ground, Sacred Geometry, Reliquary i reszta
-- Incorruptible/Mana Tithe/Oathkeeper czytaja punkty w locie.
function T.refresh(player)
	local life = T.passive(player, 2211, "life")
	if life then
		PROFESSION_SPELLS.setPassive(player, SUB.main + 2211,
			{[CONDITION_PARAM_STAT_MAXHITPOINTSPERCENT] = math.floor(100 + life)})
	else
		PROFESSION_SPELLS.clearPassive(player, SUB.main + 2211)
	end
	local mana = T.passive(player, 2305, "mana")
	if mana then
		PROFESSION_SPELLS.setPassive(player, SUB.main + 2305,
			{[CONDITION_PARAM_STAT_MAXMANAPOINTSPERCENT] = math.floor(100 + mana)})
	else
		PROFESSION_SPELLS.clearPassive(player, SUB.main + 2305)
	end
	if T.reservedTotal(player) > 0 then
		T.updateReservation(player)
	end
	if T.busy(player) then
		T.wake(player)
	end
end

local PER_PLAYER = {
	"loops", "nextSecond", "ground", "holyArmor", "judgment", "condemned", "final", "inquisition",
	"sigils", "sigilOfPower", "grand", "reliquary", "conduit", "vigilance", "intervene", "brace",
	"refuge", "bastion", "unbreakable", "divine", "watched",
}

function T.forget(playerId)
	T.clearLifeBuff(playerId)
	for _, applied in pairs(S.lifeBuff) do
		applied[playerId] = nil
	end
	local target = S.divine[playerId]
	if target and S.divineOn[target] and S.divineOn[target].caster == playerId then
		S.divineOn[target] = nil
	end
	S.divineOn[playerId] = nil
	for vid, link in pairs(S.resolveLink) do
		if link.guardian == playerId or vid == playerId then
			S.resolveLink[vid] = nil
		end
	end
	for _, field in ipairs(PER_PLAYER) do
		S[field][playerId] = nil
	end
end

T.defineTotems()
T.registerAuras()

PROFESSION_SPELLS.register({
	key = T.key,
	vocations = T.vocations,
	refresh = function(player) return TEMPLAR.refresh(player) end,
	onDealDamage = function(...) return TEMPLAR.onDealDamage(...) end,
	onTakeDamage = function(...) return TEMPLAR.onTakeDamage(...) end,
	onKill = function(player, target) return TEMPLAR.onKill(player, target) end,
	forget = function(playerId) return TEMPLAR.forget(playerId) end,
})
