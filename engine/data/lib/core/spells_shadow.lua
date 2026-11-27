-- Czary Shadowa (notes/28-czary-shadow.md): Assassin (1301-1312), Saboteur (1401-1412),
-- Trickster (1501-1512). Skrypty czarow w data/spells/scripts/shadow/ wolaja SHADOW.cast(..., id),
-- cala logika siedzi tutaj. Wczytuje ten plik PROFESSION_SPELLS.loadModules (bez wpisu w core.lua).
--
--   Assassin:  Hidden (niewidzialnosc silnika + flaga w pamieci), krytyk liczony w Lua, Sneak Attack
--              (pierwszy atak z Hidden = krytyk na pewno, +50% obrazen krytycznych).
--   Saboteur:  pulapki i miny w pamieci procesu (SHADOW.state.devices), widoczne dla wlasciciela
--              i druzyny przez GROUND_FX, wyzwalane tickiem co 250 ms; wybuchy lancuchowe.
--   Trickster: iluzje (przywolania z wygladem gracza), unik losowany w Lua przy kazdym trafieniu,
--              Guile (0..5, +2 z Untouchable), zamiana miejscami z iluzja, Blink.
--
-- Liczby: SHADOW.values (pary {base, perPoint}), SHADOW.steps (progi punktow), reszta w tabelach
-- regul ponizej. Stan zyje w pamieci procesu: wylogowanie, smierc i restart go czyszcza.
-- Na hosta: lua5.4 tests/shadow_spells.lua. Silnik: LuaJIT (Lua 5.1).

-- /reload global wykonuje ten plik ponownie - stan graczy musi przezyc podmiane tabeli.
local previous = rawget(_G, "SHADOW")

SHADOW = {
	key = "shadow",
	-- Shadow i jego podklasy (vocations.xml)
	vocations = {[5] = true, [22] = true, [23] = true, [24] = true},

	-- id czaru w drzewku -> nazwa (= SPELL_TREE.trees[5]); spellid w spells.xml = 10000 + id
	spells = {
		[1301] = "Backstab", [1302] = "Nightcloak", [1303] = "Twin Fangs", [1304] = "Ambush",
		[1305] = "Vanish", [1306] = "Contract", [1307] = "Deadly Precision", [1308] = "Smoke Bomb",
		[1309] = "Cut Throat", [1310] = "Death Blossom", [1311] = "Opportunist", [1312] = "Silent Death",
		[1401] = "Blade Trap", [1402] = "Bear Trap", [1403] = "Fire Trap", [1404] = "Tripwire",
		[1405] = "Remote Mine", [1406] = "Detonation", [1407] = "Shrapnel Charge", [1408] = "Concussion Mine",
		[1409] = "Chain Reaction", [1410] = "Explosive Arsenal", [1411] = "Field Workshop", [1412] = "Demolition",
		[1501] = "Feint", [1502] = "Mirror Image", [1503] = "Blink", [1504] = "Cheap Shot",
		[1505] = "Blur", [1506] = "Misdirection", [1507] = "Shadow Clone", [1508] = "Distortion",
		[1509] = "Escape Artist", [1510] = "Grand Illusion", [1511] = "Untouchable", [1512] = "Master of Tricks",
	},
	-- pasywy: bez wpisu w spells.xml, dzialaja od 1 punktu (refresh i odczyt punktow na biezaco)
	passives = {[1307] = true, [1311] = true, [1409] = true, [1509] = true, [1511] = true},

	-- Skalowanie z punktow: wartosc = base + perPoint * punkty (rozpiska, bloki "Liczby").
	values = {
		-- Assassin
		[1301] = {damage = {115, 5}, critChance = {20, 4}},              -- Backstab
		[1302] = {delay = {4.2, -0.2}, speed = {4, 2}},                  -- Nightcloak (aura): s, %
		[1303] = {damage = {60, 2}},                                     -- Twin Fangs (za cios)
		[1304] = {damage = {200, 10}, critDamage = {20, 2}},             -- Ambush
		[1305] = {duration = {3, 0.3}, cooldown = {34, -1}},             -- Vanish: s, s
		[1306] = {life = {5, 0.5}, mana = {5, 0.5}, vanish = {5, 0.5}},  -- Contract: %, %, s
		[1307] = {critChance = {0, 1}, penetration = {0, 3}},            -- Deadly Precision (pasyw)
		[1308] = {duration = {5, 0.5}, reduction = {5, 0.5}},            -- Smoke Bomb: s, %
		[1309] = {damage = {145, 5}, critChance = {10, 2}, hide = {1, 0.2}}, -- Cut Throat
		[1310] = {damage = {60, 6}},                                     -- Death Blossom
		[1311] = {critDamage = {0, 4}, cooldown = {0.1, 0.05}},          -- Opportunist (pasyw): %, s
		[1312] = {duration = {5, 0.5}, damage = {10, 1}},                -- Silent Death: s, %
		-- Saboteur
		[1401] = {damage = {100, 5}},                                    -- Blade Trap
		[1402] = {clamp = {1.4, 0.2}, damage = {50, 5}},                 -- Bear Trap: s, %
		[1403] = {damage = {110, 5}},                                    -- Fire Trap
		[1404] = {line = {80, 5}, anchor = {60, 6}},                     -- Tripwire
		[1405] = {damage = {120, 5}},                                    -- Remote Mine
		[1406] = {bonus = {3, 0.3}},                                     -- Detonation: % za inny ladunek
		[1407] = {damage = {140, 10}},                                   -- Shrapnel Charge
		[1408] = {damage = {50, 5}, concussion = {1.5, 0.1}},            -- Concussion Mine: %, s
		[1409] = {perLink = {2, 1}},                                     -- Chain Reaction (pasyw): % za ogniwo
		[1410] = {damage = {60, 6}},                                     -- Explosive Arsenal (za mine)
		[1411] = {rebuild = {4.7, -0.2}, reduction = {5, 0.5}, blast = {60, 6}}, -- Field Workshop: s, %, %
		[1412] = {damage = {300, 30}},                                   -- Demolition
		-- Trickster
		[1501] = {damage = {105, 5}, redirect = {1, 0.1}},               -- Feint: %, s
		[1502] = {duration = {6, 0.5}, life = {10, 1}},                  -- Mirror Image: s, % zycia
		[1503] = {cooldown = {12, -0.5}},                                -- Blink: s
		[1504] = {damage = {95, 5}, perGuile = {20, 2}},                 -- Cheap Shot
		[1505] = {evasion = {10, 1}},                                    -- Blur
		[1506] = {redirect = {2, 0.2}, evasion = {10, 1}},               -- Misdirection: s, %
		[1507] = {duration = {10, 1}, echo = {30, 3}},                   -- Shadow Clone: s, % powtorzenia
		[1508] = {evasion = {10, 1}, duration = {0, 10}},                -- Distortion (aura): %, % dluzej
		[1509] = {chance = {10, 1}},                                     -- Escape Artist (pasyw)
		[1510] = {damage = {100, 10}},                                   -- Grand Illusion
		[1511] = {evasion = {0, 1}, speed = {0, 1}},                     -- Untouchable (pasyw)
		[1512] = {duration = {10, 1}, evasion = {10, 1}},                -- Master of Tricks: s, %
	},

	-- Liczby skokowe: base + 1 za kazdy prog <= punkty.
	steps = {
		[1310] = {base = 0, at = {1, 5, 10}},   -- Death Blossom: dodatkowe kwitnienia 1 -> 3
		[1410] = {base = 3, at = {4, 7, 10}},   -- Explosive Arsenal: miny 3 -> 6
		[1502] = {base = 1, at = {5, 10}},      -- Mirror Image: iluzje 1 -> 3
		[1503] = {base = 3, at = {5, 10}},      -- Blink: zasieg 3 -> 5
		[1510] = {base = 3, at = {4, 7, 10}},   -- Grand Illusion: kopie 3 -> 6
		[1401] = {base = 1, at = {10}},         -- Blade Trap: ponowne uzbrojenia 1 -> 2
	},

	-- Czary z celownikiem: spells.xml ma mana="0" i krotki cooldown na spam, a koszt, cooldown i
	-- czas rzucania schodza dopiero po kliknieciu kratki (anulowany celownik nic nie kosztuje).
	-- range = kratki od gracza, size = srednica pierscienia celownika. cooldown nil = z punktow.
	aimed = {
		[1401] = {mana = 12, cooldown = 1000, cast = 300, range = 5, size = 3},
		[1403] = {mana = 18, cooldown = 2000, cast = 300, range = 5, size = 3},
		[1404] = {mana = 22, cooldown = 4000, cast = 500, range = 5, size = 1},
		[1405] = {mana = 10, cooldown = 500, cast = 300, range = 5, size = 3},
		[1408] = {mana = 25, cooldown = 12000, cast = 300, range = 5, size = 3},
		[1410] = {mana = 45, cooldown = 15000, cast = 600, range = 6, size = 5},
		[1411] = {mana = 35, cooldown = 30000, cast = 600, range = 4, size = 1},
		[1412] = {mana = 80, cooldown = 90000, cast = 1000, range = 5, size = 7},
		[1503] = {mana = 20, cast = 0, size = 1},
		[1506] = {mana = 15, cooldown = 6000, cast = 0, range = 7, size = 1},
	},
	-- Czas rzucania czarow bez celownika (koszt z spells.xml, zwrot przy przerwaniu robi CASTING).
	castTimes = {[1407] = 500, [1507] = 500, [1510] = 500},

	-- Zasieg "ciosow wrecz" Assassina i Trickstera: Dexterity liczy sie tylko z broni dystansowej
	-- (spell_damage.lua), wiec do decyzji o sztyletach ciosy siegaja 3 kratek (noze do rzucania).
	strikeRange = 3,

	crit = {
		baseDamage = 50,   -- % obrazen krytycznych czarow Shadowa ponad to, co daja Fate i przedmioty
		sneakDamage = 50,  -- Sneak Attack: dodatkowe % obrazen krytycznych
		opportunistPerSecond = 2,
	},

	hidden = {
		subId = 11305,            -- warunek CONDITION_INVISIBLE (10000 + id Vanish)
		speedSubId = 21302,       -- szybkosc Nightcloak w Hidden
		nightcloakMs = 600000,    -- Hidden z Nightcloak trwa do ataku albo trafienia
		vanishGraceMs = 1500,
		contractMs = 3000,
		smokeRehideMs = 1500,
		twinFangsWindowMs = 4000,
		silentExtendMs = 1000,
		silentMaxExtendMs = 5000,
		dropTargetRange = 9,
	},

	devices = {
		tickMs = 250,
		armMs = 500,
		trapLifeMs = 30000,
		mineFuseMs = 4000,
		mineWaitMs = 30000,
		arsenalLifeMs = 15000,
		arsenalSpread = 2,
		trapLimit = 4,
		mineLimit = 3,
		chainRange = 2,
		chainRangeReaction = 3,
		chainDelayMs = 250,
		maxLinks = 10,
		reactionLinks = 4,        -- Chain Reaction: lancuch z tylu ogniw zostawia nowa mine
		detonationRange = 8,
		detonationMaxOthers = 10,
		demolitionRange = 8,
		demolitionCountdown = 3,
		bossClampFactor = 0.5,
		sprungKeepMs = 30000,
		visualRefreshTicks = 8,   -- co ile tickow odswiezyc znaczniki na ziemi (nowi widzowie)
	},

	workshop = {
		durationMs = 20000,
		intervalMs = 500,
		lifePercent = 30,
		range = 4,
		guardRange = 3,
		outfit = {lookTypeEx = 1739}, -- skrzynia (items.xml "crate")
	},

	illusions = {
		limit = 3,
		masterLimit = 5,
		afterimageMs = 3000,
		blurAfterimages = 2,
		cloneLifePercent = 30,
		cloneAttackMs = 2000,
		cloneRange = 5,
		cloneEchoDelayMs = 300,
		mirrorRetargetMs = 2000,
		grandRange = 5,
		grandMs = 8000,
		distortionRange = 3,
		escapeRange = 5,
		escapeCooldownMs = 3000,
		misdirectionRange = 7,
		misdirectionEvasionMs = 3000,
		blurMs = 10000,
		monster = "Illusion",
		afterimage = "Afterimage",
		clone = "Shadow Clone",
	},

	guile = {max = 5, untouchableBonus = 2, decayDelayMs = 8000, decayIntervalMs = 1000, speedAt = 5,
		speedSubId = 21511},
	evasionCap = 50,

	-- Rezerwacje many aur (% maksymalnej many)
	reservations = {[1302] = 15, [1508] = 20},

	-- Wyglad: znacznik pulapki na ziemi (efekt z paczki Honey, barwiony), jednorazowe efekty
	effects = {
		device = 1102 + 349,      -- ten sam znacznik co pod sojusznikiem w strefie sztandaru
		colors = {
			blade = "#d0d0d0", bear = "#c08040", fire = "#ff6a3a", tripwire = "#e8d890",
			shrapnel = "#ff9a40", mine = "#ffd24a", concussion = "#8fc8ff", arsenal = "#ffb030",
			demolition = "#ff4030",
		},
	},
}

