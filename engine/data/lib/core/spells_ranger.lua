-- Czary Rangera (notes/28-czary-ranger.md, kontrakt: notes/28-czary-profesji.md "Kontrakt wdrazania
-- czarow"). Trzy podklasy, kazda z wlasna mechanika-znakiem:
--
--   Deadeye:    sztuczki pociskow (rozszczepienie, lancuch, rykoszet od ziemi, przebicie), Far Shot
--               (wiecej obrazen z odleglosci) i Weak Points (zuzywalne znaczniki na wrogach, max 3).
--   Warden:     jeden staly towarzysz (Wolf -> Dire Wolf -> Great Bear), ktory rosnie (Growth w storage)
--               i slucha rozkazow (Pounce, Wild Fury), pnacza (Entangle = paraliz do zera szybkosci),
--               totem Healing Grove (wspolny TOTEMS), aura Nature's Ward.
--   Pathfinder: Flask Charges (z mikstur wypitych z pol 12/14, z rzutu flaszka i z zabic zatrutych
--               wrogow), rzucanie flaszkami i trucizna w stosach (wlasny przebieg, stosy sie sumuja).
--
-- Pliki: ten modul (liczby, stan, logika czarow, haki PROFESSION_SPELLS), cienkie skrypty
-- data/spells/scripts/ranger/*.lua (onCastSpell -> RANGER.castSpell), blok
-- data/spells/blocks/ranger.xml, potwor towarzysza data/scripts/monsters/ranger_companion.lua
-- i jego zdarzenia data/scripts/creaturescripts/ranger_companion.lua. Test: tests/ranger_spells.lua.
--
-- Stan zyje w pamieci procesu (przezywa /reload global przez `previous`) - po wylogowaniu, smierci
-- i restarcie przepada. Wyjatki w storage: Growth towarzysza i to, czy towarzysz jest przywolany.
-- Silnik: LuaJIT (Lua 5.1) - bez //, operatorow bitowych i table.unpack.

local previous = rawget(_G, "RANGER")

RANGER = {
	key = "ranger",
	-- Ranger i jego podklasy (vocations.xml)
	vocations = {[4] = true, [19] = true, [20] = true, [21] = true},

	-- id czaru w drzewku -> nazwa w spells.xml (spellid = 10000 + id); musi byc rowna SPELL_TREE.trees[4]
	spells = {
		[1001] = "Power Shot", [1002] = "Hunter's Mark", [1003] = "Split Arrow", [1004] = "Piercing Shot",
		[1005] = "Eagle Eye", [1006] = "Ricochet", [1007] = "Barrage", [1008] = "Far Shot",
		[1009] = "Rocket Bomb", [1010] = "Rain of Arrows", [1011] = "Fletcher's Craft", [1012] = "Perfect Aim",
		[1101] = "Thorn Shot", [1102] = "Call of the Wild", [1103] = "Entangle", [1104] = "Pounce",
		[1105] = "Healing Grove", [1106] = "Primal Growth", [1107] = "Strangling Briars", [1108] = "Nature's Ward",
		[1109] = "Spirit Bear", [1110] = "Wild Fury", [1111] = "Deep Roots", [1112] = "Heart of the Forest",
		[1201] = "Toxic Arrow", [1202] = "Herbal Draught", [1203] = "Venom Coat", [1204] = "Swift Stride",
		[1205] = "Alchemist's Flask", [1206] = "Caustic Cloud", [1207] = "Poison Spray", [1208] = "Trailblazer",
		[1209] = "Plague Arrow", [1210] = "Hail of Vials", [1211] = "Virulence", [1212] = "Rain of Toxic Arrows",
	},
	-- Pasywy nie maja wpisu w spells.xml - dzialaja od 1 punktu (refresh i liczenie w locie).
	passives = {[1008] = true, [1011] = true, [1106] = true, [1111] = true, [1208] = true, [1211] = true},

	-- Skalowanie z punktow: wartosc = base + perPoint * punkty (pary {base, perPoint}, rozpiska "Liczby").
	values = {
		[1001] = {damage = {120, 5}, weak = {20, 2}},          -- Power Shot (weak = dodatek za Weak Point)
		[1002] = {heal = {1, 0.2}},                            -- Hunter's Mark (% maks. zycia za Weak Point)
		[1003] = {damage = {90, 5}, shard = {42, 2}},          -- Split Arrow
		[1004] = {damage = {100, 5}, weak = {10, 1}},          -- Piercing Shot (za Weak Point dla tych z tylu)
		[1005] = {reduction = {0, 2}, weakTime = {0, 0.5}},    -- Eagle Eye (aura)
		[1006] = {damage = {80, 5}},                           -- Ricochet
		[1007] = {damage = {40, 2}},                           -- Barrage (za strzale)
		[1008] = {perTile = {0.5, 0.5}, mana = {0, 1}},        -- Far Shot (pasyw)
		[1009] = {damage = {190, 10}, weak = {13, 2}},         -- Rocket Bomb
		[1010] = {damage = {26, 2}},                           -- Rain of Arrows (za uderzenie)
		[1011] = {trick = {0, 3}},                             -- Fletcher's Craft (pasyw)
		[1012] = {duration = {8, 0.5}, weak = {20, 2}},        -- Perfect Aim
		[1101] = {damage = {115, 5}, bite = {20, 2}},          -- Thorn Shot
		[1102] = {life = {30, 5}, bite = {30, 2}},             -- Call of the Wild (towarzysz)
		[1103] = {damage = {80, 5}, root = {1.0, 0.1}},        -- Entangle (root w sekundach)
		[1104] = {damage = {135, 5}, entangled = {30, 3}},     -- Pounce
		[1105] = {regen = {0.5, 0.1}},                         -- Healing Grove (% maks. zycia na sekunde)
		[1106] = {growth = {0, 10}, stage = {0, 3}},           -- Primal Growth (pasyw)
		[1107] = {damage = {90, 5}, dot = {10, 1}},            -- Strangling Briars
		[1108] = {reduction = {0, 2}, speed = {5, 5}},         -- Nature's Ward (aura)
		[1109] = {duration = {10, 1}, life = {20, 2}},         -- Spirit Bear
		[1110] = {bite = {50, 5}},                             -- Wild Fury
		[1111] = {root = {0, 0.1}, regen = {0, 0.1}},          -- Deep Roots (pasyw)
		[1112] = {duration = {10, 1}, damage = {30, 3}},       -- Heart of the Forest
		[1201] = {damage = {110, 5}},                          -- Toxic Arrow
		[1202] = {recovery = {20, 2}},                         -- Herbal Draught
		[1203] = {poison = {10, 1}, interval = {5, 0.5}},      -- Venom Coat (aura; interval w sekundach)
		[1204] = {damage = {90, 5}},                           -- Swift Stride
		[1205] = {recovery = {30, 3}},                         -- Alchemist's Flask (% odnowienia mikstury)
		[1206] = {stack = {28, 2}},                            -- Caustic Cloud (% obrazen broni za stos)
		[1207] = {damage = {70, 5}},                           -- Poison Spray
		[1208] = {speed = {0, 1}, slow = {10, 2}},             -- Trailblazer (pasyw)
		[1209] = {damage = {125, 5}, copy = {50, 5}},          -- Plague Arrow
		[1210] = {damage = {50, 5}},                           -- Hail of Vials (za flaszke)
		[1211] = {poison = {0, 3}, duration = {0, 0.2}},       -- Virulence (pasyw)
		[1212] = {damage = {50, 5}, cooldown = {30, -2}},      -- Rain of Toxic Arrows: obrazenia strzaly, cooldown w s (28 -> 10)
	},

	-- Koszty czarow aktywnych - te same liczby sa w data/spells/blocks/ranger.xml (test pilnuje).
	-- mana/cd: koszt i cooldown; cast: czas rzucania (casting.lua); aim: srednica celownika - takie
	-- czary maja w spells.xml mana="0" i cooldown 1 s, a mana i cd schodza recznie po kliknieciu;
	-- safe = czar bez obrazen wprost (leczenie, sadzonka), dozwolony takze ze strefy ochronnej.
	costs = {
		[1001] = {mana = 8, cd = 1500}, [1002] = {mana = 12, cd = 8000}, [1003] = {mana = 14, cd = 3000},
		[1004] = {mana = 18, cd = 4000, cast = 400}, [1005] = {mana = 0, cd = 1000}, [1006] = {mana = 22, cd = 5000},
		[1007] = {mana = 30, cd = 6000}, [1009] = {mana = 35, cd = 10000, aim = 5, range = 7},
		[1010] = {mana = 45, cd = 12000, cast = 600, aim = 5, range = 7}, [1012] = {mana = 80, cd = 120000},
		[1101] = {mana = 8, cd = 1500}, [1102] = {mana = 40, cd = 30000, cast = 1000},
		[1103] = {mana = 16, cd = 8000, cast = 400, aim = 3, range = 7}, [1104] = {mana = 20, cd = 6000},
		[1105] = {mana = 25, cd = 20000, cast = 500, aim = 1, range = 5, safe = true}, [1107] = {mana = 35, cd = 10000, cast = 500},
		[1108] = {mana = 0, cd = 1000}, [1109] = {mana = 50, cd = 60000, cast = 500}, [1110] = {mana = 40, cd = 30000},
		[1112] = {mana = 80, cd = 120000},
		[1201] = {mana = 8, cd = 1500}, [1202] = {mana = 15, cd = 30000}, [1203] = {mana = 0, cd = 1000},
		[1204] = {mana = 14, cd = 5000}, [1205] = {mana = 10, cd = 4000, aim = 3, range = 7, safe = true},
		[1206] = {mana = 25, cd = 10000, cast = 500, aim = 3, range = 7}, [1207] = {mana = 28, cd = 5000},
		[1209] = {mana = 30, cd = 8000, cast = 500}, [1210] = {mana = 40, cd = 10000, cast = 500},
		[1212] = {mana = 80, cd = 28000, cdValue = "cooldown", aim = 8, range = 7},
	},
	aimSpamCooldown = 1000, -- cooldown z spells.xml dla czarow z celownikiem (prawdziwy schodzi po kliknieciu)

	-- Storage: zakres 77000..77099 (storages.lua). Do 26.11.2026 byly to 72400 i 72401 - numery
	-- w zakresie petow (72000 + id peta = odblokowany), czyli "pet 400" i "pet 401" (audyt 09-04).
	-- Stare wartosci przenosi przy logowaniu lib/core/storage_migration.lua.
	storage = {growth = 77000, called = 77001},
	legacyStorage = {growth = 72400, called = 72401},

	-- ---------------------------------------------------------------- zasady mechanik
	weakPoints = {max = 3, durationMs = 10000, bonus = 20},   -- bonus = % obrazen za zjedzony Weak Point
	farShot = {maxTiles = 6, manaFromTiles = 5, perfectAimTiles = 7, manaIntervalMs = 1000},
	tricks = {splitRadius = 4, bounceRadius = 4, pierceLength = 7, memoryMs = 5000, maxChain = 20},
	huntersMark = {durationMs = 15000, intervalMs = 4000},
	splitArrow = {arrows = 2},
	ricochet = {bounces = 3},
	barrage = {arrows = 4, durationMs = 1000},
	rain = {radius = 2, pulses = 6, intervalMs = 500, ricochet = 2},
	perfectAim = {bounces = 2},

	companion = {
		monster = "Ranger Companion",
		-- etapy Growth: od ilu punktow, wyglad (looktype z gry), nazwa nad glowa
		stages = {
			{growth = 0, name = "Wolf", lookType = 27},
			{growth = 150, name = "Dire Wolf", lookType = 3},
			{growth = 400, name = "Great Bear", lookType = 16},
		},
		spirit = {name = "Spirit Bear", lookType = 42},
		maxGrowth = 1000,
		stageBonus = 25,      -- % zycia i obrazen za kazdy etap ponad pierwszy
		respawnMs = 30000,    -- po smierci
		deathLoss = 10,       -- % Growth zabrane przy smierci (bez cofania etapu)
		hitGrowth = 1, killGrowth = 5, killRadius = 3, pounceGrowth = 3, furyGrowth = 2,
		pounceRange = 6, swipeRadius = 1, spiritRootMs = 500,
	},
	thornShot = {windowMs = 6000},
	entangleRules = {subId = 11103},  -- jeden wspolny podtyp paralizu dla wszystkich pnaczy (odswiezaja sie)
	grove = {kind = "ranger_grove", durationMs = 12000, lifePercent = 20, healRadius = 3, entangleRadius = 2,
		entangleMs = 1000, outfit = {lookTypeEx = 2768}},
	briars = {radius = 2, rootMs = 1500},
	natureWard = {reserve = 20, range = 2, hasteSubId = 21108, hasteMs = 1500},
	eagleEye = {reserve = 15, range = 2},
	wildFury = {durationMs = 8000, intervalMs = 500},
	deepRoots = {radius = 5, maxEnemies = 5},
	heart = {radius = 1, rootMs = 1000},

	flask = {max = 10, killIntervalMs = 1000},
	poison = {percentOfHit = 30, durationMs = 5000, tickMs = 1000, maxStacks = 10},
	herbal = {durationMs = 12000, dotFactor = 0.5},
	stride = {tiles = 3, stepMs = 120},
	alchemistFlask = {radius = 1, stacks = 2},
	caustic = {durationMs = 6000, radius = 1, maxCharges = 2},
	spray = {depth = 3, maxStacks = 4},
	trail = {durationMs = 3000, slowMs = 1500, slowSubId = 21208, stackPercent = 100},
	plague = {durationMs = 8000, intervalMs = 2000, copies = 3, radius = 3, stacks = 2},
	hail = {radius = 5, stacks = 3, staggerMs = 150},
	rainOfToxicArrows = {stacks = 1},    -- stosy trucizny z jednej strzaly

	heartbeatMs = 500,     -- slad Trailblazera; reszta przebiegu co 2 uderzenia (1 s)
	sweepMs = 30000,       -- sprzatanie wygaslych znacznikow

	effects = {
		weakGain = CONST_ME_MAGIC_RED, weakConsume = CONST_ME_EXPLOSIONHIT, mark = CONST_ME_REDSMOKE,
		entangle = CONST_ME_CARNIPHILA, vines = CONST_ME_SMALLPLANTS, heal = CONST_ME_MAGIC_GREEN,
		poison = CONST_ME_HITBYPOISON, cloud = CONST_ME_POISONAREA, splash = CONST_ME_GREENSMOKE,
		trail = CONST_ME_SMALLPLANTS, buff = CONST_ME_MAGIC_BLUE, bite = CONST_ME_DRAWBLOOD,
		growth = CONST_ME_GREEN_RINGS, arrowHit = CONST_ME_HITAREA, summon = CONST_ME_TELEPORT,
		arrow = CONST_ANI_ARROW, heavyArrow = CONST_ANI_BURSTARROW, piercing = CONST_ANI_PIERCINGBOLT,
		sniper = CONST_ANI_SNIPERARROW, thorn = CONST_ANI_EARTHARROW, toxic = CONST_ANI_POISONARROW,
		plague = CONST_ANI_ENVENOMEDARROW, vial = CONST_ANI_POISON, potion = CONST_ANI_SMALLEARTH,
	},

	messages = {
		noCompanion = "You have no companion. Use Call of the Wild first.",
		companionFar = "Your companion is too far away.",
		noFlask = "You have no Flask Charges.",
		noPotion = "You have no potion ready to throw.",
		tooFar = "That spot is too far away.",
		inPz = "You cannot do that in a protection zone.",
		noMana = "You do not have enough mana.",
		noEnemies = "There are no enemies nearby.",
	},
}

-- Stan graczy i wrogow (zachowany przy /reload global).
RANGER.state = type(previous) == "table" and previous.state or {
	weak = {},        -- [id wroga] = {count, expires}
	mark = {},        -- [id gracza] = {cid, expires, token}  (Hunter's Mark)
	trick = {},       -- [id gracza] = {kind = "split"|"pierce"|"bounce", at}  (Barrage)
	buffs = {},       -- [id gracza] = {perfectAim, herbal, fury, furyBite, heart, spirit, master = koniec (ms)}
	thorn = {},       -- [id gracza] = {cid, expires}  (Thorn Shot: nastepne ugryzienie mocniej)
	companion = {},   -- [id gracza] = {cid, fraction, deathAt}
	entangled = {},   -- [id wroga] = koniec oplatania (ms)
	poison = {},      -- [id wroga] = {stacks = {{owner, perTick, ticks, seq}}, plague, running}
	flask = {},       -- [id gracza] = ladunki
	flaskKillAt = {}, -- [id gracza] = ostatni ladunek z zabicia (ms)
	farShotManaAt = {}, -- [id gracza] = ostatni zwrot many z Far Shot (ms)
	venom = {},       -- [id gracza] = nastepny lyk Venom Coat (ms)
	zones = {},       -- [id gracza] = { {kind = "cloud", center, radius, expires, perTick}, ... }
	trail = {},       -- [id gracza] = {last = pozycja, tiles = {[klucz] = {pos, expires}}}
	trailSpeed = {},  -- [id gracza] = szybkosc dodana przez Trailblazer (changeSpeed)
	heartbeat = {},   -- [id gracza] = {token, beat}
	seq = 0, token = 0, lastSweep = 0,
}

local function state()
	return RANGER.state
end

local function now()
	return os.mtime()
end

local function tell(player, text)
	player:sendTextMessage(MESSAGE_STATUS_SMALL, text)
end

local function cancel(player, text)
	player:sendCancelMessage(text)
	player:getPosition():sendMagicEffect(CONST_ME_POFF)
end

local function distance(a, b)
	return math.max(math.abs(a.x - b.x), math.abs(a.y - b.y))
end

local function samePosition(a, b)
	return a.x == b.x and a.y == b.y and a.z == b.z
end

local function positionKey(p)
	return p.x .. ":" .. p.y .. ":" .. p.z
end

local function newToken()
	state().token = state().token + 1
	return state().token
end

-- Zywy stwor (nie usuniety z mapy, zycie > 0).
function RANGER.alive(creature)
	if not creature then
		return false
	end
	if creature.isRemoved and creature:isRemoved() then
		return false
	end
	return creature:getHealth() > 0
end

function RANGER.isRanger(player)
	local vocation = player and player:getVocation()
	return vocation ~= nil and RANGER.vocations[vocation:getId()] == true
end

-- ------------------------------------------------------------------
-- Punkty i liczby
-- ------------------------------------------------------------------

-- Surowe punkty (0..10).
function RANGER.points(player, spellId)
	local points = PROFESSION_SPELLS and PROFESSION_SPELLS.points(player, spellId) or 0
	return math.max(0, math.min(SPELL_TREE and SPELL_TREE.maxPoints or 10, points))
end

-- Czar aktywny liczy sie od 1 punktu (bez punktu silnik go nie rzuci - PROFESSION_SPELLS.checkCast).
function RANGER.activePoints(player, spellId)
	return math.max(1, RANGER.points(player, spellId))
end

function RANGER.value(player, spellId, key)
	local pair = RANGER.values[spellId][key]
	return pair[1] + pair[2] * RANGER.activePoints(player, spellId)
end

-- Pasyw (albo wartosc czaru, ktorego gracz moze nie znac): 0 bez punktow.
function RANGER.passive(player, spellId, key)
	local points = RANGER.points(player, spellId)
	if points < 1 then
		return 0
	end
	local pair = RANGER.values[spellId][key]
	return pair[1] + pair[2] * points
end

-- "+1 przy 5 i 10 punktach" (Split Arrow, Barrage, Toxic Arrow, Poison Spray, Fletcher's Craft).
function RANGER.steps(points)
	return (points >= 5 and 1 or 0) + (points >= 10 and 1 or 0)
end

-- ------------------------------------------------------------------
-- Obrazenia
-- ------------------------------------------------------------------

local COMBAT_OF = {physical = "COMBAT_PHYSICALDAMAGE", poison = "COMBAT_EARTHDAMAGE", fire = "COMBAT_FIREDAMAGE"}

function RANGER.combatOf(element)
	return _G[COMBAT_OF[element] or COMBAT_OF.physical]
end

-- Przedzial obrazen: bron dystansowa i Dexterity (spell_damage.lua) razy percent %. Wartosci ujemne.
function RANGER.scaled(player, percent, element)
	local minimum, maximum = SPELL_DAMAGE.values(player, "dexterity", element or "physical")
	return math.floor(minimum * percent / 100), math.floor(maximum * percent / 100)
end

-- Srednie trafienie bronia (dodatnie) - podstawa stosow trucizny z flaszek i sladu.
function RANGER.weaponHit(player, percent, element)
	local minimum, maximum = RANGER.scaled(player, percent or 100, element or "poison")
	return -(minimum + maximum) / 2
end

function RANGER.strike(player, target, combatType, minimum, maximum, effect, origin)
	return doTargetCombat(player:getId(), target, combatType, minimum, maximum, effect or CONST_ME_NONE, origin or ORIGIN_SPELL)
end

-- ------------------------------------------------------------------
-- Cele i obszary
-- ------------------------------------------------------------------

function RANGER.isEnemy(player, creature)
	return PROFESSION_SPELLS.isEnemy(player, creature, false) and RANGER.alive(creature)
end

-- Wrogowie w kwadracie (promien w kratkach) wokol pozycji, na tym samym pietrze.
function RANGER.enemiesInArea(player, center, radius)
	local result = {}
	for _, creature in ipairs(PROFESSION_SPELLS.enemiesAround(player, center, radius, radius)) do
		local pos = creature:getPosition()
		if pos.z == center.z and distance(pos, center) <= radius and RANGER.alive(creature) then
			result[#result + 1] = creature
		end
	end
	return result
end

-- Najblizszy wrog w promieniu od pozycji (z linia wzroku), pomijajac `exclude` ([id] = true).
function RANGER.nearestEnemy(player, position, radius, exclude)
	local best, bestDistance
	for _, enemy in ipairs(RANGER.enemiesInArea(player, position, radius)) do
		if not (exclude and exclude[enemy:getId()]) then
			local pos = enemy:getPosition()
			local d = distance(pos, position)
			if (not bestDistance or d < bestDistance) and position:isSightClear(pos) then
				best, bestDistance = enemy, d
			end
		end
	end
	return best
end

-- Kratki na prostej od `from` przez `toward`, kroki 1..length (Bresenham przez zaokraglanie).
-- Linia konczy sie na kratce, ktora blokuje pociski albo nie istnieje.
function RANGER.lineTiles(from, toward, length)
	local dx, dy = toward.x - from.x, toward.y - from.y
	local steps = math.max(math.abs(dx), math.abs(dy))
	local tiles = {}
	if steps == 0 then
		return tiles
	end
	for i = 1, length do
		local x = from.x + math.floor(dx * i / steps + 0.5)
		local y = from.y + math.floor(dy * i / steps + 0.5)
		local pos = Position(x, y, from.z)
		local tile = Tile(pos)
		if not tile or (CONST_PROP_BLOCKPROJECTILE and tile:hasProperty(CONST_PROP_BLOCKPROJECTILE)) then
			break
		end
		tiles[#tiles + 1] = pos
	end
	return tiles
end

-- Wrogowie stojacy na kratkach (w kolejnosci kratek).
function RANGER.enemiesOnTiles(player, tiles, exclude)
	local result = {}
	for _, pos in ipairs(tiles) do
		local tile = Tile(pos)
		for _, creature in ipairs(tile and tile:getCreatures() or {}) do
			if RANGER.isEnemy(player, creature) and not (exclude and exclude[creature:getId()]) then
				result[#result + 1] = creature
			end
		end
	end
	return result
end

local DIRECTION_STEP = {
	[0] = {0, -1}, [1] = {1, 0}, [2] = {0, 1}, [3] = {-1, 0},
	[4] = {-1, 1}, [5] = {1, 1}, [6] = {-1, -1}, [7] = {1, -1},
}

-- Kierunek od a do b (tylko cztery glowne - stozek jest rysowany w osiach).
function RANGER.directionTo(a, b)
	local dx, dy = b.x - a.x, b.y - a.y
	if math.abs(dx) >= math.abs(dy) and dx ~= 0 then
		return dx > 0 and DIRECTION_EAST or DIRECTION_WEST
	end
	return dy > 0 and DIRECTION_SOUTH or DIRECTION_NORTH
end

-- Stozek w kierunku: rzad d (1..depth) ma 2d - 1 kratek.
function RANGER.coneTiles(origin, direction, depth)
	local main = DIRECTION_STEP[direction] or DIRECTION_STEP[0]
	if main[1] ~= 0 and main[2] ~= 0 then
		main = {main[1], 0} -- ukos: jak w bok
	end
	local tiles = {}
	for d = 1, depth do
		for side = -(d - 1), d - 1 do
			local x = origin.x + main[1] * d + (main[1] == 0 and side or 0)
			local y = origin.y + main[2] * d + (main[2] == 0 and side or 0)
			tiles[#tiles + 1] = Position(x, y, origin.z)
		end
	end
	return tiles
end

-- Kratka, na ktora stwor moze wejsc (bez strefy ochronnej, schodow, teleportow i domow).
function RANGER.walkable(creature, position)
	local tile = Tile(position)
	if not tile or not tile:getGround() then
		return false
	end
	if tile:hasFlag(TILESTATE_PROTECTIONZONE) or tile:hasFlag(TILESTATE_FLOORCHANGE) or tile:hasFlag(TILESTATE_TELEPORT) then
		return false
	end
	if tile.getHouse and tile:getHouse() then
		return false
	end
	if tile:getCreatureCount() > 0 or tile:hasProperty(CONST_PROP_BLOCKSOLID) then
		return false
	end
	if tile.queryAdd and RETURNVALUE_NOERROR ~= nil then
		return tile:queryAdd(creature, 0) == RETURNVALUE_NOERROR
	end
	return true
end

-- Wolna kratka obok celu, najblizej `near` (skok towarzysza).
function RANGER.freeTileNear(creature, target, near)
	local center = target:getPosition()
	local best, bestDistance
	for dx = -1, 1 do
		for dy = -1, 1 do
			if dx ~= 0 or dy ~= 0 then
				local pos = Position(center.x + dx, center.y + dy, center.z)
				if RANGER.walkable(creature, pos) then
					local d = distance(pos, near)
					if not bestDistance or d < bestDistance then
						best, bestDistance = pos, d
					end
				end
			end
		end
	end
	return best
end

function RANGER.inProtectionZone(player)
	local tile = player:getTile()
	return tile ~= nil and tile:hasFlag(TILESTATE_PROTECTIONZONE)
end

-- ------------------------------------------------------------------
-- Buffy (czasowe, w pamieci procesu)
-- ------------------------------------------------------------------

local function buffsOf(player)
	local id = player:getId()
	local buffs = state().buffs[id]
	if not buffs then
		buffs = {}
		state().buffs[id] = buffs
	end
	return buffs
end

function RANGER.buffActive(player, name)
	local buffs = state().buffs[player:getId()]
	local expires = buffs and buffs[name]
	return expires ~= nil and expires > now()
end

function RANGER.setBuff(player, name, durationMs)
	buffsOf(player)[name] = now() + math.floor(durationMs)
end

function RANGER.auraActive(player, name)
	return AURAS ~= nil and AURAS.isActive ~= nil and AURAS.isActive(player, name)
end

-- ------------------------------------------------------------------
-- Weak Points (Deadeye)
-- ------------------------------------------------------------------

function RANGER.weakOf(target)
	local id = target:getId()
	local entry = state().weak[id]
	if not entry then
		return 0
	end
	if entry.expires <= now() then
		state().weak[id] = nil
		return 0
	end
	return entry.count
end

-- Weak Points trwaja 10 s (Eagle Eye: dluzej); nowy odswieza czas wszystkich na wrogu.
function RANGER.weakDuration(player)
	local ms = RANGER.weakPoints.durationMs
	if RANGER.auraActive(player, "Eagle Eye") then
		ms = ms + RANGER.value(player, 1005, "weakTime") * 1000
	end
	return math.floor(ms)
end

function RANGER.addWeak(player, target, count)
	if not RANGER.alive(target) then
		return 0
	end
	local total = math.min(RANGER.weakPoints.max, RANGER.weakOf(target) + (count or 1))
	state().weak[target:getId()] = {count = total, expires = now() + RANGER.weakDuration(player)}
	target:getPosition():sendMagicEffect(RANGER.effects.weakGain)
	return total
end

-- Zjada Weak Points (liczba albo "all"); zwraca ile zjedzono. Hunter's Mark leczy za kazdy.
function RANGER.consumeWeak(player, target, count)
	local have = RANGER.weakOf(target)
	if have <= 0 then
		return 0
	end
	local used = count == "all" and have or math.min(have, count)
	if used <= 0 then
		return 0
	end
	local id = target:getId()
	if have - used > 0 then
		state().weak[id].count = have - used
	else
		state().weak[id] = nil
	end
	local mark = state().mark[player:getId()]
	if mark and mark.cid == id and mark.expires > now() then
		local heal = math.floor(player:getMaxHealth() * RANGER.value(player, 1002, "heal") * used / 100)
		if heal > 0 then
			player:addHealth(heal)
			player:getPosition():sendMagicEffect(RANGER.effects.heal)
		end
	end
	target:getPosition():sendMagicEffect(RANGER.effects.weakConsume)
	return used
end

function RANGER.perfectAimBonus(player)
	if RANGER.buffActive(player, "perfectAim") then
		return RANGER.value(player, 1012, "weak")
	end
	return 0
end

-- ------------------------------------------------------------------
-- Far Shot, sztuczki, trafienie czarem
-- ------------------------------------------------------------------

-- Premia Far Shot w % dla celu: perTile za kazda kratke ponad pierwsza (najwyzej 6). Perfect Aim:
-- kazdy cel jak z 7 kratek. factor = mnoznik premii (dawny Snipe: 2).
function RANGER.farShotBonus(player, target, factor)
	local perTile = RANGER.passive(player, 1008, "perTile")
	if perTile <= 0 then
		return 0, 0
	end
	local tiles = distance(player:getPosition(), target:getPosition())
	if RANGER.buffActive(player, "perfectAim") then
		tiles = RANGER.farShot.perfectAimTiles
	end
	local counted = math.max(0, math.min(RANGER.farShot.maxTiles, tiles - 1))
	return counted * perTile * (factor or 1), tiles
end

-- Far Shot: trafienie z 5+ kratek oddaje mane (najwyzej raz na sekunde - lancuchy mialy by z tego
-- darmowa mane).
function RANGER.farShotMana(player, tiles)
	local mana = math.floor(RANGER.passive(player, 1008, "mana"))
	if mana <= 0 or tiles < RANGER.farShot.manaFromTiles then
		return 0
	end
	local id = player:getId()
	local last = state().farShotManaAt[id]
	if last and now() - last < RANGER.farShot.manaIntervalMs then
		return 0
	end
	state().farShotManaAt[id] = now()
	player:addMana(mana)
	return mana
end

-- Ostatnia sztuczka gracza (Barrage ja kopiuje).
function RANGER.rememberTrick(player, kind)
	state().trick[player:getId()] = {kind = kind, at = now()}
end

function RANGER.recentTrick(player)
	local entry = state().trick[player:getId()]
	if entry and now() - entry.at <= RANGER.tricks.memoryMs then
		return entry.kind
	end
	return nil
end

-- Jedno trafienie czarem Rangera. percent = % obrazen broni. opts:
--   element   "physical" (domyslnie), "poison" albo "fire"
--   bow       czar z luku (domyslnie tak): Far Shot, Venom Coat, Wild Fury, Perfect Aim
--   from      pozycja, z ktorej leci pocisk (lancuch, odlamek); anim = efekt lotu, effect = trafienia
--   trick     odlamek / odbicie / rykoszet - premia z Fletcher's Craft
--   consume   ile Weak Points zjada (liczba albo "all"); weakExtra = dodatek % za sztuke ponad bazowe 20
--   farShot   mnoznik premii Far Shot (dawny Snipe: 2); bonus = dodatkowy % (np. Piercing Shot)
--   stacks    stosy trucizny (Venom Coat dodaje 1 do czarow z luku)
-- Zwraca (srednie obrazenia > 0, zjedzone Weak Points).
function RANGER.hit(player, target, spellId, percent, opts)
	opts = opts or {}
	if not RANGER.alive(target) then
		return 0, 0
	end
	local bow = opts.bow ~= false
	local element = opts.element or "physical"
	local pct = percent * (1 + (opts.bonus or 0) / 100)
	local from = opts.from or player:getPosition()
	local targetPos = target:getPosition()
	local tiles = 0
	if bow then
		local bonus
		bonus, tiles = RANGER.farShotBonus(player, target, opts.farShot)
		pct = pct * (1 + bonus / 100)
	end
	if opts.trick then
		pct = pct * (1 + RANGER.passive(player, 1011, "trick") / 100)
	end
	local consumed = 0
	if opts.consume and opts.consume ~= 0 then
		consumed = RANGER.consumeWeak(player, target, opts.consume)
		if consumed > 0 then
			local per = RANGER.weakPoints.bonus + (opts.weakExtra or 0) + RANGER.perfectAimBonus(player)
			pct = pct * (1 + consumed * per / 100)
		end
	end

	local minimum, maximum = RANGER.scaled(player, pct, element)
	if opts.anim then
		from:sendDistanceEffect(targetPos, opts.anim)
	end
	RANGER.strike(player, target, RANGER.combatOf(element), minimum, maximum, opts.effect)
	local average = -(minimum + maximum) / 2

	if bow then
		RANGER.farShotMana(player, tiles)
		if RANGER.buffActive(player, "perfectAim") then
			RANGER.addWeak(player, target, 1)
		end
	end
	local stacks = opts.stacks or 0
	if bow and RANGER.auraActive(player, "Venom Coat") then
		stacks = stacks + 1
	end
	if stacks > 0 and RANGER.alive(target) then
		RANGER.addPoison(player, target, average, stacks)
	end
	if bow then
		RANGER.furyBite(player, target)
	end
	return average, consumed
end

-- Lancuch od wroga do wroga: najblizszy nietrafiony wrog w promieniu. opts.consume (domyslnie 1),
-- opts.extraPerWeak - ile dodatkowych odbic daje zjedzony Weak Point (Ricochet: 1).
function RANGER.chain(player, spellId, fromPos, count, radius, percent, hitSet, opts)
	opts = opts or {}
	local position, hits, safety = fromPos, 0, 0
	while count > 0 and safety < RANGER.tricks.maxChain do
		safety = safety + 1
		local nextTarget = RANGER.nearestEnemy(player, position, radius, hitSet)
		if not nextTarget then
			break
		end
		hitSet[nextTarget:getId()] = true
		local nextPos = nextTarget:getPosition()
		local _, consumed = RANGER.hit(player, nextTarget, spellId, percent, {from = position, trick = true,
			anim = opts.anim or RANGER.effects.arrow, effect = opts.effect, consume = opts.consume or 1,
			stacks = opts.stacks})
		count = count - 1 + consumed * (opts.extraPerWeak or 0)
		hits = hits + 1
		position = nextPos
	end
	return hits, position
end

-- Odlamki (Split Arrow): `count` strzal z pozycji celu do roznych wrogow w promieniu.
function RANGER.split(player, spellId, fromPos, count, percent, hitSet)
	local hits = 0
	for _ = 1, count do
		local enemy = RANGER.nearestEnemy(player, fromPos, RANGER.tricks.splitRadius, hitSet)
		if not enemy then
			break
		end
		hitSet[enemy:getId()] = true
		RANGER.hit(player, enemy, spellId, percent, {from = fromPos, trick = true, anim = RANGER.effects.arrow, consume = 1})
		hits = hits + 1
	end
	return hits
end

-- Perfect Aim: kazda strzala czaru Deadeye odbija sie do 2 kolejnych wrogow.
function RANGER.perfectAimTail(player, spellId, fromPos, percent, hitSet)
	if not RANGER.buffActive(player, "perfectAim") then
		return 0
	end
	return RANGER.chain(player, spellId, fromPos, RANGER.perfectAim.bounces, RANGER.tricks.bounceRadius, percent, hitSet)
end

function RANGER.extraTricks(player)
	return RANGER.steps(RANGER.points(player, 1011))
end

-- ------------------------------------------------------------------
-- Trucizna w stosach (Pathfinder)
-- ------------------------------------------------------------------

function RANGER.maxStacks(player)
	local points = RANGER.points(player, 1211)
	return RANGER.poison.maxStacks + (points >= 10 and 10 or (points >= 5 and 5 or 0))
end

function RANGER.poisonBonus(player)
	local bonus = RANGER.passive(player, 1211, "poison")
	if RANGER.auraActive(player, "Venom Coat") then
		bonus = bonus + RANGER.value(player, 1203, "poison")
	end
	return bonus
end

-- Ile tickow (sekund) trwa stos: 5 s + Virulence (ulamki sekundy sie nie licza).
function RANGER.poisonTicks(player)
	local ms = RANGER.poison.durationMs + RANGER.passive(player, 1211, "duration") * 1000
	return math.max(1, math.floor(ms / RANGER.poison.tickMs + 1e-6))
end

-- Obrazenia stosu na tick z laczmej wartosci stosu (bazowe 5 s), z premiami do trucizny.
function RANGER.stackFromTotal(player, total)
	local boosted = total * (1 + RANGER.poisonBonus(player) / 100)
	return math.max(1, math.floor(boosted * RANGER.poison.tickMs / RANGER.poison.durationMs + 0.5))
end

-- Stos z trafienia: 30% obrazen trafienia (hit > 0).
function RANGER.stackFromHit(player, hit)
	return RANGER.stackFromTotal(player, hit * RANGER.poison.percentOfHit / 100)
end

function RANGER.poisonOf(target)
	local entry = state().poison[target:getId()]
	return entry and #entry.stacks or 0
end

local poisonTick

-- Naklada `count` stosow; perTick podany wprost (kopie Plague, chmura) albo liczony z trafienia.
-- Stos ponad limit wypiera najslabszy. Zwraca liczbe stosow na celu.
function RANGER.addPoison(player, target, hit, count, perTick)
	if not RANGER.alive(target) or (count or 0) <= 0 then
		return 0
	end
	perTick = perTick or RANGER.stackFromHit(player, hit or 0)
	local id = target:getId()
	local entry = state().poison[id]
	if not entry then
		entry = {stacks = {}}
		state().poison[id] = entry
	end
	local ticks = RANGER.poisonTicks(player)
	local limit = RANGER.maxStacks(player)
	for _ = 1, count do
		state().seq = state().seq + 1
		entry.stacks[#entry.stacks + 1] = {owner = player:getId(), perTick = perTick, ticks = ticks, seq = state().seq}
		while #entry.stacks > limit do
			local weakest = 1
			for i = 2, #entry.stacks do
				local a, b = entry.stacks[i], entry.stacks[weakest]
				if a.perTick * a.ticks < b.perTick * b.ticks then
					weakest = i
				end
			end
			table.remove(entry.stacks, weakest)
		end
	end
	if not entry.running then
		entry.running = true
		addEvent(poisonTick, RANGER.poison.tickMs, id)
	end
	return #entry.stacks
end

function RANGER.isPlagued(target)
	local entry = state().poison[target:getId()]
	return entry ~= nil and entry.plague ~= nil and entry.plague.expires > now()
end

function RANGER.plagueOn(player, target, copyPercent)
	local id = target:getId()
	local entry = state().poison[id]
	if not entry then
		entry = {stacks = {}}
		state().poison[id] = entry
	end
	entry.plague = {owner = player:getId(), copy = copyPercent,
		expires = now() + RANGER.plague.durationMs, next = now() + RANGER.plague.intervalMs}
	if not entry.running then
		entry.running = true
		addEvent(poisonTick, RANGER.poison.tickMs, id)
	end
end

-- Plague: co 2 s 3 najnowsze stosy (Y% sily) przechodza na najblizszego niezarazonego wroga w 3 kratkach.
function RANGER.plagueTick(creature, entry)
	local plague = entry.plague
	if not plague then
		return nil
	end
	if plague.expires <= now() then
		entry.plague = nil
		return nil
	end
	if now() < plague.next then
		return nil
	end
	plague.next = plague.next + RANGER.plague.intervalMs
	local owner = Player(plague.owner)
	if not owner or #entry.stacks == 0 then
		return nil
	end
	local newest = {}
	for _, stack in ipairs(entry.stacks) do
		newest[#newest + 1] = stack
	end
	table.sort(newest, function(a, b) return a.seq > b.seq end)
	local position = creature:getPosition()
	local exclude = {[creature:getId()] = true}
	local victim
	for _, enemy in ipairs(RANGER.enemiesInArea(owner, position, RANGER.plague.radius)) do
		if not exclude[enemy:getId()] and not RANGER.isPlagued(enemy) and position:isSightClear(enemy:getPosition())
				and (not victim or distance(enemy:getPosition(), position) < distance(victim:getPosition(), position)) then
			victim = enemy
		end
	end
	if not victim then
		return nil
	end
	position:sendDistanceEffect(victim:getPosition(), RANGER.effects.vial)
	for i = 1, math.min(RANGER.plague.copies, #newest) do
		RANGER.addPoison(owner, victim, nil, 1, math.max(1, math.floor(newest[i].perTick * plague.copy / 100)))
	end
	RANGER.plagueOn(owner, victim, plague.copy)
	return victim
end

-- Tick trucizny: kazdy wlasciciel stosow zadaje swoja sume (obrazenia ziemi, origin = stan).
-- W Caustic Cloud stosy nie wygasaja.
poisonTick = function(cid)
	local entry = state().poison[cid]
	if not entry then
		return
	end
	local creature = Creature(cid)
	if not RANGER.alive(creature) then
		state().poison[cid] = nil
		return
	end
	local hold = RANGER.inCloud(creature:getPosition())
	local byOwner, order = {}, {}
	for i = #entry.stacks, 1, -1 do
		local stack = entry.stacks[i]
		if not byOwner[stack.owner] then
			byOwner[stack.owner] = 0
			order[#order + 1] = stack.owner
		end
		byOwner[stack.owner] = byOwner[stack.owner] + stack.perTick
		if not hold then
			stack.ticks = stack.ticks - 1
		end
		if stack.ticks <= 0 then
			table.remove(entry.stacks, i)
		end
	end
	RANGER.plagueTick(creature, entry)
	for _, owner in ipairs(order) do
		local amount = math.floor(byOwner[owner])
		local attacker = Player(owner) and owner or 0
		doTargetCombat(attacker, creature, COMBAT_EARTHDAMAGE, -amount, -amount, RANGER.effects.poison, ORIGIN_CONDITION)
	end
	if RANGER.alive(Creature(cid)) and (#entry.stacks > 0 or RANGER.isPlagued(creature)) then
		addEvent(poisonTick, RANGER.poison.tickMs, cid)
	else
		state().poison[cid] = nil
	end
end
RANGER.poisonTick = poisonTick

-- ------------------------------------------------------------------
-- Pnacza (Entangle) - paraliz do zera szybkosci
-- ------------------------------------------------------------------

function RANGER.entangle(player, target, ms)
	if not RANGER.alive(target) then
		return false
	end
	ms = math.floor(ms + RANGER.passive(player, 1111, "root") * 1000 + 0.5)
	local condition = Condition(CONDITION_PARALYZE, CONDITIONID_COMBAT)
	condition:setParameter(CONDITION_PARAM_SUBID, RANGER.entangleRules.subId)
	condition:setParameter(CONDITION_PARAM_TICKS, ms)
	condition:setFormula(-1, 0, -1, 0) -- cala szybkosc bazowa w dol = stoi w miejscu
	if target:addCondition(condition) == false then
		return false -- odporny na paraliz
	end
	local id = target:getId()
	state().entangled[id] = math.max(state().entangled[id] or 0, now() + ms)
	target:getPosition():sendMagicEffect(RANGER.effects.entangle)
	return true
end

function RANGER.isEntangled(target)
	local id = target:getId()
	local expires = state().entangled[id]
	if not expires then
		return false
	end
	if expires <= now() then
		state().entangled[id] = nil
		return false
	end
	return true
end

function RANGER.freeEntangled(target)
	target:removeCondition(CONDITION_PARALYZE, CONDITIONID_COMBAT, RANGER.entangleRules.subId)
	state().entangled[target:getId()] = nil
end

-- ------------------------------------------------------------------
-- Flask Charges (Pathfinder)
-- ------------------------------------------------------------------

function RANGER.flaskOf(player)
	return state().flask[player:getId()] or 0
end

function RANGER.addFlask(player, count, quiet)
	local total = math.min(RANGER.flask.max, RANGER.flaskOf(player) + (count or 1))
	state().flask[player:getId()] = total
	if not quiet then
		tell(player, string.format("Flask Charges: %d/%d.", total, RANGER.flask.max))
	end
	return total
end

-- Wydaje ladunki (liczba albo "all"); zwraca ile poszlo.
function RANGER.spendFlask(player, count)
	local have = RANGER.flaskOf(player)
	local used = count == "all" and have or math.min(have, count)
	if used <= 0 then
		return 0
	end
	state().flask[player:getId()] = have - used
	tell(player, string.format("Flask Charges: %d/%d.", have - used, RANGER.flask.max))
	return used
end

-- Pathfinder = ma punkty w ktorymkolwiek czarze drzewka 1201-1212 (ladunki to jego mechanika).
function RANGER.usesFlasks(player)
	for id = 1201, 1212 do
		if RANGER.points(player, id) > 0 then
			return true
		end
	end
	return false
end

-- ------------------------------------------------------------------
-- Towarzysz (Warden)
-- ------------------------------------------------------------------

function RANGER.growthOf(player)
	if STORAGE_MIGRATION then
		STORAGE_MIGRATION.ensure(player)
	end
	return math.max(0, player:getStorageValue(RANGER.storage.growth))
end

function RANGER.stageOf(growth)
	local stages = RANGER.companion.stages
	for i = #stages, 1, -1 do
		if growth >= stages[i].growth then
			return i, stages[i]
		end
	end
	return 1, stages[1]
end

-- Mnoznik zycia i obrazen z etapu: +25% (i Primal Growth) za kazdy etap ponad pierwszy.
function RANGER.stageMultiplier(player)
	local stage = RANGER.stageOf(RANGER.growthOf(player))
	local per = RANGER.companion.stageBonus + RANGER.passive(player, 1106, "stage")
	return 1 + (stage - 1) * per / 100
end

function RANGER.companionOf(player)
	local entry = state().companion[player:getId()]
	if not entry or not entry.cid then
		return nil
	end
	local creature = Creature(entry.cid)
	if not RANGER.alive(creature) then
		return nil
	end
	return creature
end

function RANGER.isCompanionOf(player, creature)
	local entry = state().companion[player:getId()]
	return entry ~= nil and entry.cid ~= nil and creature ~= nil and creature:getId() == entry.cid
end

function RANGER.companionMaxHealth(player)
	local life = RANGER.value(player, 1102, "life") * RANGER.stageMultiplier(player)
	if RANGER.buffActive(player, "spirit") then
		life = life * (1 + RANGER.value(player, 1109, "life") / 100)
	end
	return math.max(1, math.floor(player:getMaxHealth() * life / 100))
end

-- Wyglad, nazwa i maksymalne zycie wedlug etapu (Spirit Bear ma pierwszenstwo). Zachowuje % zycia.
function RANGER.updateCompanion(player, fullHeal)
	local companion = RANGER.companionOf(player)
	if not companion then
		return nil
	end
	local _, stage = RANGER.stageOf(RANGER.growthOf(player))
	local look = RANGER.buffActive(player, "spirit") and RANGER.companion.spirit or stage
	companion:setOutfit({lookType = look.lookType})
	if companion.rename then
		companion:rename(look.name, "a " .. look.name:lower())
	end
	local oldMax = math.max(1, companion:getMaxHealth())
	local ratio = companion:getHealth() / oldMax
	local newMax = RANGER.companionMaxHealth(player)
	companion:setMaxHealth(newMax)
	-- addHealth z wartoscia ujemna to w silniku obrazenia (COMBAT_UNDEFINEDDAMAGE) - tylko w gore;
	-- spadek zalatwia setMaxHealth, ktory przycina zycie do nowego maksimum.
	local wanted = fullHeal and newMax or math.max(1, math.floor(newMax * ratio + 0.5))
	if wanted > companion:getHealth() then
		companion:addHealth(wanted - companion:getHealth())
	end
	return companion
end

function RANGER.summonCompanion(player, quiet)
	local monster = Game.createMonster(RANGER.companion.monster, player:getPosition(), true, false)
	if not monster then
		if not quiet then
			cancel(player, "There is no room for your companion.")
		end
		return nil
	end
	monster:setMaster(player)
	-- jak przywolania z czarow: bez lootu i zwlok (Creature::dropCorpse wola wtedy onDeath i daje POFF)
	if monster.setDropLoot then
		monster:setDropLoot(false)
	end
	monster:registerEvent("RangerCompanionHealth")
	monster:registerEvent("RangerCompanionDeath")
	local entry = state().companion[player:getId()] or {fraction = 0}
	entry.cid, entry.deathAt = monster:getId(), nil
	state().companion[player:getId()] = entry
	player:setStorageValue(RANGER.storage.called, 1)
	RANGER.updateCompanion(player, true)
	monster:getPosition():sendMagicEffect(RANGER.effects.summon)
	if not quiet then
		local _, stage = RANGER.stageOf(RANGER.growthOf(player))
		tell(player, string.format("Your %s answers the call (Growth %d).", stage.name, RANGER.growthOf(player)))
	end
	return monster
end

function RANGER.dismissCompanion(player, quiet)
	local companion = RANGER.companionOf(player)
	if companion then
		companion:getPosition():sendMagicEffect(CONST_ME_POFF)
		companion:remove()
	end
	state().companion[player:getId()] = nil
	player:setStorageValue(RANGER.storage.called, 0)
	if not quiet then
		tell(player, "Your companion returns to the wild.")
	end
end

-- Growth: Primal Growth przyspiesza; nowy etap zmienia wyglad, zycie i obrazenia.
function RANGER.addGrowth(player, amount)
	local entry = state().companion[player:getId()]
	if not entry then
		return 0
	end
	local total = amount * (1 + RANGER.passive(player, 1106, "growth") / 100) + (entry.fraction or 0)
	local whole = math.floor(total)
	entry.fraction = total - whole
	if whole <= 0 then
		return 0
	end
	local before = RANGER.growthOf(player)
	local after = math.min(RANGER.companion.maxGrowth, before + whole)
	player:setStorageValue(RANGER.storage.growth, after)
	local oldStage = RANGER.stageOf(before)
	local newStage, stage = RANGER.stageOf(after)
	if newStage > oldStage then
		tell(player, string.format("Your companion grows into a %s!", stage.name))
		local companion = RANGER.updateCompanion(player, true)
		if companion then
			companion:getPosition():sendMagicEffect(RANGER.effects.growth)
		end
	end
	return after - before
end

-- Przedzial ugryzienia (dodatni): percent % obrazen broni razy etap; Thorn Shot wzmacnia nastepne
-- ugryzienie tego celu.
function RANGER.biteRange(player, target, percent)
	percent = percent * RANGER.stageMultiplier(player)
	local thorn = state().thorn[player:getId()]
	if thorn and target and thorn.cid == target:getId() and thorn.expires > now() then
		percent = percent * (1 + RANGER.value(player, 1101, "bite") / 100)
		state().thorn[player:getId()] = nil
	end
	local minimum, maximum = RANGER.scaled(player, percent, "physical")
	return -minimum, -maximum
end

-- Ugryzienie zadane skryptem (Pounce, Wild Fury, zamach niedzwiedzia) - od gracza, typ fizyczny.
function RANGER.bite(player, target, percent, effect)
	local low, high = RANGER.biteRange(player, target, percent)
	RANGER.strike(player, target, COMBAT_PHYSICALDAMAGE, -low, -high, effect or RANGER.effects.bite)
	return (low + high) / 2
end

-- Skok towarzysza obok celu (rozkazy). Zwraca true, gdy stoi juz obok albo skoczyl.
function RANGER.leap(companion, target)
	local from, to = companion:getPosition(), target:getPosition()
	if from.z ~= to.z then
		return false
	end
	if distance(from, to) <= 1 then
		return true
	end
	local spot = RANGER.freeTileNear(companion, target, from)
	if not spot then
		return false
	end
	from:sendDistanceEffect(spot, RANGER.effects.thorn)
	companion:teleportTo(spot, true)
	return true
end

-- Wild Fury: kazde trafienie czarem z luku = skok i ugryzienie (raz na 0.5 s), dodatkowy Growth.
function RANGER.furyBite(player, target)
	if not RANGER.buffActive(player, "fury") or not RANGER.alive(target) then
		return false
	end
	local buffs = buffsOf(player)
	if buffs.furyBite and now() - buffs.furyBite < RANGER.wildFury.intervalMs then
		return false
	end
	local companion = RANGER.companionOf(player)
	if not companion or not RANGER.leap(companion, target) then
		return false
	end
	buffs.furyBite = now()
	if companion.selectTarget then
		companion:selectTarget(target)
	end
	RANGER.bite(player, target, RANGER.value(player, 1110, "bite"))
	RANGER.addGrowth(player, RANGER.companion.furyGrowth)
	return true
end

-- Great Bear i Spirit Bear: ugryzienie trafia tez wrogow wokol towarzysza (3x3); Spirit Bear oplata.
function RANGER.companionSwipes(player)
	return RANGER.buffActive(player, "spirit") or RANGER.stageOf(RANGER.growthOf(player)) >= #RANGER.companion.stages
end

function RANGER.swipe(playerId, mainId, amount)
	local player = Player(playerId)
	local companion = player and RANGER.companionOf(player)
	if not companion then
		return 0
	end
	local spirit = RANGER.buffActive(player, "spirit")
	local hits = 0
	for _, enemy in ipairs(RANGER.enemiesInArea(player, companion:getPosition(), RANGER.companion.swipeRadius)) do
		if enemy:getId() ~= mainId then
			RANGER.strike(player, enemy, COMBAT_PHYSICALDAMAGE, -amount, -amount, RANGER.effects.bite)
			hits = hits + 1
		end
		if spirit then
			RANGER.entangle(player, enemy, RANGER.companion.spiritRootMs)
		end
	end
	return hits
end

-- Hak creaturescripts/ranger_companion.lua: Nature's Ward (mniej obrazen przy graczu) i Heart of the
-- Forest (towarzysz nie ginie).
function RANGER.companionHealthChange(creature, attacker, primary, primaryType, secondary, secondaryType, origin)
	if primaryType == COMBAT_HEALING or (primary <= 0 and secondary <= 0) then
		return primary, primaryType, secondary, secondaryType
	end
	local master = creature:getMaster()
	local player = master and master:getPlayer()
	if not player or not RANGER.isCompanionOf(player, creature) then
		return primary, primaryType, secondary, secondaryType
	end
	if RANGER.auraActive(player, "Nature's Ward")
			and distance(player:getPosition(), creature:getPosition()) <= RANGER.natureWard.range then
		local factor = 1 - RANGER.value(player, 1108, "reduction") / 100
		primary = math.floor(primary * factor + 0.5)
		secondary = math.floor(secondary * factor + 0.5)
	end
	if RANGER.buffActive(player, "heart") then
		local room = creature:getHealth() - 1
		if primary + secondary > room then
			primary = math.max(0, math.min(primary, room))
			secondary = math.max(0, math.min(secondary, room - primary))
		end
	end
	return primary, primaryType, secondary, secondaryType
end

-- Smierc towarzysza: -10% Growth (bez cofania etapu), przywolanie dopiero po 30 s.
function RANGER.companionDeath(creature)
	local master = creature:getMaster()
	local player = master and master:getPlayer()
	if not player or not RANGER.isCompanionOf(player, creature) then
		return false
	end
	local growth = RANGER.growthOf(player)
	local stage = RANGER.stageOf(growth)
	local floorGrowth = RANGER.companion.stages[stage].growth
	local lost = math.floor(growth * RANGER.companion.deathLoss / 100)
	player:setStorageValue(RANGER.storage.growth, math.max(floorGrowth, growth - lost))
	local entry = state().companion[player:getId()]
	entry.cid, entry.deathAt = nil, now()
	player:setStorageValue(RANGER.storage.called, 0)
	tell(player, string.format("Your companion has fallen. You can call it again in %d seconds.",
		math.floor(RANGER.companion.respawnMs / 1000)))
	return true
end

-- ------------------------------------------------------------------
-- Strefy na ziemi (Caustic Cloud), slad Trailblazera, przebieg gracza
-- ------------------------------------------------------------------

function RANGER.addZone(player, zone)
	local id = player:getId()
	local zones = state().zones[id] or {}
	zones[#zones + 1] = zone
	state().zones[id] = zones
	return zone
end

function RANGER.inCloud(position)
	for _, zones in pairs(state().zones) do
		for _, zone in ipairs(zones) do
			if zone.kind == "cloud" and zone.expires > now() and zone.center.z == position.z
					and distance(zone.center, position) <= zone.radius then
				return true
			end
		end
	end
	return false
end

local function areaTiles(center, radius)
	local tiles = {}
	for dx = -radius, radius do
		for dy = -radius, radius do
			tiles[#tiles + 1] = Position(center.x + dx, center.y + dy, center.z)
		end
	end
	return tiles
end
RANGER.areaTiles = areaTiles

function RANGER.zonesTick(player, showEffects)
	local id = player:getId()
	local zones = state().zones[id]
	if not zones then
		return
	end
	for i = #zones, 1, -1 do
		local zone = zones[i]
		if zone.expires <= now() then
			table.remove(zones, i)
		elseif zone.kind == "cloud" then
			for _, enemy in ipairs(RANGER.enemiesInArea(player, zone.center, zone.radius)) do
				RANGER.addPoison(player, enemy, nil, 1, zone.perTick)
			end
			if showEffects then
				for _, pos in ipairs(areaTiles(zone.center, zone.radius)) do
					pos:sendMagicEffect(RANGER.effects.cloud)
				end
			end
		end
	end
	if #zones == 0 then
		state().zones[id] = nil
	end
end

-- Trailblazer: kratki, po ktorych gracz przeszedl (z dziurami wypelnionymi linia), zyja 3 s.
function RANGER.trailSample(player)
	if RANGER.points(player, 1208) < 1 then
		state().trail[player:getId()] = nil
		return
	end
	local id = player:getId()
	local trail = state().trail[id]
	local position = player:getPosition()
	if not trail then
		state().trail[id] = {last = position, tiles = {}}
		return
	end
	local last = trail.last
	trail.last = position
	if samePosition(last, position) or last.z ~= position.z or distance(last, position) > 4 then
		return
	end
	local path = {last}
	for _, pos in ipairs(RANGER.lineTiles(last, position, distance(last, position))) do
		path[#path + 1] = pos
	end
	for _, pos in ipairs(path) do
		local tile = Tile(pos)
		if tile and not tile:hasFlag(TILESTATE_PROTECTIONZONE) and not samePosition(pos, position) then
			local key = positionKey(pos)
			if not trail.tiles[key] then
				pos:sendMagicEffect(RANGER.effects.trail)
			end
			trail.tiles[key] = {pos = pos, expires = now() + RANGER.trail.durationMs}
		end
	end
end

-- Co sekunde: wrogowie na sladzie dostaja stos trucizny i spowolnienie.
function RANGER.trailTick(player)
	local trail = state().trail[player:getId()]
	if not trail then
		return 0
	end
	local hit = 0
	local slow = RANGER.passive(player, 1208, "slow")
	local perTick = RANGER.stackFromHit(player, RANGER.weaponHit(player, RANGER.trail.stackPercent, "poison"))
	for key, entry in pairs(trail.tiles) do
		if entry.expires <= now() then
			trail.tiles[key] = nil
		else
			for _, enemy in ipairs(RANGER.enemiesOnTiles(player, {entry.pos})) do
				RANGER.addPoison(player, enemy, nil, 1, perTick)
				local condition = Condition(CONDITION_PARALYZE, CONDITIONID_COMBAT)
				condition:setParameter(CONDITION_PARAM_SUBID, RANGER.trail.slowSubId)
				condition:setParameter(CONDITION_PARAM_TICKS, RANGER.trail.slowMs)
				condition:setFormula(-slow / 100, 0, -slow / 100, 0)
				enemy:addCondition(condition)
				hit = hit + 1
			end
		end
	end
	return hit
end

-- Trailblazer: +X% szybkosci ruchu. changeSpeed (nie warunek haste - paraliz zdejmuje haste,
-- a haste paraliz). Nie zapisuje sie: przy logowaniu refresh dodaje od nowa.
function RANGER.applyTrailblazerSpeed(player)
	local id = player:getId()
	local wanted = 0
	local percent = RANGER.passive(player, 1208, "speed")
	if percent > 0 then
		wanted = math.floor(player:getBaseSpeed() * percent / 100)
	end
	local applied = state().trailSpeed[id] or 0
	if wanted ~= applied then
		player:changeSpeed(wanted - applied)
		state().trailSpeed[id] = wanted ~= 0 and wanted or nil
	end
	return wanted
end

-- Deep Roots: regeneracja za kazdego oplatanego wroga w 5 kratkach (najwyzej 5).
function RANGER.deepRootsTick(player)
	local regen = RANGER.passive(player, 1111, "regen")
	if regen <= 0 then
		return 0
	end
	local count = 0
	for _, enemy in ipairs(RANGER.enemiesInArea(player, player:getPosition(), RANGER.deepRoots.radius)) do
		if RANGER.isEntangled(enemy) then
			count = count + 1
		end
	end
	count = math.min(count, RANGER.deepRoots.maxEnemies)
	if count == 0 then
		return 0
	end
	player:addHealth(math.max(1, math.floor(player:getMaxHealth() * regen * count / 100)))
	local companion = RANGER.companionOf(player)
	if companion then
		companion:addHealth(math.max(1, math.floor(companion:getMaxHealth() * regen * count / 100)))
	end
	return count
end

-- Heart of the Forest: pnacza wokol towarzysza co sekunde (oplatanie + obrazenia).
function RANGER.heartTick(player)
	if not RANGER.buffActive(player, "heart") then
		return 0
	end
	local companion = RANGER.companionOf(player)
	if not companion then
		return 0
	end
	local center = companion:getPosition()
	for _, pos in ipairs(areaTiles(center, RANGER.heart.radius)) do
		pos:sendMagicEffect(RANGER.effects.vines)
	end
	local percent = RANGER.value(player, 1112, "damage")
	local hits = 0
	for _, enemy in ipairs(RANGER.enemiesInArea(player, center, RANGER.heart.radius)) do
		RANGER.entangle(player, enemy, RANGER.heart.rootMs)
		RANGER.hit(player, enemy, 1112, percent, {bow = false, effect = RANGER.effects.vines})
		hits = hits + 1
	end
	return hits
end

-- Nature's Ward: towarzysz daleko od gracza biegnie szybciej.
function RANGER.natureWardTick(player)
	local companion = RANGER.companionOf(player)
	if not companion then
		return false
	end
	if distance(companion:getPosition(), player:getPosition()) <= RANGER.natureWard.range then
		return false
	end
	local speed = RANGER.value(player, 1108, "speed") / 100
	local condition = Condition(CONDITION_HASTE, CONDITIONID_COMBAT)
	condition:setParameter(CONDITION_PARAM_SUBID, RANGER.natureWard.hasteSubId)
	condition:setParameter(CONDITION_PARAM_TICKS, RANGER.natureWard.hasteMs)
	condition:setFormula(speed, 0, speed, 0)
	companion:addCondition(condition)
	return true
end

-- Raz na sekunde: towarzysz (powrot po logowaniu / zgubieniu), koniec Spirit Bear, Heart of the
-- Forest, Deep Roots, slad, chmury, sprzatanie.
function RANGER.secondTick(player)
	local id = player:getId()
	local entry = state().companion[id]
	if RANGER.points(player, 1102) >= 1 and player:getStorageValue(RANGER.storage.called) == 1
			and not RANGER.companionOf(player) and not RANGER.inProtectionZone(player)
			and not (entry and entry.deathAt and now() - entry.deathAt < RANGER.companion.respawnMs) then
		RANGER.summonCompanion(player, true)
	end
	local buffs = state().buffs[id]
	if buffs and buffs.spirit and buffs.spirit <= now() then
		buffs.spirit = nil
		RANGER.updateCompanion(player, false)
		tell(player, "The bear spirit leaves your companion.")
	end
	RANGER.heartTick(player)
	RANGER.deepRootsTick(player)
	RANGER.trailTick(player)
	local hb = state().heartbeat[id]
	RANGER.zonesTick(player, hb and hb.beat % 4 == 0)
	if now() - state().lastSweep >= RANGER.sweepMs then
		state().lastSweep = now()
		for cid, entryWeak in pairs(state().weak) do
			if entryWeak.expires <= now() or not Creature(cid) then
				state().weak[cid] = nil
			end
		end
		for cid, expires in pairs(state().entangled) do
			if expires <= now() or not Creature(cid) then
				state().entangled[cid] = nil
			end
		end
	end
end

local function heartbeat(playerId, token)
	local hb = state().heartbeat[playerId]
	local player = Player(playerId)
	if not hb or hb.token ~= token or not player or not RANGER.isRanger(player) then
		if hb and hb.token == token then
			state().heartbeat[playerId] = nil
		end
		return
	end
	hb.beat = hb.beat + 1
	local ok, err = pcall(RANGER.trailSample, player)
	if ok and hb.beat % 2 == 0 then
		ok, err = pcall(RANGER.secondTick, player)
	end
	if not ok then
		print("[RANGER] heartbeat: " .. tostring(err))
	end
	addEvent(heartbeat, RANGER.heartbeatMs, playerId, token)
end
RANGER.heartbeat = heartbeat

function RANGER.ensureHeartbeat(player)
	local id = player:getId()
	if state().heartbeat[id] then
		return false
	end
	local token = newToken()
	state().heartbeat[id] = {token = token, beat = 0}
	addEvent(heartbeat, RANGER.heartbeatMs, id, token)
	return true
end

-- ------------------------------------------------------------------
-- Koszty recznie (czary z celownikiem)
-- ------------------------------------------------------------------

function RANGER.payMana(player, cost)
	if cost <= 0 then
		return true
	end
	if player:getMana() < cost then
		cancel(player, RANGER.messages.noMana)
		return false
	end
	player:addMana(-cost)
	player:addManaSpent(cost)
	return true
end

-- Cooldown czaru = warunek CONDITION_SPELLCOOLDOWN z subId = spellid (ten sam sprawdza silnik).
function RANGER.cooldown(player, spellId, ms)
	local condition = Condition(CONDITION_SPELLCOOLDOWN, CONDITIONID_DEFAULT)
	condition:setParameter(CONDITION_PARAM_SUBID, PROFESSION_SPELLS.spellIdOf(spellId))
	condition:setParameter(CONDITION_PARAM_TICKS, ms)
	player:addCondition(condition)
end

-- Czar z celownikiem: onCastSpell prosi o kratke (koszt z spells.xml = 0); po kliknieciu sprawdza
-- zasieg, liczy czas rzucania, a na koniec placi mane, naklada cooldown i wola action(player, pos).
function RANGER.aimed(player, spellId, action, aimSize)
	local cost = RANGER.costs[spellId]
	local name = RANGER.spells[spellId]
	if not GROUND_FX or not GROUND_FX.requestAim then
		return false
	end
	if player:getMana() < cost.mana then
		cancel(player, RANGER.messages.noMana)
		return false
	end
	GROUND_FX.requestAim(player, name, aimSize or cost.aim, function(caster, position)
		if cost.range and distance(caster:getPosition(), position) > cost.range then
			cancel(caster, RANGER.messages.tooFar)
			return
		end
		if not cost.safe and RANGER.inProtectionZone(caster) then
			cancel(caster, RANGER.messages.inPz)
			return
		end
		local function fire(c)
			if not RANGER.payMana(c, cost.mana) then
				return false
			end
			-- cdValue: cooldown zalezny od punktow (RANGER.values[id][cdValue], w sekundach) zamiast stalego cd
			local cd = cost.cdValue and math.floor(RANGER.value(c, spellId, cost.cdValue) * 1000) or cost.cd
			RANGER.cooldown(c, spellId, cd)
			action(c, position)
			return true
		end
		if cost.cast and CASTING then
			CASTING.start(caster, {spell = name, time = cost.cast, followDirection = false, range = 0},
				Variant(position), function(c)
					return fire(c)
				end)
		else
			fire(caster)
		end
	end)
	return true
end

-- Czas rzucania dla czarow bez celownika (mana i cooldown z spells.xml, CASTING oddaje je przy przerwaniu).
function RANGER.withCast(player, spellId, variant, action)
	local cost = RANGER.costs[spellId]
	if not cost or not cost.cast or not CASTING then
		return action(player, variant) == true
	end
	return CASTING.start(player, {spell = RANGER.spells[spellId], time = cost.cast}, variant, function(caster, var)
		return action(caster, var) == true
	end)
end

local function targetOf(variant)
	local target = variant and Creature(variant:getNumber())
	if RANGER.alive(target) then
		return target
	end
	return nil
end

local function needCompanion(player)
	local companion = RANGER.companionOf(player)
	if not companion then
		cancel(player, RANGER.messages.noCompanion)
	end
	return companion
end

-- ------------------------------------------------------------------
-- Czary (RANGER.casts[id] = function(player, variant) -> true, gdy czar poszedl)
-- ------------------------------------------------------------------

RANGER.casts = {}
local casts = RANGER.casts

-- Power Shot: ciezka strzala; z Weak Pointem mocniej i zwrot many.
casts[1001] = function(player, variant)
	local target = targetOf(variant)
	if not target then
		return false
	end
	local targetPos = target:getPosition()
	local percent = RANGER.value(player, 1001, "damage")
	local _, consumed = RANGER.hit(player, target, 1001, percent, {anim = RANGER.effects.heavyArrow, consume = 1,
		weakExtra = RANGER.value(player, 1001, "weak")})
	if consumed > 0 then
		local id, mana = player:getId(), RANGER.costs[1001].mana
		addEvent(function()
			local p = Player(id)
			if p then
				p:addMana(mana)
			end
		end, 100)
	end
	RANGER.perfectAimTail(player, 1001, targetPos, percent, {[target:getId()] = true})
	return true
end

-- Hunter's Mark: jeden oznaczony wrog; Weak Point teraz i co 4 s (do 3), leczenie za zjedzone.
casts[1002] = function(player, variant)
	local target = targetOf(variant)
	if not target then
		return false
	end
	local id, cid, token = player:getId(), target:getId(), newToken()
	state().mark[id] = {cid = cid, expires = now() + RANGER.huntersMark.durationMs, token = token}
	player:getPosition():sendDistanceEffect(target:getPosition(), RANGER.effects.arrow)
	target:getPosition():sendMagicEffect(RANGER.effects.mark)
	RANGER.addWeak(player, target, 1)
	local function pulse()
		local p, mark = Player(id), state().mark[id]
		if not p or not mark or mark.token ~= token or mark.expires <= now() then
			return
		end
		local t = Creature(cid)
		if not RANGER.alive(t) then
			state().mark[id] = nil
			return
		end
		RANGER.addWeak(p, t, 1)
		addEvent(pulse, RANGER.huntersMark.intervalMs)
	end
	addEvent(pulse, RANGER.huntersMark.intervalMs)
	return true
end

-- Split Arrow: strzala w cel, potem odlamki do innych wrogow w 4 kratkach.
casts[1003] = function(player, variant)
	local target = targetOf(variant)
	if not target then
		return false
	end
	local points = RANGER.activePoints(player, 1003)
	local targetPos = target:getPosition()
	local percent = RANGER.value(player, 1003, "damage")
	local hitSet = {[target:getId()] = true}
	RANGER.hit(player, target, 1003, percent, {anim = RANGER.effects.arrow, consume = 1})
	local arrows = RANGER.splitArrow.arrows + RANGER.steps(points) + RANGER.extraTricks(player)
	RANGER.split(player, 1003, targetPos, arrows, RANGER.value(player, 1003, "shard"), hitSet)
	RANGER.perfectAimTail(player, 1003, targetPos, percent, hitSet)
	RANGER.rememberTrick(player, "split")
	return true
end

-- Piercing Shot: linia 7 kratek przez wszystkich wrogow; zjedzone Weak Points wzmacniaja tych z tylu.
function RANGER.pierce(player, spellId, from, toward, length, percent, perWeak, hitSet, skipUntil)
	local bonus, hits, lastPos = 0, 0, nil
	local enemies = RANGER.enemiesOnTiles(player, RANGER.lineTiles(from, toward, length), hitSet)
	for _, enemy in ipairs(enemies) do
		local pos = enemy:getPosition()
		if not skipUntil or distance(from, pos) > skipUntil then
			hitSet[enemy:getId()] = true
			local _, consumed = RANGER.hit(player, enemy, spellId, percent, {from = from, anim = RANGER.effects.piercing,
				consume = "all", bonus = bonus})
			bonus = bonus + consumed * perWeak
			hits = hits + 1
			lastPos = pos
		end
	end
	return hits, lastPos
end

casts[1004] = function(player, variant)
	return RANGER.withCast(player, 1004, variant, function(caster, var)
		local target = targetOf(var)
		if not target then
			return false
		end
		local from = caster:getPosition()
		local length = RANGER.tricks.pierceLength + RANGER.extraTricks(caster)
		local percent = RANGER.value(caster, 1004, "damage")
		local hitSet = {}
		local _, lastPos = RANGER.pierce(caster, 1004, from, target:getPosition(), length, percent,
			RANGER.value(caster, 1004, "weak"), hitSet)
		if not hitSet[target:getId()] then
			-- zaokraglona linia ominela cel (rzadki przypadek przy przeszkodach) - cel i tak dostaje
			lastPos = target:getPosition()
			hitSet[target:getId()] = true
			RANGER.hit(caster, target, 1004, percent, {anim = RANGER.effects.piercing, consume = "all"})
		end
		RANGER.rememberTrick(caster, "pierce")
		if lastPos then
			RANGER.perfectAimTail(caster, 1004, lastPos, percent, hitSet)
		end
		return true
	end)
end

-- Eagle Eye: aura (rezerwacja 15% many) - patrz RANGER.registerAuras.
casts[1005] = function(player)
	return AURAS.toggle(player, "Eagle Eye")
end

-- Ricochet: lancuch od wroga do wroga; Weak Point dodaje odbicie.
casts[1006] = function(player, variant)
	local target = targetOf(variant)
	if not target then
		return false
	end
	local points = RANGER.activePoints(player, 1006)
	local percent = RANGER.value(player, 1006, "damage")
	local hitSet = {[target:getId()] = true}
	local targetPos = target:getPosition()
	local _, consumed = RANGER.hit(player, target, 1006, percent, {anim = RANGER.effects.arrow, consume = 1})
	local bounces = RANGER.ricochet.bounces + math.floor(points / 3) + RANGER.extraTricks(player) + consumed
	if RANGER.buffActive(player, "perfectAim") then
		bounces = bounces + RANGER.perfectAim.bounces
	end
	RANGER.chain(player, 1006, targetPos, bounces, RANGER.tricks.bounceRadius, percent, hitSet, {extraPerWeak = 1})
	RANGER.rememberTrick(player, "bounce")
	return true
end

-- Jedna strzala Barrage: kopiuje ostatnia sztuczke (rozszczepienie / przebicie / odbicie).
function RANGER.barrageArrow(player, target, percent, trick)
	local hitSet = {[target:getId()] = true}
	local targetPos = target:getPosition()
	local playerPos = player:getPosition()
	RANGER.hit(player, target, 1007, percent, {anim = RANGER.effects.arrow, consume = 1})
	if trick == "split" then
		RANGER.split(player, 1007, targetPos, 1, percent, hitSet)
	elseif trick == "pierce" then
		local length = RANGER.tricks.pierceLength + RANGER.extraTricks(player)
		RANGER.pierce(player, 1007, playerPos, targetPos, length, percent, 0, hitSet, distance(playerPos, targetPos))
	elseif trick == "bounce" then
		RANGER.chain(player, 1007, targetPos, 1, RANGER.tricks.bounceRadius, percent, hitSet)
	end
	RANGER.perfectAimTail(player, 1007, targetPos, percent, hitSet)
end

-- Barrage: salwa N strzal w 1 s; krok przerywa salwe.
casts[1007] = function(player, variant)
	local target = targetOf(variant)
	if not target then
		return false
	end
	local arrows = RANGER.barrage.arrows + RANGER.steps(RANGER.activePoints(player, 1007))
	local percent = RANGER.value(player, 1007, "damage")
	local trick = RANGER.recentTrick(player)
	local id, cid, start = player:getId(), target:getId(), player:getPosition()
	local interval = math.floor(RANGER.barrage.durationMs / arrows)
	local function arrow(i)
		local p, t = Player(id), Creature(cid)
		if not p or not RANGER.alive(t) then
			return
		end
		if not samePosition(p:getPosition(), start) then
			tell(p, "Your Barrage was interrupted.")
			return
		end
		RANGER.barrageArrow(p, t, percent, trick)
		if i < arrows then
			addEvent(arrow, interval, i + 1)
		end
	end
	arrow(1)
	return true
end

-- Rocket Bomb (dawniej Snipe): celownik 5x5, rakieta spada z nieba i wybucha ogniem. Wybuch zjada
-- wszystkie Weak Points kazdego trafionego wroga. Wyglad i przebieg: lib/core/rocket_bomb.lua.
casts[1009] = function(player)
	return RANGER.aimed(player, 1009, function(caster, position)
		ROCKET_BOMB.fire(caster, position, function(c, enemy)
			RANGER.hit(c, enemy, 1009, RANGER.value(c, 1009, "damage"), {element = "fire", consume = "all",
				weakExtra = RANGER.value(c, 1009, "weak")})
		end)
	end)
end

-- Jedno uderzenie Rain of Arrows: wrogowie w 5x5 i rykoszety do wrogow tuz za obszarem.
function RANGER.rainPulse(player, center, percent, marked)
	local radius = RANGER.rain.radius
	local reach = RANGER.rain.ricochet + RANGER.extraTricks(player)
	local hitSet, hits = {}, 0
	local tiles = areaTiles(center, radius)
	for i = 1, 4 do
		local pos = tiles[math.random(#tiles)]
		Position(pos.x - 3, pos.y - 5, pos.z):sendDistanceEffect(pos, RANGER.effects.arrow)
	end
	for _, enemy in ipairs(RANGER.enemiesInArea(player, center, radius)) do
		hitSet[enemy:getId()] = true
		RANGER.hit(player, enemy, 1010, percent, {effect = RANGER.effects.arrowHit})
		if not marked[enemy:getId()] then
			marked[enemy:getId()] = true
			RANGER.addWeak(player, enemy, 1)
		end
		hits = hits + 1
	end
	for _, enemy in ipairs(RANGER.enemiesInArea(player, center, radius + reach)) do
		if not hitSet[enemy:getId()] then
			local edge = Position(center.x + math.max(-radius, math.min(radius, enemy:getPosition().x - center.x)),
				center.y + math.max(-radius, math.min(radius, enemy:getPosition().y - center.y)), center.z)
			RANGER.hit(player, enemy, 1010, percent, {from = edge, anim = RANGER.effects.arrow, trick = true})
			if not marked[enemy:getId()] then
				marked[enemy:getId()] = true
				RANGER.addWeak(player, enemy, 1)
			end
			hits = hits + 1
		end
	end
	return hits
end

casts[1010] = function(player)
	return RANGER.aimed(player, 1010, function(caster, position)
		local id, marked = caster:getId(), {}
		local percent = RANGER.value(caster, 1010, "damage")
		local function pulse(i)
			local p = Player(id)
			if not p then
				return
			end
			RANGER.rainPulse(p, position, percent, marked)
			if i < RANGER.rain.pulses then
				addEvent(pulse, RANGER.rain.intervalMs, i + 1)
			end
		end
		pulse(1)
	end)
end

-- Perfect Aim: ostateczny buff Deadeye.
casts[1012] = function(player)
	local duration = RANGER.value(player, 1012, "duration") * 1000
	RANGER.setBuff(player, "perfectAim", duration)
	player:getPosition():sendMagicEffect(RANGER.effects.buff)
	tell(player, string.format("Perfect Aim! Every arrow finds its mark for %d seconds.", math.floor(duration / 1000)))
	return true
end

-- Thorn Shot: strzala, towarzysz rusza na cel, nastepne ugryzienie mocniejsze.
casts[1101] = function(player, variant)
	local target = targetOf(variant)
	if not target then
		return false
	end
	RANGER.hit(player, target, 1101, RANGER.value(player, 1101, "damage"), {anim = RANGER.effects.thorn,
		effect = RANGER.effects.vines})
	local companion = RANGER.companionOf(player)
	if companion and RANGER.alive(target) then
		state().thorn[player:getId()] = {cid = target:getId(), expires = now() + RANGER.thornShot.windowMs}
		if companion.selectTarget then
			companion:selectTarget(target)
		end
	end
	return true
end

-- Call of the Wild: przywoluje towarzysza (1 s); gdy juz jest - przywoluje go do nogi.
casts[1102] = function(player, variant)
	local entry = state().companion[player:getId()]
	if not RANGER.companionOf(player) and entry and entry.deathAt then
		local left = RANGER.companion.respawnMs - (now() - entry.deathAt)
		if left > 0 then
			cancel(player, string.format("Your companion is still recovering (%d s).", math.ceil(left / 1000)))
			return false
		end
	end
	return RANGER.withCast(player, 1102, variant, function(caster)
		local companion = RANGER.companionOf(caster)
		if companion then
			local spot = RANGER.freeTileNear(companion, caster, companion:getPosition())
			if spot then
				companion:teleportTo(spot)
				spot:sendMagicEffect(RANGER.effects.summon)
			end
			tell(caster, "Your companion returns to your side.")
			return true
		end
		return RANGER.summonCompanion(caster, false) ~= nil
	end)
end

-- Entangle: pnacza w 3x3 wokol wskazanej kratki - obrazenia i oplatanie.
casts[1103] = function(player)
	return RANGER.aimed(player, 1103, function(caster, position)
		local percent = RANGER.value(caster, 1103, "damage")
		local rootMs = RANGER.value(caster, 1103, "root") * 1000
		for _, pos in ipairs(areaTiles(position, 1)) do
			pos:sendMagicEffect(RANGER.effects.vines)
		end
		for _, enemy in ipairs(RANGER.enemiesInArea(caster, position, 1)) do
			RANGER.hit(caster, enemy, 1103, percent, {bow = false})
			RANGER.entangle(caster, enemy, rootMs)
		end
	end)
end

-- Pounce: rozkaz - skok towarzysza do 6 kratek i rozszarpanie; oplatany cel dostaje wiecej i jest uwolniony.
casts[1104] = function(player, variant)
	local target = targetOf(variant)
	if not target then
		return false
	end
	local companion = needCompanion(player)
	if not companion then
		return false
	end
	local from = companion:getPosition()
	if from.z ~= target:getPosition().z or distance(from, target:getPosition()) > RANGER.companion.pounceRange then
		cancel(player, RANGER.messages.companionFar)
		return false
	end
	if not RANGER.leap(companion, target) then
		cancel(player, "Your companion cannot reach that target.")
		return false
	end
	local percent = RANGER.value(player, 1104, "damage")
	if RANGER.isEntangled(target) then
		percent = percent * (1 + RANGER.value(player, 1104, "entangled") / 100)
		RANGER.freeEntangled(target)
	end
	if companion.selectTarget then
		companion:selectTarget(target)
	end
	RANGER.bite(player, target, percent)
	RANGER.addGrowth(player, RANGER.companion.pounceGrowth)
	return true
end

-- Healing Grove: totem-sadzonka (TOTEMS) - patrz RANGER.registerTotems.
casts[1105] = function(player)
	return RANGER.aimed(player, 1105, function(caster, position)
		local totem, err = TOTEMS.place(caster, RANGER.grove.kind, position, {entangled = {}})
		if not totem then
			cancel(caster, err or "You cannot plant it there.")
		end
	end)
end

-- Tick sadzonki: leczy gracza i towarzysza w 3 kratkach, pierwszy raz oplata wroga w 2 kratkach.
function RANGER.groveTick(totem, owner, entry)
	local center = totem:getPosition()
	local regen = RANGER.value(owner, 1105, "regen")
	local healed = 0
	if distance(owner:getPosition(), center) <= RANGER.grove.healRadius and owner:getPosition().z == center.z then
		owner:addHealth(math.max(1, math.floor(owner:getMaxHealth() * regen / 100)))
		owner:getPosition():sendMagicEffect(RANGER.effects.heal)
		healed = healed + 1
	end
	local companion = RANGER.companionOf(owner)
	if companion and distance(companion:getPosition(), center) <= RANGER.grove.healRadius then
		companion:addHealth(math.max(1, math.floor(companion:getMaxHealth() * regen * 2 / 100)))
		healed = healed + 1
	end
	entry.data.entangled = entry.data.entangled or {}
	for _, enemy in ipairs(RANGER.enemiesInArea(owner, center, RANGER.grove.entangleRadius)) do
		if not entry.data.entangled[enemy:getId()] then
			entry.data.entangled[enemy:getId()] = true
			center:sendDistanceEffect(enemy:getPosition(), RANGER.effects.thorn)
			RANGER.entangle(owner, enemy, RANGER.grove.entangleMs)
		end
	end
	return healed
end

-- Strangling Briars: 5x5 wokol towarzysza - obrazenia, oplatanie 1.5 s i obrazenia co sekunde oplatania.
casts[1107] = function(player, variant)
	if not needCompanion(player) then
		return false
	end
	return RANGER.withCast(player, 1107, variant, function(caster)
		local companion = RANGER.companionOf(caster)
		if not companion then
			cancel(caster, RANGER.messages.noCompanion)
			return false
		end
		local center = companion:getPosition()
		local percent, dot = RANGER.value(caster, 1107, "damage"), RANGER.value(caster, 1107, "dot")
		local rootMs = math.floor(RANGER.briars.rootMs + RANGER.passive(caster, 1111, "root") * 1000 + 0.5)
		local ticks = math.floor(rootMs / 1000)
		for _, pos in ipairs(areaTiles(center, RANGER.briars.radius)) do
			pos:sendMagicEffect(RANGER.effects.vines)
		end
		local id = caster:getId()
		for _, enemy in ipairs(RANGER.enemiesInArea(caster, center, RANGER.briars.radius)) do
			RANGER.hit(caster, enemy, 1107, percent, {bow = false, effect = RANGER.effects.entangle})
			RANGER.entangle(caster, enemy, RANGER.briars.rootMs)
			local cid = enemy:getId()
			for t = 1, ticks do
				addEvent(function()
					local p, e = Player(id), Creature(cid)
					if p and RANGER.alive(e) and RANGER.isEntangled(e) then
						RANGER.hit(p, e, 1107, dot, {bow = false, effect = RANGER.effects.vines})
					end
				end, t * 1000)
			end
		end
		return true
	end)
end

-- Nature's Ward: aura (rezerwacja 20% many) - patrz RANGER.registerAuras.
casts[1108] = function(player)
	return AURAS.toggle(player, "Nature's Ward")
end

-- Spirit Bear: towarzysz jako duch niedzwiedzia (wyrosniety Great Bear dwa razy dluzej).
casts[1109] = function(player, variant)
	if not needCompanion(player) then
		return false
	end
	return RANGER.withCast(player, 1109, variant, function(caster)
		local companion = RANGER.companionOf(caster)
		if not companion then
			cancel(caster, RANGER.messages.noCompanion)
			return false
		end
		local duration = RANGER.value(caster, 1109, "duration") * 1000
		if RANGER.stageOf(RANGER.growthOf(caster)) >= #RANGER.companion.stages then
			duration = duration * 2
		end
		RANGER.setBuff(caster, "spirit", duration)
		RANGER.updateCompanion(caster, false)
		companion:getPosition():sendMagicEffect(RANGER.effects.growth)
		tell(caster, string.format("Your companion awakens as a Spirit Bear for %d seconds.", math.floor(duration / 1000)))
		return true
	end)
end

-- Wild Fury: 8 s - kazde trafienie czarem z luku to skok i ugryzienie towarzysza.
casts[1110] = function(player)
	if not needCompanion(player) then
		return false
	end
	RANGER.setBuff(player, "fury", RANGER.wildFury.durationMs)
	buffsOf(player).furyBite = nil
	player:getPosition():sendMagicEffect(RANGER.effects.buff)
	tell(player, "Wild Fury! Your companion strikes wherever your arrows land.")
	return true
end

-- Heart of the Forest: pnacza wokol towarzysza, ktory w tym czasie nie ginie.
casts[1112] = function(player)
	local companion = needCompanion(player)
	if not companion then
		return false
	end
	local duration = RANGER.value(player, 1112, "duration") * 1000
	RANGER.setBuff(player, "heart", duration)
	companion:getPosition():sendMagicEffect(RANGER.effects.growth)
	tell(player, string.format("Your companion carries the Heart of the Forest for %d seconds.", math.floor(duration / 1000)))
	return true
end

-- Toxic Arrow: strzala ze stosem trucizny (+1 przy 5 i 10 pkt).
casts[1201] = function(player, variant)
	local target = targetOf(variant)
	if not target then
		return false
	end
	local stacks = 1 + RANGER.steps(RANGER.activePoints(player, 1201))
	RANGER.hit(player, target, 1201, RANGER.value(player, 1201, "damage"), {anim = RANGER.effects.toxic,
		stacks = stacks, effect = RANGER.effects.poison})
	return true
end

-- Herbal Draught: 12 s - mikstury z pol odnawiaja wiecej i daja dodatkowy ladunek; trucizna i ogien slabsze.
casts[1202] = function(player)
	RANGER.setBuff(player, "herbal", RANGER.herbal.durationMs)
	player:getPosition():sendMagicEffect(RANGER.effects.heal)
	tell(player, string.format("Herbal Draught: your potions recover %d%% more for %d seconds.",
		math.floor(RANGER.value(player, 1202, "recovery")), math.floor(RANGER.herbal.durationMs / 1000)))
	return true
end

-- Venom Coat: aura placona Flask Charges - patrz RANGER.registerAuras.
casts[1203] = function(player)
	if not RANGER.auraActive(player, "Venom Coat") and RANGER.flaskOf(player) < 1 then
		cancel(player, RANGER.messages.noFlask)
		return false
	end
	return AURAS.toggle(player, "Venom Coat")
end

-- Swift Stride: odskok do 3 kratek od celu i strzala ze stosem trucizny.
function RANGER.stridePath(player, target)
	local from, to = player:getPosition(), target:getPosition()
	local sx = from.x > to.x and 1 or (from.x < to.x and -1 or 0)
	local sy = from.y > to.y and 1 or (from.y < to.y and -1 or 0)
	local path = {}
	local current = from
	for _ = 1, RANGER.stride.tiles do
		local nextPos = Position(current.x + sx, current.y + sy, current.z)
		if not RANGER.walkable(player, nextPos) or not current:isSightClear(nextPos) then
			break
		end
		path[#path + 1] = nextPos
		current = nextPos
	end
	return path
end

casts[1204] = function(player, variant)
	local target = targetOf(variant)
	if not target then
		return false
	end
	local path = RANGER.stridePath(player, target)
	if path[1] then
		player:teleportTo(path[1], true)
	end
	RANGER.hit(player, target, 1204, RANGER.value(player, 1204, "damage"), {anim = RANGER.effects.toxic, stacks = 1})
	local id = player:getId()
	for i = 2, #path do
		addEvent(function()
			local p = Player(id)
			if p and RANGER.walkable(p, path[i]) then
				p:teleportTo(path[i], true)
			end
		end, (i - 1) * RANGER.stride.stepMs)
	end
	return true
end

-- Mikstura do rzutu: lewe pole, a gdy nie jest gotowe - prawe. Zwraca (pole, sztuka, staty).
function RANGER.throwablePotion(player)
	if not POTIONS then
		return nil
	end
	for _, slot in ipairs(POTIONS.slots) do
		local item = player:getSlotItem(slot)
		local stats = item and POTIONS.statsOf(item)
		if stats and (stats.health or stats.mana) and POTIONS.cooldownLeft(player, slot) <= 0 then
			return slot, item, stats
		end
	end
	return nil
end

local function average(range)
	return range and (range[1] + range[2]) / 2 or 0
end

-- Alchemist's Flask: rzut kopia mikstury z pola (pole dostaje cooldown) - leczy siebie i druzyne w 3x3,
-- wrogom 2 stosy trucizny, +1 Flask Charge.
function RANGER.throwFlask(player, position, slot, stats)
	POTIONS.startCooldown(player, slot, stats.cooldown)
	player:getPosition():sendDistanceEffect(position, RANGER.effects.potion)
	for _, pos in ipairs(areaTiles(position, RANGER.alchemistFlask.radius)) do
		pos:sendMagicEffect(RANGER.effects.splash)
	end
	local share = RANGER.value(player, 1205, "recovery") / 100
	local health = math.floor(average(stats.health) * share)
	local mana = math.floor(average(stats.mana) * share)
	local allies = {player}
	local party = player:getParty()
	if party then
		allies = {party:getLeader()}
		for _, member in ipairs(party:getMembers()) do
			allies[#allies + 1] = member
		end
	end
	local healed = 0
	for _, ally in ipairs(allies) do
		local pos = ally:getPosition()
		if pos.z == position.z and distance(pos, position) <= RANGER.alchemistFlask.radius then
			if health > 0 then
				ally:addHealth(health)
			end
			if mana > 0 then
				ally:addMana(mana)
			end
			pos:sendMagicEffect(RANGER.effects.heal)
			healed = healed + 1
		end
	end
	local hit = RANGER.weaponHit(player, 100, "poison")
	for _, enemy in ipairs(RANGER.enemiesInArea(player, position, RANGER.alchemistFlask.radius)) do
		RANGER.addPoison(player, enemy, hit, RANGER.alchemistFlask.stacks)
	end
	RANGER.addFlask(player, 1)
	return healed
end

casts[1205] = function(player)
	if not RANGER.throwablePotion(player) then
		cancel(player, RANGER.messages.noPotion)
		return false
	end
	return RANGER.aimed(player, 1205, function(caster, position)
		local slot, _, stats = RANGER.throwablePotion(caster)
		if not slot then
			cancel(caster, RANGER.messages.noPotion)
			return
		end
		RANGER.throwFlask(caster, position, slot, stats)
	end)
end

-- Caustic Cloud: chmura na 6 s; do 2 ladunkow poszerza ja o kratke kazdy.
casts[1206] = function(player)
	local wider = math.min(RANGER.caustic.maxCharges, RANGER.flaskOf(player))
	return RANGER.aimed(player, 1206, function(caster, position)
		local spent = RANGER.spendFlask(caster, math.min(RANGER.caustic.maxCharges, RANGER.flaskOf(caster)))
		local radius = RANGER.caustic.radius + spent
		local total = RANGER.weaponHit(caster, RANGER.value(caster, 1206, "stack"), "poison")
		caster:getPosition():sendDistanceEffect(position, RANGER.effects.vial)
		RANGER.addZone(caster, {kind = "cloud", center = position, radius = radius,
			expires = now() + RANGER.caustic.durationMs, perTick = RANGER.stackFromTotal(caster, total)})
		for _, pos in ipairs(areaTiles(position, radius)) do
			pos:sendMagicEffect(RANGER.effects.cloud)
		end
	end, 3 + 2 * wider)
end

-- Poison Spray: stozek 3 kratek; kazdy trafiony dostaje tyle stosow, ilu wrogow trafiono (max 4).
casts[1207] = function(player)
	local origin = player:getPosition()
	local direction = player:getDirection()
	local target = player:getTarget()
	if target and target:getPosition().z == origin.z then
		direction = RANGER.directionTo(origin, target:getPosition())
		player:setDirection(direction)
	end
	local tiles = {}
	for _, pos in ipairs(RANGER.coneTiles(origin, direction, RANGER.spray.depth)) do
		if origin:isSightClear(pos) then
			tiles[#tiles + 1] = pos
			pos:sendMagicEffect(RANGER.effects.cloud)
		end
	end
	local enemies = RANGER.enemiesOnTiles(player, tiles)
	local cap = RANGER.spray.maxStacks + RANGER.steps(RANGER.activePoints(player, 1207))
	local stacks = math.min(cap, #enemies)
	local percent = RANGER.value(player, 1207, "damage")
	for _, enemy in ipairs(enemies) do
		RANGER.hit(player, enemy, 1207, percent, {bow = false, element = "poison", stacks = stacks,
			effect = RANGER.effects.poison})
	end
	return true
end

-- Plague Arrow: strzala z 2 stosami i zaraza na 8 s.
casts[1209] = function(player, variant)
	return RANGER.withCast(player, 1209, variant, function(caster, var)
		local target = targetOf(var)
		if not target then
			return false
		end
		RANGER.hit(caster, target, 1209, RANGER.value(caster, 1209, "damage"), {anim = RANGER.effects.plague,
			stacks = RANGER.plague.stacks, effect = RANGER.effects.poison})
		if RANGER.alive(target) then
			RANGER.plagueOn(caster, target, RANGER.value(caster, 1209, "copy"))
		end
		return true
	end)
end

-- Hail of Vials: wszystkie ladunki (min. 1) jako fiolki w losowych wrogow w 5 kratkach.
function RANGER.hailVial(player)
	local enemies = RANGER.enemiesInArea(player, player:getPosition(), RANGER.hail.radius)
	if #enemies == 0 then
		return false
	end
	local enemy = enemies[math.random(#enemies)]
	RANGER.hit(player, enemy, 1210, RANGER.value(player, 1210, "damage"), {bow = false, element = "poison",
		anim = RANGER.effects.vial, stacks = RANGER.hail.stacks, effect = RANGER.effects.splash})
	return true
end

casts[1210] = function(player, variant)
	if RANGER.flaskOf(player) < 1 then
		cancel(player, RANGER.messages.noFlask)
		return false
	end
	return RANGER.withCast(player, 1210, variant, function(caster)
		if #RANGER.enemiesInArea(caster, caster:getPosition(), RANGER.hail.radius) == 0 then
			cancel(caster, RANGER.messages.noEnemies)
			return false
		end
		local vials = RANGER.spendFlask(caster, "all")
		if vials < 1 then
			cancel(caster, RANGER.messages.noFlask)
			return false
		end
		local id = caster:getId()
		RANGER.hailVial(caster)
		for i = 2, vials do
			addEvent(function()
				local p = Player(id)
				if p then
					RANGER.hailVial(p)
				end
			end, (i - 1) * RANGER.hail.staggerMs)
		end
		return true
	end)
end

-- Rain of Toxic Arrows: celownik 8x8, widmowi lucznicy i deszcz zatrutych strzal (lib/core/toxic_arrows.lua).
-- Liczba strzal rosnie z punktami (3 przy 1 pkt, caly obszar przy 10); kazda strzala bije X% i daje stos trucizny.
casts[1212] = function(player)
	return RANGER.aimed(player, 1212, function(caster, position)
		TOXIC_ARROWS.fire(caster, position, RANGER.activePoints(caster, 1212), function(shooter, creature)
			RANGER.hit(shooter, creature, 1212, RANGER.value(shooter, 1212, "damage"), {bow = false,
				stacks = RANGER.rainOfToxicArrows.stacks, effect = RANGER.effects.poison})
		end)
	end)
end

-- Wejscie ze skryptu czaru (data/spells/scripts/ranger/*.lua).
function RANGER.castSpell(spellId, creature, variant)
	local player = creature and creature:getPlayer()
	local cast = RANGER.casts[spellId]
	if not player or not cast then
		return false
	end
	return cast(player, variant) == true
end

-- ------------------------------------------------------------------
-- Aury i totem (wspolne AURAS / TOTEMS, dzialanie wlasne)
-- ------------------------------------------------------------------

function RANGER.registerAuras()
	if not AURAS or not AURAS.register then
		return
	end
	AURAS.register({
		name = "Eagle Eye", tick = 1000, mana = 0,
		runeEffect = 49, -- "Hunter's Mark", prosba usera 24.11.2026
		messageOn = "Your eyes sharpen like an eagle's.", messageOff = "Your eagle eye fades.",
		onStart = function(player)
			PROFESSION_SPELLS.reserveMana(player, 1005, RANGER.eagleEye.reserve)
			player:getPosition():sendMagicEffect(RANGER.effects.buff)
		end,
		onStop = function(player)
			PROFESSION_SPELLS.releaseMana(player, 1005)
		end,
		onTick = function()
			return true
		end,
	})
	AURAS.register({
		name = "Nature's Ward", tick = 1000, mana = 0,
		runeEffect = 78, -- "Butterfly Swarm", prosba usera 24.11.2026
		messageOn = "Bark and leaves guard you and your companion.", messageOff = "Nature's Ward fades.",
		onStart = function(player)
			PROFESSION_SPELLS.reserveMana(player, 1108, RANGER.natureWard.reserve)
			player:getPosition():sendMagicEffect(RANGER.effects.vines)
		end,
		onStop = function(player)
			PROFESSION_SPELLS.releaseMana(player, 1108)
		end,
		onTick = function(player)
			RANGER.natureWardTick(player)
			return true
		end,
	})
	AURAS.register({
		name = "Venom Coat", tick = 1000, mana = 0,
		messageOn = "Venom drips from your bow.", messageOff = "The venom on your bow dries up.",
		onStart = function(player)
			state().venom[player:getId()] = now() + RANGER.value(player, 1203, "interval") * 1000
			player:getPosition():sendMagicEffect(RANGER.effects.poison)
		end,
		onStop = function(player)
			state().venom[player:getId()] = nil
		end,
		onTick = function(player)
			return RANGER.venomTick(player)
		end,
	})
end

-- Venom Coat pije 1 ladunek co Y s; bez ladunku gasnie.
function RANGER.venomTick(player)
	local id = player:getId()
	local due = state().venom[id]
	if not due then
		state().venom[id] = now() + RANGER.value(player, 1203, "interval") * 1000
		return true
	end
	if now() < due then
		return true
	end
	if RANGER.spendFlask(player, 1) < 1 then
		tell(player, "Your bow drinks its last Flask Charge.")
		return false
	end
	state().venom[id] = now() + RANGER.value(player, 1203, "interval") * 1000
	return true
end

function RANGER.registerTotems()
	if not TOTEMS or not TOTEMS.define then
		return
	end
	TOTEMS.define(RANGER.grove.kind, {
		name = "Healing Grove",
		outfit = RANGER.grove.outfit,
		durationMs = RANGER.grove.durationMs,
		intervalMs = 1000,
		lifePercent = RANGER.grove.lifePercent,
		group = RANGER.grove.kind,
		effect = RANGER.effects.vines,
		limit = function()
			return 1
		end,
		onTick = function(totem, owner, entry)
			RANGER.groveTick(totem, owner, entry)
		end,
	})
end

-- ------------------------------------------------------------------
-- Mikstury: hak na udany lyk z pola (owiniecie POTIONS.use)
-- ------------------------------------------------------------------

-- Udany lyk Rangera: Flask Charge (Herbal Draught: +1), wieksze odnowienie (Herbal Draught).
function RANGER.onPotion(player, item, slot)
	if not RANGER.isRanger(player) then
		return
	end
	local stats = POTIONS.statsOf(item)
	if RANGER.usesFlasks(player) then
		RANGER.addFlask(player, RANGER.buffActive(player, "herbal") and 2 or 1)
	end
	if stats and RANGER.buffActive(player, "herbal") then
		local share = RANGER.value(player, 1202, "recovery") / 100
		local health, mana = math.floor(average(stats.health) * share), math.floor(average(stats.mana) * share)
		if health > 0 then
			player:addHealth(health)
		end
		if mana > 0 then
			player:addMana(mana)
		end
	end
end

-- potions.lua nie ma haka "po lyku" (wspolny plik, nie zmieniamy go z sesji profesji) - owijamy
-- POTIONS.use: udany lyk = pole bylo gotowe, a po wywolaniu ma cooldown. Raz na zaladowanie
-- potions.lua (po /reload global potions.lua tworzy POTIONS od nowa i owijamy ponownie).
function RANGER.installPotionHook()
	if not POTIONS or type(POTIONS.use) ~= "function" or POTIONS.rangerWrapped then
		return false
	end
	local base = POTIONS.use
	POTIONS.use = function(player, item)
		local slot = POTIONS.slotOf(player, item)
		local ready = slot ~= nil and POTIONS.cooldownLeft(player, slot) <= 0
		local result = base(player, item)
		if ready and POTIONS.cooldownLeft(player, slot) > 0 and RANGER and RANGER.onPotion then
			local ok, err = pcall(RANGER.onPotion, player, item, slot)
			if not ok then
				print("[RANGER] onPotion: " .. tostring(err))
			end
		end
		return result
	end
	POTIONS.rangerWrapped = true
	return true
end

-- ------------------------------------------------------------------
-- Haki PROFESSION_SPELLS
-- ------------------------------------------------------------------

-- Pasywy i stan po logowaniu / zmianie punktow.
function RANGER.refresh(player)
	if not RANGER.isRanger(player) then
		return
	end
	RANGER.applyTrailblazerSpeed(player)
	RANGER.ensureHeartbeat(player)
	if RANGER.points(player, 1102) < 1 then
		if STORAGE_MIGRATION then
			STORAGE_MIGRATION.ensure(player)
		end
		if RANGER.companionOf(player) or player:getStorageValue(RANGER.storage.called) == 1 then
			RANGER.dismissCompanion(player, true)
		end
	elseif RANGER.companionOf(player) then
		RANGER.updateCompanion(player, false)
	end
end

-- Trafienie towarzysza: jego ugryzienie bierze sie z broni gracza (atak potwora to tylko wyzwalacz).
function RANGER.onDealDamage(player, target, primary, primaryType, secondary, secondaryType, origin, source)
	if source and source:getId() ~= player:getId() and RANGER.isCompanionOf(player, source) then
		local low, high = RANGER.biteRange(player, target, RANGER.value(player, 1102, "bite"))
		low, high = math.floor(low), math.floor(high)
		primary = math.random(math.min(low, high), math.max(low, high))
		primaryType, secondary = COMBAT_PHYSICALDAMAGE, 0
		RANGER.addGrowth(player, RANGER.companion.hitGrowth)
		if RANGER.companionSwipes(player) then
			addEvent(RANGER.swipe, 1, player:getId(), target:getId(), primary)
		end
	end
	return primary, primaryType, secondary, secondaryType
end

-- Mnoznik otrzymanych obrazen: Eagle Eye (nikt w 2 kratkach), Nature's Ward (towarzysz w 2 kratkach),
-- Herbal Draught (trucizna i ogien z warunkow o polowe).
function RANGER.takenFactor(player, combatType, origin)
	local factor = 1
	if RANGER.auraActive(player, "Eagle Eye")
			and #RANGER.enemiesInArea(player, player:getPosition(), RANGER.eagleEye.range) == 0 then
		factor = factor * (1 - RANGER.value(player, 1005, "reduction") / 100)
	end
	if RANGER.auraActive(player, "Nature's Ward") then
		local companion = RANGER.companionOf(player)
		if companion and distance(companion:getPosition(), player:getPosition()) <= RANGER.natureWard.range then
			factor = factor * (1 - RANGER.value(player, 1108, "reduction") / 100)
		end
	end
	if origin == ORIGIN_CONDITION and (combatType == COMBAT_EARTHDAMAGE or combatType == COMBAT_FIREDAMAGE)
			and RANGER.buffActive(player, "herbal") then
		factor = factor * RANGER.herbal.dotFactor
	end
	return factor
end

function RANGER.onTakeDamage(player, attacker, primary, primaryType, secondary, secondaryType, origin)
	if primary > 0 then
		primary = math.floor(primary * RANGER.takenFactor(player, primaryType, origin) + 0.5)
	end
	if secondary > 0 then
		secondary = math.floor(secondary * RANGER.takenFactor(player, secondaryType, origin) + 0.5)
	end
	return primary, primaryType, secondary, secondaryType
end

-- Zabicie: zatruty wrog daje Flask Charge (raz na sekunde), wrog przy towarzyszu daje Growth.
function RANGER.onKill(player, target)
	local tid = target:getId()
	local id = player:getId()
	if state().poison[tid] and RANGER.usesFlasks(player) then
		local last = state().flaskKillAt[id]
		if not last or now() - last >= RANGER.flask.killIntervalMs then
			state().flaskKillAt[id] = now()
			RANGER.addFlask(player, 1)
		end
	end
	local companion = RANGER.companionOf(player)
	if companion and distance(companion:getPosition(), target:getPosition()) <= RANGER.companion.killRadius then
		RANGER.addGrowth(player, RANGER.companion.killGrowth)
	end
	state().weak[tid] = nil
	state().entangled[tid] = nil
end

-- Wylogowanie, smierc, logowanie: stan gracza znika (Growth i "przywolany" zostaja w storage).
function RANGER.forget(playerId)
	local s = state()
	local entry = s.companion[playerId]
	if entry and entry.cid then
		local companion = Creature(entry.cid)
		if companion and not (companion.isRemoved and companion:isRemoved()) then
			companion:remove()
		end
	end
	s.companion[playerId] = nil
	s.mark[playerId], s.trick[playerId], s.buffs[playerId], s.thorn[playerId] = nil, nil, nil, nil
	s.flask[playerId], s.flaskKillAt[playerId], s.farShotManaAt[playerId], s.venom[playerId] = nil, nil, nil, nil
	s.zones[playerId], s.trail[playerId], s.trailSpeed[playerId], s.heartbeat[playerId] = nil, nil, nil, nil
end

RANGER.registerAuras()
RANGER.registerTotems()
RANGER.installPotionHook()

if PROFESSION_SPELLS and PROFESSION_SPELLS.register then
	PROFESSION_SPELLS.register({
		key = RANGER.key,
		vocations = RANGER.vocations,
		refresh = function(player) RANGER.refresh(player) end,
		onDealDamage = function(...) return RANGER.onDealDamage(...) end,
		onTakeDamage = function(...) return RANGER.onTakeDamage(...) end,
		onKill = function(player, target) RANGER.onKill(player, target) end,
		forget = function(playerId) RANGER.forget(playerId) end,
	})
end