-- Rodzaje urzadzen Saboteura: trap = pulapka (limit pulapek), mine = mina (limit min),
-- explosive = wybucha i odpala lancuch.
SHADOW.deviceKinds = {
	blade = {spell = 1401, trap = true},
	bear = {spell = 1402, trap = true},
	fire = {spell = 1403, trap = true, explosive = true},
	tripwire = {spell = 1404, trap = true, explosive = true},
	shrapnel = {spell = 1407, trap = true, explosive = true},
	mine = {spell = 1405, mine = true, explosive = true},
	concussion = {spell = 1408, mine = true, explosive = true},
	arsenal = {spell = 1410, mine = true, explosive = true, free = true},
	demolition = {spell = 1412, explosive = true, free = true},
}

SHADOW.state = type(previous) == "table" and previous.state or {}
do
	local s = SHADOW.state
	for _, key in ipairs({"hidden", "lastCombat", "sneakUntil", "silent", "contract", "smoke", "critWindow",
			"devices", "sprung", "chains", "illusions", "guile", "buffs", "feint", "redirect", "escapeAt",
			"concussed", "clone"}) do
		s[key] = s[key] or {}
	end
	s.nextUid = s.nextUid or 0
	s.ticks = s.ticks or 0
end

local function now()
	return os.mtime()
end

local function st()
	return SHADOW.state
end

local function tell(player, text)
	player:sendTextMessage(MESSAGE_STATUS_SMALL, text)
end

local function cancel(player, text)
	player:sendCancelMessage(text)
	player:getPosition():sendMagicEffect(CONST_ME_POFF)
	return false
end

local function distance(a, b)
	if a.z ~= b.z then
		return math.huge
	end
	return math.max(math.abs(a.x - b.x), math.abs(a.y - b.y))
end
SHADOW.distance = distance

local function pos(x, y, z)
	return Position(x, y, z)
end

local function copyPos(p)
	return Position(p.x, p.y, p.z)
end

-- Obrazenia (ujemne) razy mnoznik, zaokraglone do najblizszej wartosci - bez tego 0.55 * -100 dawalo -56.
local function scaled(value, factor)
	return -math.floor(-value * factor + 0.5)
end
SHADOW.scaled = scaled

local function effect(position, id)
	if id then
		position:sendMagicEffect(id)
	end
end

local function textEffect(position, key, fallback)
	local id = TEXT_EFFECTS and TEXT_EFFECTS[key] or fallback
	effect(position, id)
end

-- ------------------------------------------------------------------
-- Punkty i liczby
-- ------------------------------------------------------------------

function SHADOW.isShadow(player)
	local vocation = player and player:getVocation()
	return vocation ~= nil and SHADOW.vocations[vocation:getId()] == true
end

-- Surowe punkty (0..10). Czar aktywny ma zawsze >= 1 (bramka w onSpellCheck), pasyw dziala od 1.
function SHADOW.rawPoints(player, id)
	return PROFESSION_SPELLS.points(player, id)
end

function SHADOW.knows(player, id)
	return SHADOW.rawPoints(player, id) >= 1
end

-- Punkty do liczb czaru aktywnego: bez punktu (np. GM) liczy sie jak 1.
function SHADOW.points(player, id)
	return math.max(1, math.min(SPELL_TREE and SPELL_TREE.maxPoints or 10, SHADOW.rawPoints(player, id)))
end

function SHADOW.valueAt(id, key, points)
	local pair = SHADOW.values[id][key]
	return pair[1] + pair[2] * points
end

function SHADOW.value(player, id, key)
	return SHADOW.valueAt(id, key, SHADOW.points(player, id))
end

-- Wartosc pasywu: 0, gdy nie ma punktow.
function SHADOW.passive(player, id, key)
	local points = SHADOW.rawPoints(player, id)
	if points < 1 then
		return 0
	end
	return SHADOW.valueAt(id, key, math.min(points, SPELL_TREE and SPELL_TREE.maxPoints or 10))
end

function SHADOW.stepAt(id, points)
	local rule = SHADOW.steps[id]
	local value = rule.base
	for _, threshold in ipairs(rule.at) do
		if points >= threshold then
			value = value + 1
		end
	end
	return value
end

function SHADOW.step(player, id)
	return SHADOW.stepAt(id, SHADOW.points(player, id))
end

function SHADOW.spellName(id)
	return SHADOW.spells[id]
end

-- Cooldown nakladany recznie (czary z celownikiem i z cooldownem z punktow). Ten sam warunek,
-- ktory sprawdza silnik (subId = spellid), wiec dluzszy recznie nie skraca sie przez spells.xml.
function SHADOW.cooldown(player, id, ms)
	local condition = Condition(CONDITION_SPELLCOOLDOWN, CONDITIONID_DEFAULT)
	condition:setParameter(CONDITION_PARAM_SUBID, PROFESSION_SPELLS.spellIdOf(id))
	condition:setParameter(CONDITION_PARAM_TICKS, math.max(100, math.floor(ms + 0.5)))
	player:addCondition(condition)
end

-- Skraca pozostaly cooldown czaru o ms (Opportunist, Contract).
function SHADOW.reduceCooldown(player, id, ms)
	local spellId = PROFESSION_SPELLS.spellIdOf(id)
	local condition = player:getCondition(CONDITION_SPELLCOOLDOWN, CONDITIONID_DEFAULT, spellId)
	if not condition then
		return false
	end
	local left = condition:getEndTime() - now()
	player:removeCondition(CONDITION_SPELLCOOLDOWN, CONDITIONID_DEFAULT, spellId)
	-- klient trzyma swoj zegar - krotki cooldown zamiast zadnego go zeruje
	SHADOW.cooldown(player, id, math.max(100, left - ms))
	return true
end

function SHADOW.payMana(player, cost)
	if player:getMana() < cost then
		return cancel(player, "You do not have enough mana.")
	end
	player:addMana(-cost)
	player:addManaSpent(cost)
	return true
end

-- Szybkosc jako warunek z wlasnym subId (kilka zrodel sumuje sie w silniku).
function SHADOW.setSpeed(player, subId, percent)
	player:removeCondition(CONDITION_HASTE, CONDITIONID_DEFAULT, subId)
	local base = player.getBaseSpeed and player:getBaseSpeed() or 220
	local delta = math.floor(base * percent / 100)
	if delta <= 0 then
		return
	end
	local condition = Condition(CONDITION_HASTE, CONDITIONID_DEFAULT)
	condition:setParameter(CONDITION_PARAM_SUBID, subId)
	condition:setParameter(CONDITION_PARAM_TICKS, -1)
	condition:setParameter(CONDITION_PARAM_SPEED, delta)
	player:addCondition(condition)
end

function SHADOW.clearSpeed(player, subId)
	player:removeCondition(CONDITION_HASTE, CONDITIONID_DEFAULT, subId)
end

-- Zdejmuje spowolnienia, paraliz i unieruchomienie (Vanish, Escape Artist).
function SHADOW.freeFromBinds(player)
	player:removeCondition(CONDITION_PARALYZE)
	player:removeCondition(CONDITION_ROOT)
end

-- ------------------------------------------------------------------
-- Petla stanu (pulapki, dym, iluzje, Guile, oszolomienie) - jeden tick dla wszystkich
-- ------------------------------------------------------------------

local tick

function SHADOW.wake()
	if st().loopRunning then
		return
	end
	st().loopRunning = true
	addEvent(tick, SHADOW.devices.tickMs)
end

local function anyWork()
	local s = st()
	return next(s.devices) or next(s.smoke) or next(s.illusions) or next(s.contract) or next(s.guile)
		or next(s.concussed) or next(s.feint) or next(s.redirect) or next(s.hidden) or next(s.chains)
end

-- ------------------------------------------------------------------
-- Krytyk i trafienia czarow Shadowa
-- ------------------------------------------------------------------

-- Szansa (%) i sila (%) krytyka z Fate, przedmiotow i pasywow (silnik trzyma setne procenta).
function SHADOW.critChanceOf(player)
	if not player.getSpecialSkill then
		return 0
	end
	return player:getSpecialSkill(SPECIALSKILL_CRITICALHITCHANCE) / 100
end

function SHADOW.critDamageOf(player)
	if not player.getSpecialSkill then
		return 0
	end
	return player:getSpecialSkill(SPECIALSKILL_CRITICALHITAMOUNT) / 100
end

function SHADOW.silentActive(player)
	local entry = st().silent[player:getId()]
	if not entry then
		return false
	end
	if entry.expires < now() then
		st().silent[player:getId()] = nil
		return false
	end
	return true
end

-- Nastepny atak bedzie Sneak Attackiem: z Hidden, po Twin Fangs albo w Silent Death.
function SHADOW.sneakReady(player)
	local pid = player:getId()
	if SHADOW.isHidden(player) or SHADOW.silentActive(player) then
		return true
	end
	local untilMs = st().sneakUntil[pid]
	if untilMs and untilMs >= now() then
		return true
	end
	st().sneakUntil[pid] = nil
	return false
end

-- Opportunist: krytyk skraca cooldown Vanish i Smoke Bomb (najwyzej 2 razy na sekunde).
function SHADOW.onCritical(player)
	if not SHADOW.knows(player, 1311) then
		return
	end
	local pid, t = player:getId(), now()
	local window = st().critWindow[pid]
	if not window or t - window.start >= 1000 then
		window = {start = t, count = 0}
		st().critWindow[pid] = window
	end
	if window.count >= SHADOW.crit.opportunistPerSecond then
		return
	end
	window.count = window.count + 1
	local ms = SHADOW.passive(player, 1311, "cooldown") * 1000
	SHADOW.reduceCooldown(player, 1305, ms)
	SHADOW.reduceCooldown(player, 1308, ms)
end

-- Leech z przedmiotow (silnik pomija go dla ORIGIN_CONDITION, ktorym ida trafienia z krytykiem z Lua).
function SHADOW.leech(player, dealt)
	if dealt <= 0 or not player.getSpecialSkill then
		return
	end
	local full = 10000
	local chance, amount = player:getSpecialSkill(SPECIALSKILL_LIFELEECHCHANCE), player:getSpecialSkill(SPECIALSKILL_LIFELEECHAMOUNT)
	if amount > 0 and player:getHealth() < player:getMaxHealth() and math.random(full) <= chance then
		player:addHealth(math.max(1, math.floor(dealt * amount / full + 0.5)))
	end
	chance, amount = player:getSpecialSkill(SPECIALSKILL_MANALEECHCHANCE), player:getSpecialSkill(SPECIALSKILL_MANALEECHAMOUNT)
	if amount > 0 and player:getMana() < player:getMaxMana() and math.random(full) <= chance then
		player:addMana(math.max(1, math.floor(dealt * amount / full + 0.5)))
	end
end

local function alive(creature)
	return creature ~= nil and not (creature.isRemoved and creature:isRemoved()) and creature:getHealth() > 0
end

-- Trafienie czarem Shadowa z krytykiem liczonym tutaj. Silnik losowalby krytyk drugi raz i Lua by
-- nie wiedziala, czy byl - dlatego obrazenia ida jako ORIGIN_CONDITION (silnik pomija wtedy swoj
-- krytyk i leech; leech oddaje SHADOW.leech).
-- opts: percent (% obrazen broni), combatType, element, effect, distanceEffect, critChance (+%),
--   critDamage (+%), sneak (nil = sam sprawdz), forceCrit, keepHidden, noEcho, multiplier
-- Zwraca {critical, sneak, dealt, killed} albo nil.
function SHADOW.strike(player, target, opts)
	if not alive(target) then
		return nil
	end
	local pid = player:getId()
	local combatType = opts.combatType or COMBAT_PHYSICALDAMAGE
	local minimum, maximum = SPELL_DAMAGE.values(player, "dexterity", opts.element or "physical")
	local multiplier = opts.percent / 100 * (opts.multiplier or 1)
	local silent = SHADOW.silentActive(player)
	if silent then
		multiplier = multiplier * (1 + SHADOW.value(player, 1312, "damage") / 100)
	end
	local sneak = opts.sneak
	if sneak == nil then
		sneak = SHADOW.sneakReady(player)
	end
	local critical = sneak or opts.forceCrit or false
	if not critical then
		critical = math.random() * 100 < SHADOW.critChanceOf(player) + (opts.critChance or 0)
	end
	local penetrate = false
	if critical then
		local bonus = SHADOW.crit.baseDamage + SHADOW.critDamageOf(player) + (opts.critDamage or 0)
		if sneak then
			bonus = bonus + SHADOW.crit.sneakDamage
		end
		multiplier = multiplier * (1 + bonus / 100)
		-- Deadly Precision: silnik zna tylko "pancerz tak/nie", wiec przebicie Y% = szansa Y%,
		-- ze krytyk w calosci omija pancerz i odpornosci.
		local penetration = SHADOW.passive(player, 1307, "penetration")
		penetrate = penetration > 0 and math.random(100) <= penetration
	end
	local low, high = math.min(minimum, maximum), math.max(minimum, maximum)
	local value = scaled(math.random(low, high), multiplier)
	if value >= 0 then
		value = -1
	end
	if opts.distanceEffect then
		player:getPosition():sendDistanceEffect(target:getPosition(), opts.distanceEffect)
	end
	local targetId = target:getId()
	local targetPos = target:getPosition()
	local blockArmor = combatType == COMBAT_PHYSICALDAMAGE and not penetrate and opts.blockArmor ~= false
	-- atak konczy Hidden sprzed ciosu; Hidden dany w trakcie (zabicie celu Contract) zostaje
	local wasHidden = SHADOW.isHidden(player)
	SHADOW.striking = {player = pid, dealt = 0}
	local stamp = st().hidden[pid] and st().hidden[pid].stamp
	local ok, err = pcall(doTargetCombat, pid, target, combatType, value, value, opts.effect or CONST_ME_NONE,
		ORIGIN_CONDITION, blockArmor, false, penetrate)
	local dealt = SHADOW.striking and SHADOW.striking.dealt or 0
	SHADOW.striking = nil
	if not ok then
		print("[SHADOW] strike: " .. tostring(err))
		return nil
	end
	st().lastCombat[pid] = now()
	-- Hidden nadany w trakcie ciosu (zabicie celu Contract) zostaje
	local after = st().hidden[pid]
	local hiddenByHit = after ~= nil and after.stamp ~= stamp
	local victim = Creature(targetId)
	local killed = not alive(victim)
	if critical then
		textEffect(targetPos, "critical", CONST_ME_CRITICAL_DAMAGE)
		SHADOW.onCritical(player)
	end
	SHADOW.leech(player, dealt)
	if sneak then
		st().sneakUntil[pid] = nil
	end
	if wasHidden and not silent and not opts.keepHidden and not hiddenByHit then
		SHADOW.reveal(player)
	end
	if not opts.noEcho and not killed then
		SHADOW.cloneEcho(player, targetId, value, combatType, opts.effect)
	end
	return {critical = critical, sneak = sneak, dealt = dealt, killed = killed}
end

-- Trafienie urzadzenia Saboteura (bez wlasnego krytyka - silnik losuje swoj jak przy kazdym czarze).
function SHADOW.deviceHit(player, target, combatType, percent, element, effectId)
	local minimum, maximum = SPELL_DAMAGE.values(player, "dexterity", element or "physical")
	local factor = percent / 100
	pcall(doTargetCombat, player:getId(), target, combatType, scaled(minimum, factor),
		scaled(maximum, factor), effectId or CONST_ME_NONE, ORIGIN_SPELL)
end

-- ------------------------------------------------------------------
-- Hidden (Assassin)
-- ------------------------------------------------------------------

function SHADOW.isHidden(player)
	local pid = player:getId()
	local entry = st().hidden[pid]
	if not entry then
		return false
	end
	if entry.expires < now()
			or not player:getCondition(CONDITION_INVISIBLE, CONDITIONID_COMBAT, SHADOW.hidden.subId) then
		SHADOW.reveal(player, "expired")
		return false
	end
	return true
end

-- Potwory w poblizu gubia gracza jako cel (silnik i tak nie pozwoli wybrac niewidzialnego).
function SHADOW.dropTargets(player, freshTarget)
	local range = SHADOW.hidden.dropTargetRange
	for _, creature in ipairs(Game.getSpectators(player:getPosition(), false, false, range, range, range, range) or {}) do
		if creature:isMonster() then
			local target = creature:getTarget()
			if target and target:getId() == player:getId() then
				creature:removeTarget(player)
				creature:setTarget(nil)
				if freshTarget then
					creature:searchTarget()
				end
			end
		end
	end
end

-- opts: graceMs (obrazenia nie ujawniaja), source. Nieujawnialnosc Silent Death sprawdza sie na biezaco
-- (SHADOW.silentActive) - Hidden z innego zrodla moze trwac dluzej niz sama Silent Death.
function SHADOW.hide(player, ms, opts)
	opts = opts or {}
	local pid, t = player:getId(), now()
	local entry = st().hidden[pid]
	local wasHidden = entry ~= nil
	entry = entry or {expires = 0, grace = 0}
	entry.expires = math.max(entry.expires, t + ms)
	entry.grace = math.max(entry.grace, t + (opts.graceMs or 0))
	entry.source = opts.source or entry.source
	st().nextUid = st().nextUid + 1
	entry.stamp = st().nextUid
	st().hidden[pid] = entry

	local condition = Condition(CONDITION_INVISIBLE, CONDITIONID_COMBAT)
	condition:setParameter(CONDITION_PARAM_SUBID, SHADOW.hidden.subId)
	condition:setParameter(CONDITION_PARAM_TICKS, math.floor(entry.expires - t + 0.5))
	player:addCondition(condition)
	SHADOW.dropTargets(player, true)
	if AURAS and AURAS.isActive(player, "Nightcloak") then
		SHADOW.setSpeed(player, SHADOW.hidden.speedSubId, SHADOW.value(player, 1302, "speed"))
	end
	if not wasHidden then
		player:getPosition():sendMagicEffect(CONST_ME_PURPLESMOKE or CONST_ME_POFF)
		tell(player, "You are Hidden.")
	end
	SHADOW.wake()
	return entry
end

function SHADOW.reveal(player, reason)
	local pid = player:getId()
	if not st().hidden[pid] then
		return false
	end
	st().hidden[pid] = nil
	player:removeCondition(CONDITION_INVISIBLE, CONDITIONID_COMBAT, SHADOW.hidden.subId)
	SHADOW.clearSpeed(player, SHADOW.hidden.speedSubId)
	if reason ~= "expired" then
		player:getPosition():sendMagicEffect(CONST_ME_POFF)
	end
	tell(player, "You are no longer Hidden.")
	return true
end

-- ------------------------------------------------------------------
-- Assassin: czary
-- ------------------------------------------------------------------

local handlers = {}
SHADOW.handlers = handlers

local function targetOf(variant)
	local id = variant and variant:getNumber()
	return id and id ~= 0 and Creature(id) or nil
end

-- Czy cel atakuje gracza (Backstab: premia, gdy nie).
local function targetsPlayer(target, player)
	local current = target.getTarget and target:getTarget()
	return current ~= nil and current:getId() == player:getId()
end

handlers[1301] = function(player, variant) -- Backstab
	local target = targetOf(variant)
	if not alive(target) then
		return false
	end
	local bonus = targetsPlayer(target, player) and 0 or SHADOW.value(player, 1301, "critChance")
	return SHADOW.strike(player, target, {percent = SHADOW.value(player, 1301, "damage"), critChance = bonus,
		effect = CONST_ME_DRAWBLOOD, distanceEffect = CONST_ANI_THROWINGKNIFE}) ~= nil
end

handlers[1303] = function(player, variant) -- Twin Fangs
	local target = targetOf(variant)
	if not alive(target) then
		return false
	end
	local percent = SHADOW.value(player, 1303, "damage")
	local first = SHADOW.strike(player, target, {percent = percent, effect = CONST_ME_DRAWBLOOD,
		distanceEffect = CONST_ANI_THROWINGKNIFE})
	if not first then
		return false
	end
	local second = SHADOW.strike(player, target, {percent = percent, effect = CONST_ME_DRAWBLOOD,
		distanceEffect = CONST_ANI_THROWINGKNIFE})
	if first.critical and second and second.critical then
		st().sneakUntil[player:getId()] = now() + SHADOW.hidden.twinFangsWindowMs
		tell(player, "Twin Fangs! Your next attack is a Sneak Attack.")
	end
	return true
end

handlers[1304] = function(player, variant) -- Ambush
	if not SHADOW.isHidden(player) then
		return cancel(player, "You can use Ambush only while Hidden.")
	end
	local target = targetOf(variant)
	if not alive(target) then
		return false
	end
	local entry = st().hidden[player:getId()]
	local result = SHADOW.strike(player, target, {percent = SHADOW.value(player, 1304, "damage"), sneak = true,
		critDamage = SHADOW.value(player, 1304, "critDamage"), keepHidden = true,
		effect = CONST_ME_DRAWBLOOD, distanceEffect = CONST_ANI_THROWINGKNIFE})
	if not result then
		return false
	end
	if not result.killed and entry and not SHADOW.silentActive(player) then
		SHADOW.reveal(player)
	end
	return true
end

handlers[1305] = function(player) -- Vanish
	SHADOW.freeFromBinds(player)
	SHADOW.hide(player, SHADOW.value(player, 1305, "duration") * 1000,
		{graceMs = SHADOW.hidden.vanishGraceMs, source = "vanish"})
	SHADOW.cooldown(player, 1305, SHADOW.value(player, 1305, "cooldown") * 1000)
	return true
end

handlers[1306] = function(player, variant) -- Contract
	local target = targetOf(variant)
	if not alive(target) or not target:isMonster() then
		return cancel(player, "You can put a Contract only on a monster.")
	end
	local pid = player:getId()
	st().contract[pid] = {target = target:getId(), expires = now() + 20000}
	target:registerEvent("ShadowContractDeath")
	target:getPosition():sendMagicEffect(CONST_ME_MORTAREA)
	tell(player, "Contract signed: " .. target:getName() .. ".")
	SHADOW.wake()
	return true
end

-- Smierc celu Contract (kogokolwiek reka) - creaturescripts/shadow_spells.lua.
function SHADOW.onMarkedDeath(creature)
	local cid, t = creature:getId(), now()
	for pid, contract in pairs(st().contract) do
		if contract.target == cid then
			st().contract[pid] = nil
			local player = Player(pid)
			if player and contract.expires >= t then
				SHADOW.hide(player, SHADOW.hidden.contractMs, {source = "contract"})
				player:addHealth(math.floor(player:getMaxHealth() * SHADOW.value(player, 1306, "life") / 100))
				player:addMana(math.floor(player:getMaxMana() * SHADOW.value(player, 1306, "mana") / 100))
				SHADOW.reduceCooldown(player, 1305, SHADOW.value(player, 1306, "vanish") * 1000)
				player:getPosition():sendMagicEffect(CONST_ME_MAGIC_BLUE)
				tell(player, "The Contract is fulfilled.")
			end
		end
	end
end

handlers[1308] = function(player) -- Smoke Bomb
	local center = copyPos(player:getPosition())
	local ms = SHADOW.value(player, 1308, "duration") * 1000
	st().smoke[player:getId()] = {x = center.x, y = center.y, z = center.z, expires = now() + ms}
	for dx = -1, 1 do
		for dy = -1, 1 do
			pos(center.x + dx, center.y + dy, center.z):sendMagicEffect(CONST_ME_BLACKSMOKE or CONST_ME_POFF)
		end
	end
	SHADOW.hide(player, ms, {source = "smoke"})
	return true
end

function SHADOW.inSmoke(player)
	local pid = player:getId()
	local smoke = st().smoke[pid]
	if not smoke then
		return false
	end
	if smoke.expires < now() then
		st().smoke[pid] = nil
		return false
	end
	return distance(player:getPosition(), smoke) <= 1
end

handlers[1309] = function(player, variant) -- Cut Throat
	local target = targetOf(variant)
	if not alive(target) then
		return false
	end
	local result = SHADOW.strike(player, target, {percent = SHADOW.value(player, 1309, "damage"),
		critChance = SHADOW.value(player, 1309, "critChance"), effect = CONST_ME_DRAWBLOOD,
		distanceEffect = CONST_ANI_THROWINGKNIFE})
	if not result then
		return false
	end
	if result.critical then
		SHADOW.hide(player, SHADOW.value(player, 1309, "hide") * 1000, {source = "cutthroat"})
	end
	return true
end

-- Jedno kwitnienie Death Blossom; kolejne po krytyku (najwyzej `left` razy).
function SHADOW.bloom(playerId, left, sneak)
	local player = Player(playerId)
	if not player then
		return
	end
	local position = player:getPosition()
	for dx = -1, 1 do
		for dy = -1, 1 do
			if dx ~= 0 or dy ~= 0 then
				pos(position.x + dx, position.y + dy, position.z):sendMagicEffect(CONST_ME_HITAREA)
			end
		end
	end
	local anyCrit = false
	sneak = sneak or SHADOW.silentActive(player)
	local percent = SHADOW.value(player, 1310, "damage")
	for _, enemy in ipairs(PROFESSION_SPELLS.enemiesAround(player, position, 1, 1)) do
		local result = SHADOW.strike(player, enemy, {percent = percent, sneak = sneak, keepHidden = sneak,
			effect = CONST_ME_DRAWBLOOD, noEcho = true})
		anyCrit = anyCrit or (result and result.critical)
	end
	if sneak and SHADOW.isHidden(player) and not SHADOW.silentActive(player) then
		SHADOW.reveal(player)
	end
	if anyCrit and left > 0 then
		addEvent(SHADOW.bloom, 300, playerId, left - 1, false)
	end
end

handlers[1310] = function(player) -- Death Blossom
	if #PROFESSION_SPELLS.enemiesAround(player, player:getPosition(), 1, 1) == 0 then
		return cancel(player, "There are no enemies around you.")
	end
	SHADOW.bloom(player:getId(), SHADOW.step(player, 1310), SHADOW.sneakReady(player))
	return true
end

handlers[1312] = function(player) -- Silent Death
	local ms = SHADOW.value(player, 1312, "duration") * 1000
	st().silent[player:getId()] = {expires = now() + ms, extended = 0}
	SHADOW.hide(player, ms, {source = "silent"})
	player:getPosition():sendMagicEffect(CONST_ME_MORTAREA)
	tell(player, "Silent Death.")
	return true
end

-- Zabicie w Silent Death przedluza ja o 1 s (najwyzej +5 s).
function SHADOW.onKill(player, target)
	local entry = st().silent[player:getId()]
	if entry and entry.expires >= now() and entry.extended < SHADOW.hidden.silentMaxExtendMs then
		local add = math.min(SHADOW.hidden.silentExtendMs, SHADOW.hidden.silentMaxExtendMs - entry.extended)
		entry.extended = entry.extended + add
		entry.expires = entry.expires + add
		SHADOW.hide(player, entry.expires - now(), {source = "silent"})
	end
end

-- ------------------------------------------------------------------
-- Saboteur: urzadzenia (pulapki, miny, ladunki)
-- ------------------------------------------------------------------

local function devicesOf(pid)
	local list = st().devices[pid]
	if not list then
		list = {}
		st().devices[pid] = list
	end
	return list
end

-- Widzowie znacznikow: wlasciciel i jego druzyna w zasiegu widoku kratki.
function SHADOW.deviceViewers(owner, position)
	local allowed = {[owner:getId()] = true}
	local party = owner.getParty and owner:getParty()
	if party then
		local leader = party:getLeader()
		if leader then
			allowed[leader:getId()] = true
		end
		for _, member in ipairs(party:getMembers() or {}) do
			allowed[member:getId()] = true
		end
	end
	local result = {}
	for _, viewer in ipairs(GROUND_FX.viewers(position)) do
		if allowed[viewer:getId()] then
			result[#result + 1] = viewer
		end
	end
	return result
end

local function markTiles(device)
	if device.kind == "tripwire" then
		return device.tiles
	end
	return {device.pos}
end

local function showDevice(owner, device)
	if not GROUND_FX then
		return
	end
	GROUND_FX.replace(SHADOW.deviceViewers(owner, device.pos), device.fx, SHADOW.effects.device,
		markTiles(device), {color = SHADOW.effects.colors[device.kind], deep = true, loop = true})
end

local function hideDevice(device)
	if not GROUND_FX then
		return
	end
	GROUND_FX.clear(GROUND_FX.viewers(device.pos), device.fx, markTiles(device))
end

function SHADOW.limitOf(player, class)
	local base = class == "trap" and SHADOW.devices.trapLimit or SHADOW.devices.mineLimit
	if TOTEMS and TOTEMS.count(player, "workshop") > 0 then
		base = base + 1
	end
	return base
end

function SHADOW.countDevices(pid, class)
	local count = 0
	for _, device in ipairs(st().devices[pid] or {}) do
		local kind = SHADOW.deviceKinds[device.kind]
		if kind[class] and not kind.free and not device.free then
			count = count + 1
		end
	end
	return count
end

function SHADOW.removeDevice(pid, device)
	local list = st().devices[pid]
	if not list then
		return false
	end
	for i = #list, 1, -1 do
		if list[i] == device then
			table.remove(list, i)
			hideDevice(device)
			if #list == 0 then
				st().devices[pid] = nil
			end
			return true
		end
	end
	return false
end

-- Zapamietuje zuzyta pulapke dla Field Workshop (odbudowa na tej samej kratce).
local function rememberSprung(pid, device)
	local list = st().sprung[pid] or {}
	list[#list + 1] = {kind = device.kind, pos = device.pos, tiles = device.tiles, anchors = device.anchors,
		dir = device.dir, points = device.points, at = now()}
	while #list > 8 do
		table.remove(list, 1)
	end
	st().sprung[pid] = list
end

-- Nowe urzadzenie. data: pos (Position), tiles, anchors, dir, points, armed (od razu), free (poza limitem),
-- lifeMs. Zwraca wpis albo nil.
function SHADOW.placeDevice(player, kindName, data)
	local kind = SHADOW.deviceKinds[kindName]
	local pid, t = player:getId(), now()
	local free = data.free or kind.free
	local class = kind.trap and "trap" or (kind.mine and "mine" or nil)
	if class and not free then
		local limit = SHADOW.limitOf(player, class)
		local list = devicesOf(pid)
		while SHADOW.countDevices(pid, class) >= limit do
			local removed = false
			for _, old in ipairs(list) do
				local oldKind = SHADOW.deviceKinds[old.kind]
				if oldKind[class] and not oldKind.free and not old.free then
					removed = SHADOW.removeDevice(pid, old)
					break
				end
			end
			if not removed then
				break
			end
			list = devicesOf(pid)
		end
	end
	st().nextUid = st().nextUid + 1
	local lifeMs = data.lifeMs or (kind.trap and SHADOW.devices.trapLifeMs) or SHADOW.devices.mineWaitMs
	local device = {
		uid = st().nextUid, kind = kindName, owner = pid, pos = copyPos(data.pos), tiles = data.tiles or {copyPos(data.pos)},
		anchors = data.anchors, dir = data.dir, points = data.points or SHADOW.points(player, kind.spell),
		armedAt = data.armed and t or t + SHADOW.devices.armMs, expires = t + lifeMs, free = free,
		charges = kindName == "blade" and SHADOW.stepAt(1401, data.points or SHADOW.points(player, 1401)) or 0,
		fx = GROUND_FX and GROUND_FX.newOwner(1) or 0,
	}
	if kind.mine then
		-- mina wybucha po lontcie, chyba ze gracz zna Detonation - wtedy czeka na rozkaz
		if SHADOW.knows(player, 1406) then
			device.fuseAt = nil
		else
			device.fuseAt = t + SHADOW.devices.mineFuseMs
		end
	end
	local list = devicesOf(pid)
	list[#list + 1] = device
	showDevice(player, device)
	SHADOW.wake()
	return device
end

-- Mnoznik ogniwa lancucha (Chain Reaction): +X% za kazde ogniwo po pierwszym, do 10.
function SHADOW.chainFactor(player, link)
	local perLink = SHADOW.passive(player, 1409, "perLink")
	if perLink <= 0 or link <= 1 then
		return 1
	end
	return 1 + perLink * (math.min(link, SHADOW.devices.maxLinks) - 1) / 100
end

local function chainRange(player)
	return SHADOW.knows(player, 1409) and SHADOW.devices.chainRangeReaction or SHADOW.devices.chainRange
end

local function newChain(pid)
	st().nextUid = st().nextUid + 1
	local id = st().nextUid
	st().chains[id] = {owner = pid, maxLink = 1, rewarded = false, started = now()}
	return {id = id, link = 1}
end
SHADOW.newChain = function(player)
	return newChain(player:getId())
end

local function areaEffect(center, radius, effectId)
	for dx = -radius, radius do
		for dy = -radius, radius do
			pos(center.x + dx, center.y + dy, center.z):sendMagicEffect(effectId)
		end
	end
end

-- Wybuch w kwadracie (radius 1 = 3x3) wokol pos: obrazenia razy mnoznik ogniwa, potem lancuch.
function SHADOW.blast(player, position, radius, percent, chain, opts)
	opts = opts or {}
	local factor = SHADOW.chainFactor(player, chain.link) * (opts.factor or 1)
	local combatType = opts.combatType or COMBAT_PHYSICALDAMAGE
	areaEffect(position, radius, opts.effect or CONST_ME_EXPLOSIONAREA)
	local hit = {}
	for _, enemy in ipairs(PROFESSION_SPELLS.enemiesAround(player, position, radius, radius)) do
		SHADOW.deviceHit(player, enemy, combatType, percent * factor, opts.element, CONST_ME_EXPLOSIONHIT)
		hit[#hit + 1] = enemy
	end
	local record = st().chains[chain.id]
	if record and chain.link > record.maxLink then
		record.maxLink = chain.link
	end
	addEvent(SHADOW.chainStep, SHADOW.devices.chainDelayMs, player:getId(), position.x, position.y, position.z,
		chain.id, chain.link)
	return hit
end

-- Odpala ladunek (bez sprawdzania, czy jest na liscie - wolajacy usuwa go wczesniej).
function SHADOW.detonate(player, device, chain, factor)
	local pid = player:getId()
	local kind = device.kind
	local p = device.points
	if kind == "fire" then
		SHADOW.blast(player, device.pos, 1, SHADOW.valueAt(1403, "damage", p), chain,
			{combatType = COMBAT_FIREDAMAGE, element = "fire", effect = CONST_ME_FIREAREA, factor = factor})
		rememberSprung(pid, device)
	elseif kind == "mine" or kind == "arsenal" then
		local id = kind == "mine" and 1405 or 1410
		SHADOW.blast(player, device.pos, 1, SHADOW.valueAt(id, "damage", p), chain, {factor = factor})
	elseif kind == "concussion" then
		local hit = SHADOW.blast(player, device.pos, 1, SHADOW.valueAt(1408, "damage", p), chain,
			{factor = factor, effect = CONST_ME_GROUNDSHAKER})
		local ms = SHADOW.valueAt(1408, "concussion", p) * 1000
		for _, enemy in ipairs(hit) do
			SHADOW.concuss(enemy, ms)
		end
	elseif kind == "tripwire" then
		-- kotwice wybuchaja (dwa ogniwa naraz), linka juz pekla
		local anchorPercent = SHADOW.valueAt(1404, "anchor", p)
		for _, anchor in ipairs(device.anchors or {device.pos}) do
			SHADOW.blast(player, anchor, 1, anchorPercent, chain, {factor = factor})
		end
		rememberSprung(pid, device)
	elseif kind == "shrapnel" then
		local percent = SHADOW.valueAt(1407, "damage", p) * SHADOW.chainFactor(player, chain.link) * (factor or 1)
		for _, tile in ipairs(device.tiles) do
			tile:sendMagicEffect(CONST_ME_EXPLOSIONHIT)
			for _, enemy in ipairs(SHADOW.enemiesOn(player, tile)) do
				SHADOW.deviceHit(player, enemy, COMBAT_PHYSICALDAMAGE, percent, nil, CONST_ME_DRAWBLOOD)
			end
		end
		local record = st().chains[chain.id]
		if record and chain.link > record.maxLink then
			record.maxLink = chain.link
		end
		addEvent(SHADOW.chainStep, SHADOW.devices.chainDelayMs, pid, device.pos.x, device.pos.y, device.pos.z,
			chain.id, chain.link)
		rememberSprung(pid, device)
	elseif kind == "demolition" then
		SHADOW.blast(player, device.pos, 3, SHADOW.valueAt(1412, "damage", p), chain,
			{factor = factor, effect = CONST_ME_FIREAREA, combatType = COMBAT_FIREDAMAGE, element = "fire"})
		-- wszystkie ladunki w 8 kratkach to kolejne ogniwa tego samego lancucha
		local range = SHADOW.devices.demolitionRange
		local next = {id = chain.id, link = chain.link + 1}
		for _, other in ipairs(SHADOW.explosivesNear(pid, device.pos, range)) do
			SHADOW.removeDevice(pid, other)
			SHADOW.detonate(player, other, next)
		end
	end
end

function SHADOW.explosivesNear(pid, position, range)
	local result = {}
	for _, device in ipairs(st().devices[pid] or {}) do
		local kind = SHADOW.deviceKinds[device.kind]
		if kind.explosive and device.kind ~= "demolition" then
			local near = distance(device.pos, position) <= range
			if not near and device.anchors then
				for _, anchor in ipairs(device.anchors) do
					near = near or distance(anchor, position) <= range
				end
			end
			if near then
				result[#result + 1] = device
			end
		end
	end
	return result
end

-- Krok lancucha: inne ladunki gracza w zasiegu od wybuchu odpalaja sie jako kolejne ogniwo.
function SHADOW.chainStep(pid, x, y, z, chainId, link)
	local player = Player(pid)
	local record = st().chains[chainId]
	if not player then
		st().chains[chainId] = nil
		return
	end
	local position = pos(x, y, z)
	local found = SHADOW.explosivesNear(pid, position, chainRange(player))
	local nextLink = {id = chainId, link = link + 1}
	for _, device in ipairs(found) do
		SHADOW.removeDevice(pid, device)
	end
	for _, device in ipairs(found) do
		SHADOW.detonate(player, device, nextLink)
	end
	-- Chain Reaction: koniec lancucha z 4+ ogniw zostawia swieza mine (raz na lancuch)
	if #found == 0 and record and not record.rewarded and record.maxLink >= SHADOW.devices.reactionLinks
			and SHADOW.knows(player, 1409) then
		record.rewarded = true
		SHADOW.placeDevice(player, "mine", {pos = position, free = true, points = SHADOW.points(player, 1405)})
		tell(player, "Chain Reaction leaves a fresh mine.")
	end
end

-- Oszolomienie (Concussion Mine): potwor gubi cel i zatacza sie losowo.
function SHADOW.concuss(creature, ms)
	if not creature:isMonster() then
		return
	end
	local mType = creature:getType()
	if mType and mType.isBoss and mType:isBoss() then
		ms = ms * SHADOW.devices.bossClampFactor
	end
	st().concussed[creature:getId()] = {expires = now() + ms}
	creature:setTarget(nil)
	creature:getPosition():sendMagicEffect(CONST_ME_STUN)
	SHADOW.wake()
end

-- Unieruchomienie (Bear Trap): CONDITION_ROOT dziala w silniku takze na potwory.
function SHADOW.clamp(creature, ms)
	if creature:isMonster() then
		local mType = creature:getType()
		if mType and mType.isBoss and mType:isBoss() then
			ms = ms * SHADOW.devices.bossClampFactor
		end
	end
	local condition = Condition(CONDITION_ROOT)
	condition:setParameter(CONDITION_PARAM_TICKS, math.floor(ms + 0.5))
	creature:addCondition(condition)
	creature:getPosition():sendMagicEffect(CONST_ME_BLOCKHIT)
end

-- Wrogowie na jednej kratce. Uwaga: Game.getSpectators z zasiegiem 0 to w silniku CALY widok
-- (Map::getSpectators: 0 = maxViewport), wiec enemiesAround(..., 0, 0) zwracalby caly ekran.
function SHADOW.enemiesOn(player, position)
	local result = {}
	local tile = Tile(position)
	if not tile then
		return result
	end
	for _, creature in ipairs(tile:getCreatures() or {}) do
		if PROFESSION_SPELLS.isEnemy(player, creature) then
			result[#result + 1] = creature
		end
	end
	return result
end

local function enemiesOnTiles(player, tiles)
	local result, seen = {}, {}
	for _, tile in ipairs(tiles) do
		for _, enemy in ipairs(SHADOW.enemiesOn(player, tile)) do
			if not seen[enemy:getId()] then
				seen[enemy:getId()] = true
				result[#result + 1] = enemy
			end
		end
	end
	return result
end

-- Wyzwolenie pulapki (wrog na kratce).
function SHADOW.trigger(player, device, enemies)
	local pid = player:getId()
	local kind, p = device.kind, device.points
	if kind == "blade" then
		areaEffect(device.pos, 1, CONST_ME_HITAREA)
		for _, enemy in ipairs(PROFESSION_SPELLS.enemiesAround(player, device.pos, 1, 1)) do
			SHADOW.deviceHit(player, enemy, COMBAT_PHYSICALDAMAGE, SHADOW.valueAt(1401, "damage", p), nil, CONST_ME_DRAWBLOOD)
		end
		if device.charges > 0 then
			device.charges = device.charges - 1
			device.armedAt = now() + SHADOW.devices.armMs
		else
			SHADOW.removeDevice(pid, device)
			rememberSprung(pid, device)
		end
	elseif kind == "bear" then
		local enemy = enemies[1]
		SHADOW.removeDevice(pid, device)
		SHADOW.clamp(enemy, SHADOW.valueAt(1402, "clamp", p) * 1000)
		SHADOW.deviceHit(player, enemy, COMBAT_PHYSICALDAMAGE, SHADOW.valueAt(1402, "damage", p), nil, CONST_ME_DRAWBLOOD)
		rememberSprung(pid, device)
	elseif kind == "tripwire" then
		SHADOW.removeDevice(pid, device)
		local linePercent = SHADOW.valueAt(1404, "line", p)
		for _, enemy in ipairs(enemiesOnTiles(player, device.tiles)) do
			SHADOW.deviceHit(player, enemy, COMBAT_PHYSICALDAMAGE, linePercent, nil, CONST_ME_DRAWBLOOD)
		end
		SHADOW.detonate(player, device, newChain(pid))
	else
		-- fire, shrapnel: ladunki
		SHADOW.removeDevice(pid, device)
		SHADOW.detonate(player, device, newChain(pid))
	end
end

local function processDevices(pid, list, t, refresh)
	local player = Player(pid)
	if not player then
		for _, device in ipairs(list) do
			hideDevice(device)
		end
		st().devices[pid] = nil
		return
	end
	-- kopia listy: wyzwolenie i lancuch zmieniaja oryginal
	local snapshot = {}
	for i, device in ipairs(list) do
		snapshot[i] = device
	end
	for _, device in ipairs(snapshot) do
		local kind = SHADOW.deviceKinds[device.kind]
		local present = false
		for _, d in ipairs(st().devices[pid] or {}) do
			present = present or d == device
		end
		if present then
			if device.kind == "demolition" then
				local left = math.ceil((device.blowAt - t) / 1000)
				if t >= device.blowAt then
					SHADOW.removeDevice(pid, device)
					SHADOW.detonate(player, device, newChain(pid))
				elseif left ~= device.shown then
					device.shown = left
					player:say(tostring(left) .. "...", TALKTYPE_MONSTER_SAY, false, nil, device.pos)
				end
			elseif kind.mine and ((device.fuseAt and t >= device.fuseAt) or t >= device.expires) then
				SHADOW.removeDevice(pid, device)
				SHADOW.detonate(player, device, newChain(pid))
			elseif t >= device.expires then
				SHADOW.removeDevice(pid, device)
			elseif kind.trap and t >= device.armedAt then
				local enemies = enemiesOnTiles(player, device.tiles)
				if #enemies > 0 then
					SHADOW.trigger(player, device, enemies)
				end
			end
			if refresh and st().devices[pid] then
				for _, d in ipairs(st().devices[pid]) do
					if d == device then
						showDevice(player, device)
					end
				end
			end
		end
	end
end

-- Pozycja na wprost od gracza (kierunek 0..3 jak w silniku: N, E, S, W).
local directionOffsets = {[0] = {0, -1}, [1] = {1, 0}, [2] = {0, 1}, [3] = {-1, 0},
	[4] = {-1, 1}, [5] = {1, 1}, [6] = {-1, -1}, [7] = {1, -1}}

-- Stozek Shrapnel Charge: 5 kratek dlugosci, szerokosc 1-3-3-5-5.
function SHADOW.coneTiles(origin, direction, length)
	local offset = directionOffsets[direction] or directionOffsets[2]
	local dx, dy = offset[1], offset[2]
	if dx ~= 0 and dy ~= 0 then
		dy = 0 -- skos: stozek w poziomie
	end
	local tiles = {}
	for d = 1, length do
		local half = math.floor(d / 2)
		for side = -half, half do
			local x = origin.x + dx * d + (dy ~= 0 and side or 0)
			local y = origin.y + dy * d + (dx ~= 0 and side or 0)
			tiles[#tiles + 1] = pos(x, y, origin.z)
		end
	end
	return tiles
end

-- Linia kratek od a do b (Bresenham), z obiema kotwicami.
function SHADOW.lineTiles(a, b)
	local tiles = {}
	local x, y = a.x, a.y
	local dx, dy = math.abs(b.x - a.x), -math.abs(b.y - a.y)
	local sx = a.x < b.x and 1 or -1
	local sy = a.y < b.y and 1 or -1
	local err = dx + dy
	while true do
		tiles[#tiles + 1] = pos(x, y, a.z)
		if x == b.x and y == b.y then
			break
		end
		local e2 = 2 * err
		if e2 >= dy then
			err = err + dy
			x = x + sx
		end
		if e2 <= dx then
			err = err + dx
			y = y + sy
		end
	end
	return tiles
end

local function placeable(position)
	local tile = Tile(position)
	return tile ~= nil and tile:getGround() ~= nil and not tile:hasFlag(TILESTATE_PROTECTIONZONE)
		and not tile:hasProperty(CONST_PROP_BLOCKSOLID)
end
SHADOW.placeable = placeable

-- Wspolny przebieg czarow z celownikiem: kratka -> (ladowanie) -> mana, cooldown, dzialanie.
-- act(caster, position) zwraca true, gdy czar zadzialal.
function SHADOW.aim(player, id, act, opts)
	local rule = SHADOW.aimed[id]
	opts = opts or {}
	local name = SHADOW.spells[id]
	if not GROUND_FX then
		return false
	end
	GROUND_FX.requestAim(player, name, rule.size or 1, function(caster, position)
		local range = opts.range and opts.range(caster) or rule.range
		if distance(caster:getPosition(), position) > range then
			return cancel(caster, "That spot is too far away.")
		end
		if not (opts.allowAny or placeable(position)) then
			return cancel(caster, "You cannot place it there.")
		end
		if caster:getMana() < rule.mana then
			return cancel(caster, "You do not have enough mana.")
		end
		local function finish(c)
			if not SHADOW.payMana(c, rule.mana) then
				return false
			end
			if not act(c, position) then
				c:addMana(rule.mana)
				return false
			end
			local cooldown = rule.cooldown or (opts.cooldown and opts.cooldown(c))
			if cooldown then
				SHADOW.cooldown(c, id, cooldown)
			end
			SHADOW.afterCast(c, id)
			return true
		end
		if (rule.cast or 0) > 0 and CASTING then
			CASTING.start(caster, {spell = name, time = rule.cast}, nil, function(c)
				return finish(c)
			end)
		else
			finish(caster)
		end
	end)
	return true
end

handlers[1401] = function(player) -- Blade Trap
	return SHADOW.aim(player, 1401, function(caster, position)
		SHADOW.placeDevice(caster, "blade", {pos = position})
		return true
	end)
end

handlers[1402] = function(player) -- Bear Trap (pod soba)
	local position = player:getPosition()
	if not placeable(position) then
		return cancel(player, "You cannot place it here.")
	end
	SHADOW.placeDevice(player, "bear", {pos = position})
	position:sendMagicEffect(CONST_ME_BLOCKHIT)
	return true
end

handlers[1403] = function(player) -- Fire Trap
	return SHADOW.aim(player, 1403, function(caster, position)
		SHADOW.placeDevice(caster, "fire", {pos = position})
		return true
	end)
end

handlers[1404] = function(player) -- Tripwire
	return SHADOW.aim(player, 1404, function(caster, position)
		local origin = copyPos(caster:getPosition())
		if distance(origin, position) < 1 then
			return cancel(caster, "Pick a tile further away.")
		end
		local tiles = SHADOW.lineTiles(origin, position)
		for _, tile in ipairs(tiles) do
			if not placeable(tile) then
				return cancel(caster, "The tripwire cannot pass there.")
			end
		end
		SHADOW.placeDevice(caster, "tripwire", {pos = position, tiles = tiles, anchors = {origin, copyPos(position)}})
		return true
	end)
end

handlers[1405] = function(player) -- Remote Mine
	return SHADOW.aim(player, 1405, function(caster, position)
		SHADOW.placeDevice(caster, "mine", {pos = position})
		return true
	end)
end

handlers[1406] = function(player) -- Detonation
	local pid = player:getId()
	local found = SHADOW.explosivesNear(pid, player:getPosition(), SHADOW.devices.detonationRange)
	if #found == 0 then
		return cancel(player, "You have no explosives nearby.")
	end
	local others = math.min(#found - 1, SHADOW.devices.detonationMaxOthers)
	local factor = 1 + SHADOW.value(player, 1406, "bonus") * others / 100
	local chain = newChain(pid)
	for _, device in ipairs(found) do
		SHADOW.removeDevice(pid, device)
	end
	for _, device in ipairs(found) do
		SHADOW.detonate(player, device, chain, factor)
	end
	return true
end

handlers[1407] = function(player) -- Shrapnel Charge (w kierunku patrzenia)
	local position = copyPos(player:getPosition())
	if not placeable(position) then
		return cancel(player, "You cannot place it here.")
	end
	return CASTING.start(player, {spell = "Shrapnel Charge", time = SHADOW.castTimes[1407], followDirection = false},
		nil, function(caster)
			local direction = caster:getDirection()
			SHADOW.placeDevice(caster, "shrapnel", {pos = position, dir = direction,
				tiles = SHADOW.coneTiles(position, direction, 5)})
			SHADOW.afterCast(caster, 1407)
			return true
		end)
end

handlers[1408] = function(player) -- Concussion Mine
	return SHADOW.aim(player, 1408, function(caster, position)
		SHADOW.placeDevice(caster, "concussion", {pos = position})
		return true
	end)
end

-- Losowe wolne kratki w promieniu od srodka (miny z Explosive Arsenal, kopie Grand Illusion).
function SHADOW.scatter(center, radius, count)
	local candidates = {}
	for dx = -radius, radius do
		for dy = -radius, radius do
			local p = pos(center.x + dx, center.y + dy, center.z)
			if placeable(p) then
				candidates[#candidates + 1] = p
			end
		end
	end
	local result = {}
	while #result < count and #candidates > 0 do
		result[#result + 1] = table.remove(candidates, math.random(#candidates))
	end
	return result
end

handlers[1410] = function(player) -- Explosive Arsenal
	return SHADOW.aim(player, 1410, function(caster, position)
		caster:getPosition():sendDistanceEffect(position, CONST_ANI_EXPLOSION)
		local points = SHADOW.points(caster, 1410)
		for _, spot in ipairs(SHADOW.scatter(position, SHADOW.devices.arsenalSpread, SHADOW.step(caster, 1410))) do
			SHADOW.placeDevice(caster, "arsenal", {pos = spot, points = points, free = true,
				lifeMs = SHADOW.devices.arsenalLifeMs})
		end
		return true
	end)
end

handlers[1412] = function(player) -- Demolition
	return SHADOW.aim(player, 1412, function(caster, position)
		local device = SHADOW.placeDevice(caster, "demolition", {pos = position, free = true,
			armed = true, lifeMs = (SHADOW.devices.demolitionCountdown + 2) * 1000})
		device.blowAt = now() + SHADOW.devices.demolitionCountdown * 1000
		position:sendMagicEffect(CONST_ME_YELLOW_RINGS)
		return true
	end)
end

-- Field Workshop (totem): odbudowuje zuzyte pulapki, +1 do limitow, oslona, wybuch na koniec.
function SHADOW.workshopTick(totem, owner, entry)
	local data = entry.data
	local t = now()
	if t < (data.nextRebuild or 0) then
		return
	end
	data.nextRebuild = t + SHADOW.value(owner, 1411, "rebuild") * 1000
	local pid = owner:getId()
	local list = st().sprung[pid]
	if not list then
		return
	end
	local where = totem:getPosition()
	for i, spent in ipairs(list) do
		if t - spent.at > SHADOW.devices.sprungKeepMs then
			table.remove(list, i)
			return
		end
		if distance(spent.pos, where) <= SHADOW.workshop.range
				and SHADOW.countDevices(pid, "trap") < SHADOW.limitOf(owner, "trap") then
			table.remove(list, i)
			SHADOW.placeDevice(owner, spent.kind, {pos = spent.pos, tiles = spent.tiles, anchors = spent.anchors,
				dir = spent.dir, points = spent.points, armed = true})
			where:sendDistanceEffect(spent.pos, CONST_ANI_SMALLSTONE)
			return
		end
	end
end

function SHADOW.workshopBlast(totem, owner, entry)
	if entry.data.exploded or not owner then
		return
	end
	entry.data.exploded = true
	SHADOW.blast(owner, totem:getPosition(), 1, SHADOW.value(owner, 1411, "blast"), newChain(owner:getId()))
end

if TOTEMS and TOTEMS.define then
	TOTEMS.define("workshop", {
		name = "Field Workshop",
		outfit = SHADOW.workshop.outfit,
		durationMs = SHADOW.workshop.durationMs,
		intervalMs = SHADOW.workshop.intervalMs,
		lifePercent = SHADOW.workshop.lifePercent,
		group = "workshop",
		limit = function() return 1 end,
		onPlace = function(totem, owner, entry)
			totem:registerEvent("ShadowWorkshopDeath")
			entry.data.nextRebuild = now() + SHADOW.value(owner, 1411, "rebuild") * 1000
		end,
		onTick = function(totem, owner, entry)
			SHADOW.workshopTick(totem, owner, entry)
		end,
		onRemove = function(totem, owner, entry, reason)
			if reason == "expired" then
				SHADOW.workshopBlast(totem, owner, entry)
			end
		end,
	})
end

-- Smierc warsztatu (zniszczony przez wrogow) - creaturescripts/shadow_spells.lua.
function SHADOW.onWorkshopDeath(creature)
	local entry = TOTEMS and TOTEMS.entryOf(creature)
	if entry then
		SHADOW.workshopBlast(creature, Player(entry.owner), entry)
	end
end

handlers[1411] = function(player) -- Field Workshop
	return SHADOW.aim(player, 1411, function(caster, position)
		local totem, err = TOTEMS.place(caster, "workshop", position)
		if not totem then
			return cancel(caster, err or "You cannot place it there.")
		end
		return true
	end)
end

function SHADOW.workshopGuard(player)
	if not TOTEMS then
		return 0
	end
	local entry = TOTEMS.nearest(player, SHADOW.workshop.guardRange, "workshop")
	return entry and SHADOW.value(player, 1411, "reduction") or 0
end

-- ------------------------------------------------------------------
-- Trickster: iluzje, unik, Guile
-- ------------------------------------------------------------------

local function illusionsOf(pid)
	local list = st().illusions[pid]
	if not list then
		list = {}
		st().illusions[pid] = list
	end
	return list
end

-- Zywe iluzje gracza (martwe wypadaja z listy). kind = filtr (nil = wszystkie poza klonem).
function SHADOW.listIllusions(player, kind)
	local pid = type(player) == "number" and player or player:getId()
	local list = st().illusions[pid]
	if not list then
		return {}
	end
	local alive, result = {}, {}
	for _, entry in ipairs(list) do
		local creature = Creature(entry.cid)
		if creature then
			alive[#alive + 1] = entry
			if (kind == nil and entry.kind ~= "clone") or entry.kind == kind then
				result[#result + 1] = entry
			end
		end
	end
	st().illusions[pid] = #alive > 0 and alive or nil
	return result
end

function SHADOW.removeIllusion(pid, entry, quiet)
	local list = st().illusions[pid]
	if list then
		for i = #list, 1, -1 do
			if list[i] == entry then
				table.remove(list, i)
			end
		end
		if #list == 0 then
			st().illusions[pid] = nil
		end
	end
	local creature = Creature(entry.cid)
	if creature then
		if not quiet then
			creature:getPosition():sendMagicEffect(CONST_ME_POFF)
		end
		creature:remove()
	end
end

function SHADOW.illusionLimit(player)
	return SHADOW.buffActive(player, "master") and SHADOW.illusions.masterLimit or SHADOW.illusions.limit
end

-- Nowa iluzja. opts: kind, ms, lifePercent (albo health), position, counts (do limitu), monster.
function SHADOW.spawnIllusion(player, opts)
	local pid = player:getId()
	local rules = SHADOW.illusions
	if opts.counts then
		local counted = {}
		for _, entry in ipairs(SHADOW.listIllusions(player)) do
			if entry.counts then
				counted[#counted + 1] = entry
			end
		end
		local limit = SHADOW.illusionLimit(player)
		local i = 1
		while #counted - i + 1 >= limit do
			SHADOW.removeIllusion(pid, counted[i])
			i = i + 1
		end
	end
	local where = opts.position or player:getPosition()
	local monster = Game.createMonster(opts.monster or rules.monster, where, true, false)
	if not monster then
		return nil
	end
	monster:setMaster(player)
	monster:setOutfit(player:getOutfit())
	-- iluzje nosza nazwe gracza (Monster::setName w tym silniku odsyla stwora widzom); klon zostaje klonem
	if opts.kind ~= "clone" and monster.rename then
		monster:rename(player:getName(), player:getName())
	end
	local health = opts.health or math.max(1, math.floor(player:getMaxHealth() * (opts.lifePercent or 10) / 100))
	monster:setMaxHealth(health)
	monster:addHealth(health)
	monster:registerEvent("ShadowIllusionDeath")
	local ms = opts.ms
	if AURAS and AURAS.isActive(player, "Distortion") then
		ms = ms * (1 + SHADOW.value(player, 1508, "duration") / 100)
	end
	local entry = {cid = monster:getId(), kind = opts.kind, expires = now() + ms, counts = opts.counts or false}
	local list = illusionsOf(pid)
	list[#list + 1] = entry
	monster:getPosition():sendMagicEffect(CONST_ME_MAGIC_BLUE)
	SHADOW.wake()
	return monster, entry
end

function SHADOW.afterimage(player, kind, position)
	return SHADOW.spawnIllusion(player, {kind = kind or "afterimage", ms = SHADOW.illusions.afterimageMs,
		health = 1, monster = SHADOW.illusions.afterimage, position = position})
end

-- Iluzja zniszczona przez wroga (creaturescripts/shadow_spells.lua): +1 Guile.
function SHADOW.onIllusionDeath(creature)
	local cid = creature:getId()
	for pid, list in pairs(st().illusions) do
		for i = #list, 1, -1 do
			if list[i].cid == cid then
				table.remove(list, i)
				local player = Player(pid)
				if player then
					SHADOW.addGuile(player, 1)
				end
			end
		end
		if #list == 0 then
			st().illusions[pid] = nil
		end
	end
end

-- Iluzja najblizej pozycji (w zasiegu), bez klona.
function SHADOW.nearestIllusion(player, position, range)
	local best, bestDistance
	for _, entry in ipairs(SHADOW.listIllusions(player)) do
		local creature = Creature(entry.cid)
		local d = creature and distance(creature:getPosition(), position)
		if d and d <= range and (not bestDistance or d < bestDistance) then
			best, bestDistance = entry, d
		end
	end
	return best
end

-- Buffy Trickstera: blur, misdirection, master (koniec w ms; misdirection z wartoscia).
function SHADOW.buffActive(player, name)
	local buffs = st().buffs[player:getId()]
	local entry = buffs and buffs[name]
	if not entry then
		return false
	end
	if entry.expires < now() then
		buffs[name] = nil
		return false
	end
	return true
end

function SHADOW.setBuff(player, name, ms, value)
	local pid = player:getId()
	local buffs = st().buffs[pid] or {}
	buffs[name] = {expires = now() + ms, value = value}
	st().buffs[pid] = buffs
end

function SHADOW.evasion(player)
	local total = SHADOW.passive(player, 1511, "evasion")
	local buffs = st().buffs[player:getId()]
	if SHADOW.buffActive(player, "blur") then
		total = total + SHADOW.value(player, 1505, "evasion")
	end
	if SHADOW.buffActive(player, "misdirection") then
		total = total + (buffs.misdirection.value or 0)
	end
	if SHADOW.buffActive(player, "master") then
		total = total + SHADOW.value(player, 1512, "evasion")
	end
	if AURAS and AURAS.isActive(player, "Distortion")
			and SHADOW.nearestIllusion(player, player:getPosition(), SHADOW.illusions.distortionRange) then
		total = total + SHADOW.value(player, 1508, "evasion")
	end
	return math.min(SHADOW.evasionCap, total)
end

function SHADOW.guileMax(player)
	return SHADOW.guile.max + (SHADOW.knows(player, 1511) and SHADOW.guile.untouchableBonus or 0)
end

-- Guile traci 1 co sekunde po 8 s bez nowego (liczone leniwie od "last").
function SHADOW.guileOf(player)
	local pid = player:getId()
	local entry = st().guile[pid]
	if not entry then
		return 0
	end
	local idle = now() - entry.last
	if idle <= SHADOW.guile.decayDelayMs then
		return entry.amount
	end
	local lost = math.floor((idle - SHADOW.guile.decayDelayMs) / SHADOW.guile.decayIntervalMs) + 1
	local amount = math.max(0, entry.amount - lost)
	if amount == 0 then
		st().guile[pid] = nil
	end
	return amount
end

-- Untouchable: szybciej przy 5+ Guile.
function SHADOW.updateGuileSpeed(player, amount)
	amount = amount or SHADOW.guileOf(player)
	local speed = SHADOW.passive(player, 1511, "speed")
	local pid = player:getId()
	local fast = speed > 0 and amount >= SHADOW.guile.speedAt
	local entry = st().guile[pid]
	if fast and not (entry and entry.fast) then
		SHADOW.setSpeed(player, SHADOW.guile.speedSubId, speed)
	elseif not fast and (entry == nil or entry.fast) then
		SHADOW.clearSpeed(player, SHADOW.guile.speedSubId)
	end
	if entry then
		entry.fast = fast
	end
end

function SHADOW.addGuile(player, amount)
	local current = SHADOW.guileOf(player)
	local total = math.min(SHADOW.guileMax(player), current + amount)
	local entry = st().guile[player:getId()] or {}
	entry.amount, entry.last = total, now()
	st().guile[player:getId()] = entry
	SHADOW.updateGuileSpeed(player, total)
	if total ~= current then
		tell(player, string.format("Guile: %d/%d.", total, SHADOW.guileMax(player)))
	end
	SHADOW.wake()
	return total
end

-- Wydaje caly Guile (Master of Tricks: bez zuzycia). Zwraca ilosc.
function SHADOW.spendGuile(player)
	local amount = SHADOW.guileOf(player)
	if amount > 0 and not SHADOW.buffActive(player, "master") then
		st().guile[player:getId()] = nil
		SHADOW.updateGuileSpeed(player, 0)
	end
	return amount
end

function SHADOW.onEvade(player)
	textEffect(player:getPosition(), "evaded", CONST_ME_BLOCKHIT)
	SHADOW.addGuile(player, 1)
	if SHADOW.buffActive(player, "blur") and #SHADOW.listIllusions(player, "blur") < SHADOW.illusions.blurAfterimages then
		SHADOW.afterimage(player, "blur")
	end
end

-- Zamiana miejscami z iluzja (Misdirection, Escape Artist). Escape Artist uwalnia przy okazji.
function SHADOW.swap(player, entry)
	local creature = Creature(entry.cid)
	if not creature then
		return false
	end
	local from = copyPos(player:getPosition())
	local to = copyPos(creature:getPosition())
	if from.z ~= to.z then
		return false
	end
	player:teleportTo(to)
	creature:teleportTo(from)
	from:sendMagicEffect(CONST_ME_TELEPORT)
	to:sendMagicEffect(CONST_ME_TELEPORT)
	if SHADOW.knows(player, 1509) then
		SHADOW.freeFromBinds(player)
	end
	return true
end

-- Potwory, ktore celuja w gracza, przez ms atakuja iluzje (Feint, Misdirection).
function SHADOW.redirect(player, monsters, entry, ms)
	local pid = player:getId()
	local list = st().redirect[pid] or {}
	local expires = now() + ms
	for _, monster in ipairs(monsters) do
		list[#list + 1] = {monster = monster:getId(), illusion = entry.cid, expires = expires}
		local illusion = Creature(entry.cid)
		if illusion then
			monster:selectTarget(illusion)
		end
	end
	st().redirect[pid] = list
	SHADOW.wake()
end

function SHADOW.attackersOf(player, range)
	local result = {}
	range = range or 8
	for _, creature in ipairs(Game.getSpectators(player:getPosition(), false, false, range, range, range, range) or {}) do
		if creature:isMonster() then
			local target = creature:getTarget()
			if target and target:getId() == player:getId() then
				result[#result + 1] = creature
			end
		end
	end
	return result
end

handlers[1501] = function(player, variant) -- Feint
	local target = targetOf(variant)
	if not alive(target) then
		return false
	end
	if not SHADOW.strike(player, target, {percent = SHADOW.value(player, 1501, "damage"),
			effect = CONST_ME_HITAREA, distanceEffect = CONST_ANI_THROWINGKNIFE}) then
		return false
	end
	local target2 = Creature(variant:getNumber())
	local _, entry = SHADOW.afterimage(player, "feint")
	if entry and target2 and target2:isMonster() then
		SHADOW.redirect(player, {target2}, entry, SHADOW.value(player, 1501, "redirect") * 1000)
	end
	return true
end

handlers[1502] = function(player) -- Mirror Image
	local count = SHADOW.step(player, 1502)
	local ms = SHADOW.value(player, 1502, "duration") * 1000
	local life = SHADOW.value(player, 1502, "life")
	local made = 0
	for _ = 1, count do
		if SHADOW.spawnIllusion(player, {kind = "mirror", ms = ms, lifePercent = life, counts = true}) then
			made = made + 1
		end
	end
	if made == 0 then
		return cancel(player, "There is not enough room for your images.")
	end
	return true
end

handlers[1503] = function(player) -- Blink
	return SHADOW.aim(player, 1503, function(caster, position)
		local tile = Tile(position)
		local blocked = tile:getCreatureCount() > 0 or tile:hasFlag(TILESTATE_PROTECTIONZONE)
			or (tile.getHouse and tile:getHouse() ~= nil)
			or (TILESTATE_FLOORCHANGE and tile:hasFlag(TILESTATE_FLOORCHANGE))
			or (TILESTATE_TELEPORT and tile:hasFlag(TILESTATE_TELEPORT))
			or (tile.isWalkable and not tile:isWalkable())
		-- teleportTo w silniku idzie z FLAG_NOLIMIT - kratke sprawdzamy sami
		if not blocked and tile.queryAdd and RETURNVALUE_NOERROR then
			blocked = tile:queryAdd(caster, 0) ~= RETURNVALUE_NOERROR
		end
		if blocked then
			return cancel(caster, "You cannot blink there.")
		end
		local from = copyPos(caster:getPosition())
		caster:teleportTo(position)
		from:sendMagicEffect(CONST_ME_TELEPORT)
		position:sendMagicEffect(CONST_ME_TELEPORT)
		SHADOW.afterimage(caster, "afterimage", from)
		if SHADOW.knows(caster, 1509) then
			SHADOW.freeFromBinds(caster)
		end
		return true
	end, {
		range = function(caster) return SHADOW.step(caster, 1503) end,
		cooldown = function(caster) return SHADOW.value(caster, 1503, "cooldown") * 1000 end,
	})
end

handlers[1504] = function(player, variant) -- Cheap Shot
	local target = targetOf(variant)
	if not alive(target) then
		return false
	end
	local guile = SHADOW.spendGuile(player)
	local percent = SHADOW.value(player, 1504, "damage") + SHADOW.value(player, 1504, "perGuile") * guile
	if not SHADOW.strike(player, target, {percent = percent, effect = CONST_ME_HITAREA,
			distanceEffect = CONST_ANI_THROWINGSTAR}) then
		return false
	end
	if guile > 0 then
		tell(player, string.format("Cheap Shot with %d Guile.", guile))
	end
	return true
end

handlers[1505] = function(player) -- Blur
	SHADOW.setBuff(player, "blur", SHADOW.illusions.blurMs)
	player:getPosition():sendMagicEffect(CONST_ME_MAGIC_BLUE)
	tell(player, string.format("Blur: +%d%% evasion.", SHADOW.value(player, 1505, "evasion")))
	return true
end

handlers[1506] = function(player) -- Misdirection
	return SHADOW.aim(player, 1506, function(caster, position)
		local entry = SHADOW.nearestIllusion(caster, position, 1)
		local creature = entry and Creature(entry.cid)
		if not creature or distance(caster:getPosition(), creature:getPosition()) > SHADOW.illusions.misdirectionRange then
			return cancel(caster, "Click one of your illusions.")
		end
		local attackers = SHADOW.attackersOf(caster)
		if not SHADOW.swap(caster, entry) then
			return false
		end
		SHADOW.redirect(caster, attackers, entry, SHADOW.value(caster, 1506, "redirect") * 1000)
		SHADOW.setBuff(caster, "misdirection", SHADOW.illusions.misdirectionEvasionMs, SHADOW.value(caster, 1506, "evasion"))
		return true
	end, {allowAny = true})
end

handlers[1507] = function(player) -- Shadow Clone
	return CASTING.start(player, {spell = "Shadow Clone", time = SHADOW.castTimes[1507]}, nil, function(caster)
		for _, old in ipairs(SHADOW.listIllusions(caster, "clone")) do
			SHADOW.removeIllusion(caster:getId(), old)
		end
		local monster, entry = SHADOW.spawnIllusion(caster, {kind = "clone", monster = SHADOW.illusions.clone,
			ms = SHADOW.value(caster, 1507, "duration") * 1000, lifePercent = SHADOW.illusions.cloneLifePercent})
		if not monster then
			return cancel(caster, "There is not enough room for your clone.")
		end
		entry.nextAttack = now() + SHADOW.illusions.cloneAttackMs
		SHADOW.afterCast(caster, 1507)
		return true
	end)
end

-- Shadow Clone powtarza atak gracza za Y% jego obrazen (z pozycji klona).
function SHADOW.cloneEcho(player, targetId, value, combatType, effectId)
	local clones = SHADOW.listIllusions(player, "clone")
	if #clones == 0 then
		return
	end
	local echo = scaled(value, SHADOW.value(player, 1507, "echo") / 100)
	if echo >= 0 then
		return
	end
	addEvent(SHADOW.cloneStrike, SHADOW.illusions.cloneEchoDelayMs, player:getId(), clones[1].cid, targetId, echo,
		combatType or COMBAT_PHYSICALDAMAGE, effectId or CONST_ME_NONE)
end

function SHADOW.cloneStrike(pid, cloneId, targetId, value, combatType, effectId)
	local player, clone, target = Player(pid), Creature(cloneId), Creature(targetId)
	if not player or not clone or not alive(target) then
		return
	end
	local from, to = clone:getPosition(), target:getPosition()
	if distance(from, to) > SHADOW.illusions.cloneRange then
		return
	end
	from:sendDistanceEffect(to, CONST_ANI_THROWINGKNIFE)
	SHADOW.striking = {player = pid, dealt = 0, clone = true}
	pcall(doTargetCombat, pid, target, combatType, value, value, effectId, ORIGIN_CONDITION)
	SHADOW.striking = nil
end

handlers[1510] = function(player) -- Grand Illusion
	return CASTING.start(player, {spell = "Grand Illusion", time = SHADOW.castTimes[1510]}, nil, function(caster)
		local origin = caster:getPosition()
		-- Tylko wrogowie w linii wzroku: kopia stawiana przy wrogu za sciana bila go przez przeszkode,
		-- a gracz ladowal po jej drugiej stronie (audyt 26.11.2026, 09-03).
		local enemies = {}
		for _, enemy in ipairs(PROFESSION_SPELLS.enemiesAround(caster, origin, SHADOW.illusions.grandRange, SHADOW.illusions.grandRange)) do
			if origin:isSightClear(enemy:getPosition()) then
				enemies[#enemies + 1] = enemy
			end
		end
		if #enemies == 0 then
			return cancel(caster, "There are no enemies nearby.")
		end
		table.sort(enemies, function(a, b)
			return distance(a:getPosition(), origin) < distance(b:getPosition(), origin)
		end)
		local copies = SHADOW.step(caster, 1510) + SHADOW.spendGuile(caster)
		local percent = SHADOW.value(caster, 1510, "damage")
		local made = {}
		for i = 1, math.min(copies, #enemies) do
			local enemy = enemies[i]
			-- kratka przy wrogu tez musi byc widoczna z miejsca rzucajacego (wrog w przejsciu,
			-- wolna kratka za rogiem sciany)
			local spot
			for _, candidate in ipairs(SHADOW.scatter(enemy:getPosition(), 1, 9)) do
				if origin:isSightClear(candidate) then
					spot = candidate
					break
				end
			end
			if spot then
				origin:sendDistanceEffect(spot, CONST_ANI_WHIRLWINDSWORD)
				local _, entry = SHADOW.spawnIllusion(caster, {kind = "grand", ms = SHADOW.illusions.grandMs,
					lifePercent = 10, position = spot})
				if entry then
					made[#made + 1] = entry
				end
			end
			SHADOW.strike(caster, enemy, {percent = percent, effect = CONST_ME_HITAREA, noEcho = true})
		end
		-- gracz pojawia sie w miejscu jednej z kopii (ta kopia znika - to byl on); silnik moze postawic
		-- stwora obok zajetej kratki, wiec liczy sie miejsce, w ktorym kopia naprawde stoi
		local reachable = {}
		for _, entry in ipairs(made) do
			local creature = Creature(entry.cid)
			if creature and origin:isSightClear(creature:getPosition()) then
				reachable[#reachable + 1] = entry
			end
		end
		if #reachable > 0 then
			local entry = reachable[math.random(#reachable)]
			local creature = Creature(entry.cid)
			if creature then
				local spot = copyPos(creature:getPosition())
				SHADOW.removeIllusion(caster:getId(), entry, true)
				caster:teleportTo(spot)
				spot:sendMagicEffect(CONST_ME_TELEPORT)
			end
		end
		SHADOW.afterCast(caster, 1510)
		return true
	end)
end

-- Master of Tricks nosi efekt runiczny, dopoki trwa (prosba usera 24.11.2026).
SHADOW.masterRuneEffect = 42 -- "Watchers" w RUNE_EFFECTS (lib/core/runeeffects.lua)

local function masterRuneEnd(playerId)
	if not RUNE_OVERRIDE then
		return
	end
	local player = Player(playerId)
	if not player then
		RUNE_OVERRIDE.forget(playerId)
	elseif not SHADOW.buffActive(player, "master") then
		-- rzucony ponownie przed koncem: efekt zdejmie zdarzenie nowszego rzutu
		RUNE_OVERRIDE.clear(player, "Master of Tricks")
	end
end

handlers[1512] = function(player) -- Master of Tricks
	local ms = SHADOW.value(player, 1512, "duration") * 1000
	SHADOW.setBuff(player, "master", ms)
	if RUNE_OVERRIDE then
		RUNE_OVERRIDE.set(player, "Master of Tricks", SHADOW.masterRuneEffect)
		addEvent(masterRuneEnd, ms + 100, player:getId())
	end
	player:getPosition():sendMagicEffect(CONST_ME_MAGIC_BLUE)
	tell(player, "Master of Tricks.")
	return true
end

-- Po kazdym czarze Shadowa: Master of Tricks zostawia iluzje obok gracza.
function SHADOW.afterCast(player, id)
	if id ~= 1512 and SHADOW.buffActive(player, "master") then
		SHADOW.spawnIllusion(player, {kind = "trick", ms = SHADOW.value(player, 1502, "duration") * 1000,
			lifePercent = SHADOW.value(player, 1502, "life"), counts = true})
	end
end

-- ------------------------------------------------------------------
-- Aury (Nightcloak, Distortion) - wspolny system AURAS, rezerwacja many
-- ------------------------------------------------------------------

if AURAS and AURAS.register then
	AURAS.register({
		name = "Nightcloak",
		tick = 500,
		mana = 0,
		messageOn = "Nightcloak: you melt into the shadows when the fighting stops.",
		messageOff = "Your Nightcloak fades.",
		onStart = function(player)
			PROFESSION_SPELLS.reserveMana(player, 1302, SHADOW.reservations[1302])
			player:getPosition():sendMagicEffect(CONST_ME_PURPLESMOKE or CONST_ME_POFF)
		end,
		onStop = function(player)
			PROFESSION_SPELLS.releaseMana(player, 1302)
			SHADOW.clearSpeed(player, SHADOW.hidden.speedSubId)
		end,
		onTick = function(player)
			SHADOW.nightcloakTick(player)
			return true
		end,
	})
	AURAS.register({
		name = "Distortion",
		runeEffect = 56, -- "Ascension", prosba usera 24.11.2026
		tick = 1000,
		mana = 0,
		messageOn = "The air shimmers around you and your illusions.",
		messageOff = "The shimmering fades.",
		onStart = function(player)
			PROFESSION_SPELLS.reserveMana(player, 1508, SHADOW.reservations[1508])
			player:getPosition():sendMagicEffect(CONST_ME_MAGIC_BLUE)
		end,
		onStop = function(player)
			PROFESSION_SPELLS.releaseMana(player, 1508)
		end,
		onTick = function(player)
			return true
		end,
	})
end

function SHADOW.nightcloakTick(player)
	if SHADOW.isHidden(player) then
		return
	end
	local last = st().lastCombat[player:getId()] or 0
	if now() - last >= SHADOW.value(player, 1302, "delay") * 1000 then
		SHADOW.hide(player, SHADOW.hidden.nightcloakMs, {source = "nightcloak"})
	end
end

handlers[1302] = function(player)
	return AURAS.toggle(player, "Nightcloak")
end

handlers[1508] = function(player)
	return AURAS.toggle(player, "Distortion")
end

-- ------------------------------------------------------------------
-- Wejscie ze skryptow czarow
-- ------------------------------------------------------------------

function SHADOW.cast(creature, variant, id)
	local player = creature and creature:getPlayer()
	if not player then
		return false
	end
	local handler = handlers[id]
	if not handler then
		return false
	end
	local ok, result = pcall(handler, player, variant)
	if not ok then
		print("[SHADOW] " .. tostring(SHADOW.spells[id]) .. ": " .. tostring(result))
		return false
	end
	-- czary z celownikiem i z ladowaniem wolaja afterCast same (po kliknieciu / na koniec)
	if result and not SHADOW.aimed[id] and not SHADOW.castTimes[id] then
		SHADOW.afterCast(player, id)
	end
	return result == true
end

-- ------------------------------------------------------------------
-- Tick stanu
-- ------------------------------------------------------------------

local function processIllusions(pid, t, slow)
	local player = Player(pid)
	if not player then
		for _, entry in ipairs(st().illusions[pid] or {}) do
			local creature = Creature(entry.cid)
			if creature then
				creature:remove()
			end
		end
		st().illusions[pid] = nil
		return
	end
	local snapshot = {}
	for i, entry in ipairs(st().illusions[pid] or {}) do
		snapshot[i] = entry
	end
	for _, entry in ipairs(snapshot) do
		if entry.expires < t then
			SHADOW.removeIllusion(pid, entry)
		end
	end
	-- Mirror Image: potwory losuja miedzy graczem a jego obrazami
	if slow then
		local mirrors = SHADOW.listIllusions(player, "mirror")
		local tricks = SHADOW.listIllusions(player, "trick")
		for _, e in ipairs(tricks) do
			mirrors[#mirrors + 1] = e
		end
		if #mirrors > 0 then
			for _, monster in ipairs(SHADOW.attackersOf(player)) do
				if math.random(#mirrors + 1) <= #mirrors then
					local creature = Creature(mirrors[math.random(#mirrors)].cid)
					if creature then
						monster:selectTarget(creature)
					end
				end
			end
		end
	end
	-- Shadow Clone bije cel gracza
	for _, entry in ipairs(SHADOW.listIllusions(player, "clone")) do
		if t >= (entry.nextAttack or 0) then
			entry.nextAttack = t + SHADOW.illusions.cloneAttackMs
			local target = player:getTarget()
			if alive(target) then
				local minimum, maximum = SPELL_DAMAGE.values(player, "dexterity", "physical")
				local value = scaled(math.random(math.min(minimum, maximum), math.max(minimum, maximum)),
					SHADOW.value(player, 1507, "echo") / 100)
				if value < 0 then
					SHADOW.cloneStrike(pid, entry.cid, target:getId(), value, COMBAT_PHYSICALDAMAGE, CONST_ME_HITAREA)
				end
			end
		end
	end
end

local function processRedirects(pid, t)
	local list = st().redirect[pid]
	local keep = {}
	for _, r in ipairs(list) do
		local monster, illusion = Creature(r.monster), Creature(r.illusion)
		if r.expires >= t and monster and illusion then
			local target = monster:getTarget()
			if not target or target:getId() ~= r.illusion then
				monster:selectTarget(illusion)
			end
			keep[#keep + 1] = r
		end
	end
	st().redirect[pid] = #keep > 0 and keep or nil
end

local stumbleSteps = {{0, -1}, {1, 0}, {0, 1}, {-1, 0}}

local function processConcussed(t)
	for cid, entry in pairs(st().concussed) do
		local monster = Creature(cid)
		if not monster or entry.expires < t then
			st().concussed[cid] = nil
		else
			monster:setTarget(nil)
			if math.random(2) == 1 then
				-- creature:move(kierunek) idzie z FLAG_NOLIMIT (przez sciany i stwory) - krok przez kratke z flagami 0
				local step = stumbleSteps[math.random(#stumbleSteps)]
				local p = monster:getPosition()
				local tile = Tile(pos(p.x + step[1], p.y + step[2], p.z))
				if tile then
					monster:move(tile, 0)
				end
			end
		end
	end
end

local function tickBody()
	local s = st()
	local t = now()
	s.ticks = s.ticks + 1
	local refresh = s.ticks % SHADOW.devices.visualRefreshTicks == 0
	local slow = s.ticks % 8 == 0

	for pid, list in pairs(s.devices) do
		local ok, err = pcall(processDevices, pid, list, t, refresh)
		if not ok then
			print("[SHADOW] devices: " .. tostring(err))
		end
	end
	for pid in pairs(s.illusions) do
		local ok, err = pcall(processIllusions, pid, t, slow)
		if not ok then
			print("[SHADOW] illusions: " .. tostring(err))
		end
	end
	for pid in pairs(s.redirect) do
		pcall(processRedirects, pid, t)
	end
	processConcussed(t)
	-- dym: ponowne ukrycie 1.5 s po walce
	for pid, smoke in pairs(s.smoke) do
		local player = Player(pid)
		if not player or smoke.expires < t then
			s.smoke[pid] = nil
		elseif SHADOW.inSmoke(player) and not SHADOW.isHidden(player)
				and t - (s.lastCombat[pid] or 0) >= SHADOW.hidden.smokeRehideMs then
			SHADOW.hide(player, smoke.expires - t, {source = "smoke"})
		end
		if slow and player then
			for dx = -1, 1 do
				for dy = -1, 1 do
					pos(smoke.x + dx, smoke.y + dy, smoke.z):sendMagicEffect(CONST_ME_BLACKSMOKE or CONST_ME_POFF)
				end
			end
		end
	end
	-- Contract: znacznik nad celem, wygasanie
	for pid, contract in pairs(s.contract) do
		local target = Creature(contract.target)
		if contract.expires < t or not Player(pid) or not target then
			s.contract[pid] = nil
		elseif slow then
			target:getPosition():sendMagicEffect(CONST_ME_MORTAREA)
		end
	end
	-- Hidden, ktory skonczyl sie czasem (sprzatanie szybkosci Nightcloak)
	for pid in pairs(s.hidden) do
		local player = Player(pid)
		if not player then
			s.hidden[pid] = nil
		else
			SHADOW.isHidden(player)
		end
	end
	-- Guile: zanik i szybkosc Untouchable
	for pid in pairs(s.guile) do
		local player = Player(pid)
		if not player then
			s.guile[pid] = nil
		else
			local amount = SHADOW.guileOf(player)
			SHADOW.updateGuileSpeed(player, amount)
		end
	end
	for id, chain in pairs(s.chains) do
		if t - chain.started > 15000 then
			s.chains[id] = nil
		end
	end
end

-- Blad w jednym przebiegu nie moze zatrzymac petli na stale (flaga loopRunning zostalaby ustawiona).
tick = function()
	local ok, err = pcall(tickBody)
	if not ok then
		print("[SHADOW] tick: " .. tostring(err))
	end
	if anyWork() then
		addEvent(tick, SHADOW.devices.tickMs)
	else
		st().loopRunning = false
	end
end

-- ------------------------------------------------------------------
-- Haki profesji (PROFESSION_SPELLS)
-- ------------------------------------------------------------------

function SHADOW.refresh(player)
	-- Ukrycie zyje w pamieci procesu (st().hidden), a warunek niewidzialnosci ma dodatni czas, wiec
	-- silnik zapisuje go przy wylogowaniu i oddaje przy logowaniu - juz bez wpisu, po ktorym atak
	-- i trafienie go zdejmuja (audyt 26.11.2026, 09-02). Warunek bez wpisu to zawsze sierota.
	if not st().hidden[player:getId()] then
		player:removeCondition(CONDITION_INVISIBLE, CONDITIONID_COMBAT, SHADOW.hidden.subId)
		SHADOW.clearSpeed(player, SHADOW.hidden.speedSubId)
	end
	local critChance = SHADOW.passive(player, 1307, "critChance")
	local critDamage = SHADOW.passive(player, 1311, "critDamage")
	if critChance > 0 then
		PROFESSION_SPELLS.setPassive(player, 11307, {[CONDITION_PARAM_SPECIALSKILL_CRITICALHITCHANCE] = math.floor(critChance * 100)})
	else
		PROFESSION_SPELLS.clearPassive(player, 11307)
	end
	if critDamage > 0 then
		PROFESSION_SPELLS.setPassive(player, 11311, {[CONDITION_PARAM_SPECIALSKILL_CRITICALHITAMOUNT] = math.floor(critDamage * 100)})
	else
		PROFESSION_SPELLS.clearPassive(player, 11311)
	end
	SHADOW.updateGuileSpeed(player)
end

-- Gracz (albo jego przywolanie) trafia cel.
function SHADOW.onDealDamage(player, target, primary, primaryType, secondary, secondaryType, origin, source)
	local pid = player:getId()
	st().lastCombat[pid] = now()
	if SHADOW.striking then
		-- trafienie z SHADOW.strike: reszta (krytyk, ujawnienie) dzieje sie tam
		SHADOW.striking.dealt = SHADOW.striking.dealt + primary + secondary
		return primary, primaryType, secondary, secondaryType
	end
	if origin == ORIGIN_CONDITION then
		return primary, primaryType, secondary, secondaryType
	end
	local factor = 1
	local silent = SHADOW.silentActive(player)
	if silent then
		factor = factor * (1 + SHADOW.value(player, 1312, "damage") / 100)
	end
	local byHand = source == nil or source:getId() == pid
	if byHand and (origin == ORIGIN_MELEE or origin == ORIGIN_RANGED) and SHADOW.sneakReady(player) then
		-- Sneak Attack zwyklym atakiem: krytyk na pewno (silnik mogl juz doliczyc swoj)
		factor = factor * (1 + (SHADOW.crit.baseDamage + SHADOW.critDamageOf(player) + SHADOW.crit.sneakDamage) / 100)
		st().sneakUntil[pid] = nil
		textEffect(target:getPosition(), "critical", CONST_ME_CRITICAL_DAMAGE)
		SHADOW.onCritical(player)
	end
	if byHand and SHADOW.isHidden(player) and not silent then
		SHADOW.reveal(player, "attack")
	end
	if factor ~= 1 then
		primary = math.floor(primary * factor + 0.5)
		secondary = math.floor(secondary * factor + 0.5)
	end
	return primary, primaryType, secondary, secondaryType
end

-- Gracz dostaje obrazenia: unik, dym, warsztat, Hidden, Escape Artist.
function SHADOW.onTakeDamage(player, attacker, primary, primaryType, secondary, secondaryType, origin)
	local pid = player:getId()
	local isHit = attacker ~= nil and (origin ~= ORIGIN_CONDITION or SHADOW.striking ~= nil)
	if isHit then
		local chance = SHADOW.evasion(player)
		if chance > 0 and math.random() * 100 < chance then
			SHADOW.onEvade(player)
			return 0, primaryType, 0, secondaryType
		end
	end
	local factor = 1
	if SHADOW.inSmoke(player) then
		factor = factor * (1 - SHADOW.value(player, 1308, "reduction") / 100)
	end
	local guard = SHADOW.workshopGuard(player)
	if guard > 0 then
		factor = factor * (1 - guard / 100)
	end
	if factor ~= 1 then
		primary = math.floor(primary * factor + 0.5)
		secondary = math.floor(secondary * factor + 0.5)
	end
	st().lastCombat[pid] = now()
	if primary + secondary > 0 and SHADOW.isHidden(player) then
		local entry = st().hidden[pid]
		if not SHADOW.silentActive(player) and entry.grace <= now() then
			SHADOW.reveal(player, "hit")
		end
	end
	if isHit and primary + secondary > 0 then
		SHADOW.tryEscape(player)
	end
	return primary, primaryType, secondary, secondaryType
end

-- Escape Artist: szansa na zamiane z iluzja przy trafieniu (najwyzej co 3 s).
function SHADOW.tryEscape(player)
	local chance = SHADOW.passive(player, 1509, "chance")
	if chance <= 0 then
		return false
	end
	local pid, t = player:getId(), now()
	if t < (st().escapeAt[pid] or 0) then
		return false
	end
	local entry = SHADOW.nearestIllusion(player, player:getPosition(), SHADOW.illusions.escapeRange)
	if not entry or math.random() * 100 >= chance then
		return false
	end
	st().escapeAt[pid] = t + SHADOW.illusions.escapeCooldownMs
	-- teleport poza hakiem obrazen
	addEvent(SHADOW.escapeSwap, 0, pid, entry.cid)
	return true
end

function SHADOW.escapeSwap(pid, cid)
	local player = Player(pid)
	if not player then
		return
	end
	for _, entry in ipairs(SHADOW.listIllusions(player)) do
		if entry.cid == cid then
			SHADOW.swap(player, entry)
			tell(player, "Escape Artist!")
			return
		end
	end
end

function SHADOW.onDeath(player)
end

-- Wylogowanie, smierc, logowanie: caly stan gracza znika (pulapki i iluzje razem z nim).
function SHADOW.forget(pid)
	local s = st()
	for _, device in ipairs(s.devices[pid] or {}) do
		hideDevice(device)
	end
	s.devices[pid] = nil
	for _, entry in ipairs(s.illusions[pid] or {}) do
		local creature = Creature(entry.cid)
		if creature then
			creature:remove()
		end
	end
	s.illusions[pid] = nil
	for _, key in ipairs({"hidden", "lastCombat", "sneakUntil", "silent", "contract", "smoke", "critWindow",
			"sprung", "guile", "buffs", "feint", "redirect", "escapeAt"}) do
		s[key][pid] = nil
	end
	for id, chain in pairs(s.chains) do
		if chain.owner == pid then
			s.chains[id] = nil
		end
	end
end

PROFESSION_SPELLS.register({
	key = SHADOW.key,
	vocations = SHADOW.vocations,
	refresh = SHADOW.refresh,
	onDealDamage = SHADOW.onDealDamage,
	onTakeDamage = SHADOW.onTakeDamage,
	onKill = SHADOW.onKill,
	onDeath = SHADOW.onDeath,
	forget = SHADOW.forget,
})
