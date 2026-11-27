-- Czary Priesta (notes/28-czary-priest.md): mechaniki-znaki trzech drzewek i pomocniki
-- dla skryptow czarow w data/spells/scripts/priest/.
--
--   Seraph: Halo - nadmiar leczenia zamienia sie w tarcze na celu; skrzydla; dusza i wskrzeszenie.
--   Oracle: ladunki Foresight (nastepne trafienie chybia), odroczone obrazenia (Time Ward), Rewind,
--           strefy spowolnienia (klepsydra) i zatrzymania czasu, cooldowny.
--   Zealot: Retribution - otrzymane obrazenia gromadza sie w liczniku, czary oddaja je swietym ogniem;
--           poswiecenie zycia dla druzyny.
--
-- Wczytuje go PROFESSION_SPELLS.loadModules (lib/core/profession_spells.lua). Rejestruje sie tam
-- (pasywy w refresh, Time Stop w onDealDamage). Wlasny hak obrazen i leczenia (Halo, Foresight,
-- Time Ward, Retribution, dusza...) siedzi w data/scripts/creaturescripts/priest_spells.lua i dziala
-- na KAZDYM graczu - sojusznik dowolnej profesji tez dostaje Halo, Foresight albo dusze.
-- Silnik wola onHealthChange dopiero PO mana shieldzie i energy shieldzie (game.cpp), wiec
-- Foresight, Halo i Stasis chronia tylko zycie (pkt 5 notatki).
--
-- Stan zyje wylacznie w pamieci procesu: po wylogowaniu, smierci i restarcie przepada.
-- Czar aktywny ma zawsze >= 1 punkt (bez punktu sie nie rzuci - PROFESSION_SPELLS.checkCast);
-- pasywy dzialaja dopiero od 1 punktu (PRIEST.rawPoints).

-- /reload global wykonuje ten plik ponownie - stan graczy musi przezyc podmiane tabeli.
local previous = rawget(_G, "PRIEST")

PRIEST = {
	-- id czaru w drzewku -> nazwa czaru (spellid w spells.xml = 10000 + id; pasywy bez wpisu)
	spells = {
		[2501] = "Holy Light", [2502] = "Blessing", [2503] = "Mercy", [2504] = "Radiance",
		[2505] = "Divine Shield", [2506] = "Light Wings", [2507] = "Sacred Nova", [2508] = "Renewal",
		[2509] = "Angelic Grace", [2510] = "Resurrection", [2511] = "Healing Totem", [2512] = "Seraphic Ascension",
		[2601] = "Omen Bolt", [2602] = "Time Ward", [2603] = "Prophecy", [2604] = "Slow Time",
		[2605] = "Stasis", [2606] = "Mind Blast", [2607] = "Temporal Shift", [2608] = "Clairvoyance",
		[2609] = "Rewind", [2610] = "Time Stop", [2611] = "Prescience", [2612] = "Eye of Eternity",
		[2701] = "Zealous Strike", [2702] = "Fervor", [2703] = "Retribution", [2704] = "Holy Fire",
		[2705] = "Martyrdom", [2706] = "Crusade", [2707] = "Wrath", [2708] = "Fanaticism",
		[2709] = "Penance", [2710] = "Holy War", [2711] = "Conviction", [2712] = "Burning Saint",
	},
	passives = {[2509] = true, [2608] = true, [2611] = true, [2711] = true},

	-- Skalowanie z punktow: wartosc = base + perPoint * punkty (pary {base, perPoint}).
	values = {
		-- Seraph
		[2501] = {damage = {100, 5}, heal = {3, 0.3}},           -- Holy Light
		[2502] = {healing = {5, 1}},                             -- Blessing (aura, % leczenia)
		[2503] = {heal = {15, 1.5}},                             -- Mercy
		[2504] = {damage = {85, 5}, halo = {1, 0.2}},            -- Radiance
		[2505] = {heal = {20, 2}, halo = {5, 0.5}},              -- Divine Shield
		[2506] = {speed = {20, 2}, feather = {2, 0.2}},          -- Light Wings
		[2507] = {damage = {100, 10}, share = {50, 5}},          -- Sacred Nova
		[2508] = {heal = {3, 0.3}},                              -- Renewal (co 2 s)
		[2509] = {damage = {0, 3}, flash = {1, 0.1}},            -- Angelic Grace (pasyw)
		[2510] = {life = {25, 3}, damage = {100, 10}},           -- Resurrection
		[2511] = {heal = {2, 0.2}, cap = {0, 2}},                -- Healing Totem (totem; dawniej Wellspring)
		[2512] = {duration = {10, 1}, smite = {40, 4}},          -- Seraphic Ascension
		-- Oracle
		[2601] = {damage = {100, 5}, chance = {20, 5}},          -- Omen Bolt
		[2602] = {delayed = {20, 2}},                            -- Time Ward (aura)
		[2603] = {duration = {6, 0.5}},                          -- Prophecy (sekundy ladunku)
		[2604] = {slow = {30, 3}, damage = {20, 2}},             -- Slow Time (totem, obr. za sekunde)
		[2605] = {duration = {1.5, 0.1}},                        -- Stasis
		[2606] = {damage = {100, 10}, perCharge = {10, 1}},      -- Mind Blast
		[2607] = {cut = {30, 3}},                                -- Temporal Shift (% pozostalych cooldownow)
		[2608] = {interval = {10, -0.5}},                        -- Clairvoyance (pasyw, sekundy)
		[2609] = {recover = {50, 5}},                            -- Rewind
		[2610] = {duration = {2, 0.2}, bonus = {10, 1}},         -- Time Stop
		[2611] = {recover = {1, 0.4}},                           -- Prescience (pasyw)
		[2612] = {duration = {10, 1}, haste = {20, 2}},          -- Eye of Eternity
		-- Zealot
		[2701] = {damage = {110, 5}, retribution = {5, 0.5}},    -- Zealous Strike
		[2702] = {converted = {9, 1}},                           -- Fervor (aura)
		[2703] = {damage = {75, 5}, retribution = {50, 5}},      -- Retribution
		[2704] = {damage = {95, 5}, retribution = {100, 10}},    -- Holy Fire
		[2705] = {heal = {100, 10}},                             -- Martyrdom (% poswieconego zycia)
		[2706] = {draw = {4, 0.4}},                              -- Crusade (% Retribution na trafienie)
		[2707] = {damage = {70, 5}},                             -- Wrath
		[2708] = {heal = {30, 5}},                               -- Fanaticism (% zebranej Retribution)
		[2709] = {protect = {1, 0.2}},                           -- Penance (sekundy ochrony)
		[2710] = {duration = {10, 1}, share = {20, 2}},          -- Holy War (totem)
		[2711] = {max = {0, 2}, decay = {0, 5}},                 -- Conviction (pasyw)
		[2712] = {duration = {10, 0.5}, damage = {100, 10}},     -- Burning Saint
	},

	-- Aury za rezerwacje many (% maksymalnej many).
	reservations = {[2502] = 15, [2602] = 20, [2702] = 20},
	reserveSubIdBase = 40000, -- jak PROFESSION_SPELLS.subIdBase.reserve

	halo = {capPercent = 25, fadeMs = 8000},
	foresight = {max = 2, durationMs = 8000},
	retribution = {maxPercent = 40, decayDelayMs = 4000, decayPercentPerSecond = 10},
	timeWard = {installments = 4, intervalMs = 1000},
	loopMs = 500,           -- wspolna petla: slad dla Rewind, Clairvoyance, dusze, strefy...
	allyRange = 5,          -- "najbardziej ranny sojusznik" (Holy Light, Light Wings, Renewal)
	allyCastRange = 7,      -- czary "klik w postac" (jak zasieg celownika)
	blessingRange = 1,      -- Blessing dziala na rzucajacego i sojusznikow w tylu kratkach od niego
	blessingRuneEffect = 21, -- "Consecration" w RUNE_EFFECTS (lib/core/runeeffects.lua)
	mercyHaloRate = 1.5,    -- Mercy: nadmiar leczenia w Halo x1.5
	radianceMaxTargets = 5, -- Radiance: Halo najwyzej z 5 trafionych wrogow
	divineShield = {durationMs = 15000, threshold = 35},
	prophecy = {range = 3, bonusChargeAt = 5},
	holyFireSpend = 0.25,   -- Holy Fire zuzywa czwarta czesc Retribution
	martyrdom = {sacrificePercent = 15, range = 4},
	sacrificeRate = 1.5,    -- poswiecone zycie zasila Retribution x1.5
	lightWings = {durationMs = 8000, featherMs = 2000, subId = 12506},
	sacredNovaRange = 3,
	renewal = {durationMs = 12000, intervalMs = 2000},
	angelicGrace = {flashRange = 2, flashCooldownMs = 2000},
	soul = {durationMs = 4000, resurrectRange = 7, subId = 12510, lookType = 48},
	-- lookTypeEx 60239 = zolta choragiew (items.xml, client/custom-items.json), prosba usera 24.11.2026
	-- Healing Totem (do 24.11.2026 "Wellspring" - klucze w kodzie zostaly przy starej nazwie).
	-- zoneEffect / zoneEndingEffect: znaczniki kratek zasiegu, te same co strefa sztandarow (BANNERS.effects.zone).
	wellspring = {durationMs = 20000, intervalMs = 2000, range = 2, lookTypeEx = 60239,
		zoneEffect = 1453, zoneEndingEffect = 1452, zoneEndingMs = 4000, zoneColor = "#ffffff"},
	ascension = {splash = 50, splashRange = 2, runeEffect = 52}, -- 52 = "Seraph Halo" w RUNE_EFFECTS
	slowTime = {durationMs = 6000, range = 2, maxSeconds = 6, subId = 12604, lookTypeEx = 10577},
	stasis = {subId = 12605},
	temporalShiftCooldownMs = 30000,
	clairvoyance = {bonusChargeAt = {5, 10}},
	rewind = {seconds = 3, trailLength = 8, cooldownMs = 30000},
	timeStop = {radius = 2, subId = 12610},
	prescience = {slowPercent = 30, slowMs = 2000, subId = 12611},
	eyeOfEternity = {chargeEveryMs = 2000},
	crusade = {durationMs = 10000, range = 4, spendPercent = 2, speed = 15, subId = 12706},
	wrath = {range = 4, maxTargets = 6},
	fanaticism = {durationMs = 12000},
	penance = {sacrificePercentOfMax = 10, range = 3, sacrificeRate = 2},
	holyWar = {range = 5, burstPercent = 50, lookTypeEx = 28424},
	burningSaint = {sacrificePercent = 30, healRate = 200, range = 5, gainRate = 2},
	-- Priest i jego podklasy (vocations.xml): tylko oni zbieraja Retribution.
	vocations = {[9] = true, [34] = true, [35] = true, [36] = true},
}

local STATE_TABLES = {
	"halo",         -- [id stwora] = {amount, expires, creator}
	"foresight",    -- [id gracza] = {charges, expires}
	"retribution",  -- [id gracza] = {amount, last} - zanik liczony leniwie od "last"
	"delayed",      -- [id gracza] = {queue = {{perTick, left}}, event, pausedUntil}
	"blessing",     -- [id rzucajacego] = {bonus, targets = {[id] = true}}
	"blessedBy",    -- [id celu] = id rzucajacego
	"divineShield", -- [id celu] = {expires, heal, halo, creator}
	"wings",        -- [id gracza] = {expires, nextFeather, feather}
	"renewal",      -- [id rzucajacego] = {target, ticksLeft, heal, event}
	"flashCd",      -- [id sojusznika] = czas, od kiedy znow moze dostac blysk Angelic Grace
	"souls",        -- [id gracza] = {expires, killer}
	"ascension",    -- [id gracza] = {expires}
	"stasis",       -- [id gracza] = expires
	"trail",        -- [id gracza] = {{t, x, y, z, health, mana}, ...}
	"clairvoyance", -- [id gracza] = czas nastepnego ladunku
	"timeStop",     -- [id potwora] = {expires, owner, bonus}
	"eye",          -- [id gracza] = {expires, haste, nextCharge, nextHaste, start}
	"crusade",      -- [id rzucajacego] = {expires, draw, next}
	"vow",          -- [id gracza] = {expires, gained, heal}
	"penance",      -- [id gracza] = expires ochrony przed warunkami
	"saint",        -- [id gracza] = {expires}
	"loop",         -- {running, event}
}

PRIEST.state = type(previous) == "table" and previous.state or {}
for _, name in ipairs(STATE_TABLES) do
	PRIEST.state[name] = PRIEST.state[name] or {}
end

local function now()
	return os.mtime()
end

local function state()
	return PRIEST.state
end

local function tell(creature, text)
	if creature:isPlayer() then
		creature:sendTextMessage(MESSAGE_STATUS_SMALL, text)
	end
end
PRIEST.tell = tell

-- ------------------------------------------------------------------
-- Punkty i liczby
-- ------------------------------------------------------------------

-- Surowe punkty 0..10 (pasywy dzialaja od 1).
function PRIEST.rawPoints(player, spellId)
	if PROFESSION_SPELLS and PROFESSION_SPELLS.points then
		return PROFESSION_SPELLS.points(player, spellId)
	end
	if SPELL_TREE and SPELL_TREE.treesFor then
		local node = SPELL_TREE.findNode(SPELL_TREE.treesFor(player), spellId)
		if node then
			return SPELL_TREE.points(player, node)
		end
	end
	return 0
end

local function maxPoints()
	return SPELL_TREE and SPELL_TREE.maxPoints or 10
end

-- Punkty czaru aktywnego: zawsze >= 1 (bez punktu czar sie nie rzuci).
function PRIEST.points(player, spellId)
	return math.max(1, math.min(maxPoints(), PRIEST.rawPoints(player, spellId)))
end

function PRIEST.value(player, spellId, key)
	local pair = PRIEST.values[spellId][key]
	return pair[1] + pair[2] * PRIEST.points(player, spellId)
end

-- Wartosc pasywu przy surowych punktach (0 punktow = 0, pasyw nie dziala).
function PRIEST.passiveValue(player, spellId, key)
	local points = PRIEST.rawPoints(player, spellId)
	if points < 1 then
		return 0
	end
	local pair = PRIEST.values[spellId][key]
	return pair[1] + pair[2] * math.min(maxPoints(), points)
end

function PRIEST.isPriest(player)
	local vocation = player:getVocation()
	return vocation ~= nil and PRIEST.vocations[vocation:getId()] == true
end

-- ------------------------------------------------------------------
-- Druzyna, cele, koszty
-- ------------------------------------------------------------------

function PRIEST.distance(a, b)
	if a.z ~= b.z then
		return math.huge
	end
	return math.max(math.abs(a.x - b.x), math.abs(a.y - b.y))
end

-- Czy `other` to `player` albo czlonek jego druzyny.
function PRIEST.isAlly(player, other)
	if other:getId() == player:getId() then
		return true
	end
	local party = player:getParty()
	return party ~= nil and other:getParty() == party
end

function PRIEST.isSoul(creature)
	return creature ~= nil and state().souls[creature:getId()] ~= nil
end

-- Gracz i czlonkowie jego druzyny w zasiegu (to samo pietro, bez dusz).
function PRIEST.alliesAround(player, range)
	local result = {player}
	local party = player:getParty()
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
			if PRIEST.distance(origin, member:getPosition()) <= range and not PRIEST.isSoul(member) then
				result[#result + 1] = member
			end
		end
	end
	return result
end

-- Najbardziej ranny (najnizszy % zycia) sojusznik w zasiegu; gdy nikt nie jest ranny - sam gracz.
function PRIEST.mostInjured(player, range)
	local best, bestRatio = player, player:getHealth() / math.max(1, player:getMaxHealth())
	for _, ally in ipairs(PRIEST.alliesAround(player, range)) do
		local ratio = ally:getHealth() / math.max(1, ally:getMaxHealth())
		if ratio < bestRatio then
			best, bestRatio = ally, ratio
		end
	end
	return best
end

-- Sojusznik stojacy na kliknietej kratce (celownik GROUND_FX - "klik w postac").
function PRIEST.allyOnTile(player, position)
	local tile = Tile(position)
	local creatures = tile and tile:getCreatures() or {}
	for _, creature in ipairs(creatures) do
		if creature:isPlayer() and PRIEST.isAlly(player, creature) then
			return creature
		end
	end
	return nil
end

-- Czar na siebie albo sojusznika: celownik, klik w postac, callback(caster, target).
-- Zwraca to, co ma oddac onCastSpell (true = cooldown z spells.xml schodzi od razu).
-- allowSoul: tylko Resurrection celuje w dusze (inne czary jej nie widza).
function PRIEST.pickAlly(player, spellName, callback, allowSoul)
	if not GROUND_FX then
		callback(player, player)
		return true
	end
	GROUND_FX.requestAim(player, spellName, 1, function(caster, position)
		local target = PRIEST.allyOnTile(caster, position)
		if not target then
			caster:sendCancelMessage("Click yourself or a member of your party.")
			return
		end
		if PRIEST.isSoul(target) ~= (allowSoul == true) then
			caster:sendCancelMessage(allowSoul and "Click the soul of a fallen party member."
				or "Only Resurrection can reach a fallen soul.")
			return
		end
		callback(caster, target)
	end)
	return true
end

-- Mana placona recznie (czary z celownikiem maja mana="0" w spells.xml: koszt schodzi dopiero
-- po kliknieciu / na koniec ladowania, wiec anulowany celownik nic nie kosztuje).
function PRIEST.payMana(player, cost)
	if player:getMana() < cost then
		player:sendCancelMessage("You do not have enough mana.")
		player:getPosition():sendMagicEffect(CONST_ME_POFF)
		return false
	end
	player:addMana(-cost)
	player:addManaSpent(cost)
	return true
end

-- spellid czaru w silniku (10000 + id w drzewku; sztandary maja stare id).
function PRIEST.spellIdOf(treeId)
	if PROFESSION_SPELLS and PROFESSION_SPELLS.spellIdOf then
		return PROFESSION_SPELLS.spellIdOf(treeId)
	end
	return 10000 + treeId
end

-- Cooldown nakladany recznie (po kliknieciu), gdy spells.xml ma tylko krotki cooldown na spam.
-- Warunek CONDITION_SPELLCOOLDOWN z subId = spellid czaru - ten sam, ktory sprawdza silnik.
function PRIEST.cooldown(player, spellName, ms)
	local spell = Spell(spellName)
	if not spell then
		return
	end
	local condition = Condition(CONDITION_SPELLCOOLDOWN, CONDITIONID_DEFAULT)
	condition:setParameter(CONDITION_PARAM_SUBID, spell:id())
	condition:setParameter(CONDITION_PARAM_TICKS, ms)
	player:addCondition(condition)
end

-- Cel czaru "klik w postac" nadal w grze, w druzynie, na tym samym pietrze i w zasiegu.
function PRIEST.allyStillValid(caster, targetId)
	local target = Player(targetId)
	if not target or not PRIEST.isAlly(caster, target)
		or PRIEST.distance(caster:getPosition(), target:getPosition()) > PRIEST.allyCastRange then
		caster:sendCancelMessage("Your target is out of reach.")
		return nil
	end
	return target
end

-- Spowolnienie (paraliz z ujemna predkoscia) - wzor: banners.lua.
function PRIEST.slow(creature, percent, ms, subId)
	local delta = math.floor(creature:getBaseSpeed() * percent / 100)
	if delta <= 0 then
		return
	end
	local condition = Condition(CONDITION_PARALYZE)
	condition:setParameter(CONDITION_PARAM_SUBID, subId or 0)
	condition:setParameter(CONDITION_PARAM_TICKS, ms)
	condition:setParameter(CONDITION_PARAM_SPEED, -delta)
	creature:addCondition(condition)
end

-- Zdejmuje szkodliwe warunki zadane w walce (Penance; skrzydla - sam paraliz).
-- Wlasne spowolnienia Priesta (dusza, Stasis) maja subId, wiec zostaja.
function PRIEST.cleanse(creature, onlyParalyze)
	local kinds = onlyParalyze and {"CONDITION_PARALYZE"} or {"CONDITION_POISON", "CONDITION_FIRE",
		"CONDITION_ENERGY", "CONDITION_BLEEDING", "CONDITION_PARALYZE", "CONDITION_DRUNK", "CONDITION_DROWN",
		"CONDITION_FREEZING", "CONDITION_DAZZLED", "CONDITION_CURSED"}
	for _, name in ipairs(kinds) do
		local kind = rawget(_G, name)
		if kind then
			creature:removeCondition(kind)
		end
	end
end

-- Wrogowie w promieniu (wspolny pomocnik albo prosta wersja bez PROFESSION_SPELLS).
function PRIEST.enemiesAround(caster, position, radius)
	if PROFESSION_SPELLS and PROFESSION_SPELLS.enemiesAround then
		return PROFESSION_SPELLS.enemiesAround(caster, position, radius, radius, false)
	end
	local result = {}
	for _, creature in ipairs(Game.getSpectators(position, false, false, radius, radius, radius, radius) or {}) do
		if not creature:isPlayer() and not creature:getMaster() then
			result[#result + 1] = creature
		end
	end
	return result
end

function PRIEST.isEnemyMonster(caster, creature)
	if PROFESSION_SPELLS and PROFESSION_SPELLS.isEnemy then
		return PROFESSION_SPELLS.isEnemy(caster, creature, false)
	end
	return not creature:isPlayer() and not creature:getMaster()
end

function PRIEST.nearestEnemy(caster, position, radius)
	local best, bestDistance
	for _, enemy in ipairs(PRIEST.enemiesAround(caster, position, radius)) do
		local d = PRIEST.distance(position, enemy:getPosition())
		if not bestDistance or d < bestDistance then
			best, bestDistance = enemy, d
		end
	end
	return best
end

-- Jednorazowe swiete trafienie od gracza w jeden cel (min/max ujemne).
function PRIEST.strike(caster, target, minimum, maximum, effect)
	doTargetCombat(caster:getId(), target, COMBAT_HOLYDAMAGE, minimum, maximum, effect or CONST_ME_HOLYDAMAGE)
end

-- Swiete trafienie wszystkich wrogow w promieniu od pozycji; zwraca liczbe trafionych.
function PRIEST.strikeArea(caster, position, radius, minimum, maximum, effect)
	local enemies = PRIEST.enemiesAround(caster, position, radius)
	for _, enemy in ipairs(enemies) do
		PRIEST.strike(caster, enemy, minimum, maximum, effect)
	end
	return #enemies
end

-- Totem z celownikiem: klik w kratke -> ladowanie -> mana -> TOTEMS.place -> cooldown.
-- diameter - pierscien celownika w kratkach, data - dane totemu (liczby z punktow w chwili rzutu).
function PRIEST.placeTotem(player, key, spellName, cost, cooldownMs, castMs, diameter, data)
	if not TOTEMS or not GROUND_FX then
		return false
	end
	GROUND_FX.requestAim(player, spellName, diameter or 1, function(caster, position)
		CASTING.start(caster, {spell = spellName, time = castMs or 0}, Variant(position), function(c)
			if not PRIEST.payMana(c, cost) then
				return false
			end
			local totem, err = TOTEMS.place(c, key, position, data)
			if not totem then
				c:sendCancelMessage(err or "You cannot place it there.")
				c:addMana(cost)
				return false
			end
			PRIEST.cooldown(c, spellName, cooldownMs)
			return true
		end)
	end)
	return true
end

-- Czar "klik w postac" z mana i dlugim cooldownem placonymi dopiero po kliknieciu.
function PRIEST.castOnAlly(player, spellName, cost, cooldownMs, apply, allowSoul)
	return PRIEST.pickAlly(player, spellName, function(caster, target)
		if not PRIEST.payMana(caster, cost) then
			return
		end
		if apply(caster, target) == false then
			caster:addMana(cost)
			return
		end
		PRIEST.cooldown(caster, spellName, cooldownMs)
	end, allowSoul)
end

-- Kratka obok gracza, na ktora mozna przyciagnac potwora (Wrath).
function PRIEST.freeSpotNear(player, monster)
	local origin = player:getPosition()
	for dx = -1, 1 do
		for dy = -1, 1 do
			if dx ~= 0 or dy ~= 0 then
				local position = Position(origin.x + dx, origin.y + dy, origin.z)
				local tile = Tile(position)
				if tile and tile:getGround() and not tile:hasFlag(TILESTATE_BLOCKSOLID)
					and not tile:hasFlag(TILESTATE_PROTECTIONZONE) and not tile:getTopCreature()
					and origin:isSightClear(position) then
					return position
				end
			end
		end
	end
	return nil
end

-- Wrath: przyciaga do 6 wrogow z 4 kratek i rani ich (bossy - "pushable=0" - zostaja na miejscu).
function PRIEST.castWrath(player)
	local origin = player:getPosition()
	local enemies = PRIEST.enemiesAround(player, origin, PRIEST.wrath.range)
	table.sort(enemies, function(a, b)
		return PRIEST.distance(origin, a:getPosition()) < PRIEST.distance(origin, b:getPosition())
	end)
	local minimum, maximum = PRIEST.damage(player, 2707, "damage")
	local hit = 0
	for _, enemy in ipairs(enemies) do
		if hit >= PRIEST.wrath.maxTargets then
			break
		end
		if PRIEST.distance(origin, enemy:getPosition()) > 1 then
			local mType = enemy.getType and enemy:getType()
			local pushable = not mType or not mType.isPushable or mType:isPushable()
			local spot = pushable and PRIEST.freeSpotNear(player, enemy)
			if spot then
				enemy:getPosition():sendDistanceEffect(spot, CONST_ANI_SMALLHOLY)
				enemy:teleportTo(spot, true)
			end
		end
		PRIEST.strike(player, enemy, minimum, maximum, CONST_ME_HOLYAREA)
		hit = hit + 1
	end
	return hit
end

-- ------------------------------------------------------------------
-- Halo (Seraph)
-- ------------------------------------------------------------------

function PRIEST.ascended(creature)
	local entry = state().ascension[creature:getId()]
	if entry and entry.expires < now() then
		state().ascension[creature:getId()] = nil
		return false
	end
	return entry ~= nil
end

function PRIEST.haloCap(creature, capBonus)
	local percent = PRIEST.halo.capPercent + (capBonus or 0)
	if PRIEST.ascended(creature) then
		percent = percent * 2
	end
	return math.floor(creature:getMaxHealth() * percent / 100)
end

-- Blessing trzyma Halo poblogoslawionych bez wygasania.
local function blessed(creatureId)
	local casterId = state().blessedBy[creatureId]
	local entry = casterId and state().blessing[casterId]
	return entry ~= nil and entry.targets[creatureId] == true
end

function PRIEST.haloOf(creature)
	local id = creature:getId()
	local entry = state().halo[id]
	if not entry then
		return 0
	end
	if entry.expires < now() and not blessed(id) then
		state().halo[id] = nil
		return 0
	end
	return entry.amount
end

-- creatorId - kto dal Halo (blysk Angelic Grace przy pekniecu), capBonus - dodatkowe punkty %
-- limitu (Wellspring).
function PRIEST.addHalo(creature, amount, creatorId, capBonus)
	amount = math.floor(amount)
	if amount <= 0 then
		return 0
	end
	local current = PRIEST.haloOf(creature)
	local cap = math.max(PRIEST.haloCap(creature, capBonus), current)
	local total = math.min(cap, current + amount)
	local old = state().halo[creature:getId()]
	state().halo[creature:getId()] = {amount = total, expires = now() + PRIEST.halo.fadeMs,
		creator = creatorId or (old and old.creator)}
	local added = total - current
	if added > 0 then
		creature:getPosition():sendMagicEffect(CONST_ME_HOLYAREA)
		tell(creature, string.format("Halo: %d (+%d).", total, added))
	end
	return added
end

-- Angelic Grace: pekniecie Halo, ktore dal Seraph z tym pasywem, leczy sojusznikow obok.
local function angelicFlash(creatorId, creature)
	local creator = creatorId and Player(creatorId)
	if not creator then
		return
	end
	local percent = PRIEST.passiveValue(creator, 2509, "flash")
	if percent <= 0 then
		return
	end
	local center = creature:isPlayer() and creature or creator
	for _, ally in ipairs(PRIEST.alliesAround(center, PRIEST.angelicGrace.flashRange)) do
		local ready = state().flashCd[ally:getId()] or 0
		if ready <= now() then
			state().flashCd[ally:getId()] = now() + PRIEST.angelicGrace.flashCooldownMs
			PRIEST.heal(creator, ally, ally:getMaxHealth() * percent / 100, 0, {noSplash = true})
		end
	end
	creature:getPosition():sendMagicEffect(CONST_ME_HOLYAREA)
end

-- Zdejmuje obrazenia z Halo; zwraca, ile pochlonela.
function PRIEST.absorbHalo(creature, damage)
	local halo = PRIEST.haloOf(creature)
	if halo <= 0 or damage <= 0 then
		return 0
	end
	local absorbed = math.min(halo, damage)
	local left = halo - absorbed
	local id = creature:getId()
	local entry = state().halo[id]
	if left > 0 then
		entry.amount = left
		tell(creature, string.format("Your Halo absorbs %d damage (%d left).", absorbed, left))
	else
		state().halo[id] = nil
		tell(creature, "Your Halo breaks.")
		angelicFlash(entry.creator, creature)
	end
	creature:getPosition():sendMagicEffect(CONST_ME_HOLYDAMAGE)
	return absorbed
end

-- Obrazenia czaru: przedzial z broni i Intelligence (spell_damage.lua) razy % z punktow,
-- plus stala dokladka (np. czesc Retribution). Angelic Grace dorzuca % pod Halo.
-- Zwraca wartosci ujemne, jak SPELL_DAMAGE.values.
function PRIEST.damage(player, spellId, key, flat, extraPercent)
	local minimum, maximum = SPELL_DAMAGE.values(player, "intelligence", "holy")
	local percent = PRIEST.value(player, spellId, key or "damage")
	local multiplier = 100 + (extraPercent or 0)
	if PRIEST.haloOf(player) > 0 then
		multiplier = multiplier + PRIEST.passiveValue(player, 2509, "damage")
	end
	flat = math.floor(flat or 0)
	return math.floor(minimum * percent / 100 * multiplier / 100) - flat,
		math.floor(maximum * percent / 100 * multiplier / 100) - flat
end

function PRIEST.vowActive(creature)
	local entry = state().vow[creature:getId()]
	return entry ~= nil and entry.expires > now()
end

-- Leczenie z czarow Priesta: Blessing podbija ilosc, nadmiar ponad pelne zycie idzie w Halo
-- (haloRate - mnoznik nadmiaru: 1.5 Mercy, 0 = bez Halo). Seraphic Ascension rozlewa leczenie
-- na sojusznikow obok celu i razi najblizszego wroga. Zwraca {wyleczone, nadmiar}.
-- options: {noSplash = true, capBonus = n}.
function PRIEST.heal(caster, target, amount, haloRate, options)
	options = options or {}
	if PRIEST.isSoul(target) or PRIEST.vowActive(target) then
		return 0, 0
	end
	local base = amount
	amount = math.floor(amount * (100 + PRIEST.blessingBonus(target)) / 100)
	if amount <= 0 then
		return 0, 0
	end
	local missing = math.max(0, target:getMaxHealth() - target:getHealth())
	local healed = math.min(amount, missing)
	if healed > 0 then
		target:addHealth(healed)
	end
	local overflow = amount - healed
	if overflow > 0 and (haloRate == nil or haloRate > 0) then
		PRIEST.addHalo(target, overflow * (haloRate or 1), caster:getId(), options.capBonus)
	end
	target:getPosition():sendMagicEffect(CONST_ME_MAGIC_BLUE)

	if not options.noSplash and PRIEST.ascended(caster) then
		for _, ally in ipairs(PRIEST.alliesAround(target, PRIEST.ascension.splashRange)) do
			if ally:getId() ~= target:getId() then
				PRIEST.heal(caster, ally, base * PRIEST.ascension.splash / 100, haloRate, {noSplash = true})
			end
		end
		local enemy = PRIEST.nearestEnemy(caster, target:getPosition(), PRIEST.allyRange)
		if enemy then
			local minimum, maximum = PRIEST.damage(caster, 2512, "smite")
			PRIEST.strike(caster, enemy, minimum, maximum, CONST_ME_HOLYAREA)
		end
	end
	return healed, overflow
end

-- ------------------------------------------------------------------
-- Divine Shield, skrzydla, Renewal, Seraphic Ascension
-- ------------------------------------------------------------------

function PRIEST.placeDivineShield(caster, target)
	state().divineShield[target:getId()] = {
		expires = now() + PRIEST.divineShield.durationMs,
		heal = PRIEST.value(caster, 2505, "heal"),
		halo = PRIEST.value(caster, 2505, "halo"),
		creator = caster:getId(),
	}
	target:getPosition():sendMagicEffect(CONST_ME_HOLYAREA)
	tell(target, "A Divine Shield watches over you.")
end

function PRIEST.divineShieldOf(creature)
	local entry = state().divineShield[creature:getId()]
	if entry and entry.expires < now() then
		state().divineShield[creature:getId()] = nil
		return nil
	end
	return entry
end

-- Wolane z haka z obrazeniami, ktore zaraz zejda z zycia: spadek ponizej progu leczy.
local function checkDivineShield(creature, damage)
	local entry = PRIEST.divineShieldOf(creature)
	if not entry or damage <= 0 then
		return
	end
	local maxHealth = creature:getMaxHealth()
	if (creature:getHealth() - damage) * 100 >= maxHealth * PRIEST.divineShield.threshold then
		return
	end
	state().divineShield[creature:getId()] = nil
	creature:addHealth(math.floor(maxHealth * entry.heal / 100))
	PRIEST.addHalo(creature, maxHealth * entry.halo / 100, entry.creator)
	creature:getPosition():sendMagicEffect(CONST_ME_HOLYAREA)
	tell(creature, "Your Divine Shield breaks and heals you.")
end

function PRIEST.startWings(player)
	local duration = PRIEST.lightWings.durationMs
	state().wings[player:getId()] = {
		expires = now() + duration,
		nextFeather = now() + PRIEST.lightWings.featherMs,
		feather = PRIEST.value(player, 2506, "feather"),
	}
	local condition = Condition(CONDITION_HASTE)
	condition:setParameter(CONDITION_PARAM_SUBID, PRIEST.lightWings.subId)
	condition:setParameter(CONDITION_PARAM_TICKS, duration)
	condition:setParameter(CONDITION_PARAM_SPEED, math.floor(player:getBaseSpeed() * PRIEST.value(player, 2506, "speed") / 100))
	player:addCondition(condition)
	PRIEST.cleanse(player, true)
	player:getPosition():sendMagicEffect(CONST_ME_HOLYAREA)
	PRIEST.ensureLoop()
end

local function wingsTick(player, entry, t)
	if entry.expires < t then
		state().wings[player:getId()] = nil
		return
	end
	PRIEST.cleanse(player, true)
	if entry.nextFeather <= t then
		entry.nextFeather = entry.nextFeather + PRIEST.lightWings.featherMs
		local ally = PRIEST.mostInjured(player, PRIEST.allyRange)
		PRIEST.heal(player, ally, ally:getMaxHealth() * entry.feather / 100)
	end
end

local function renewalTick(casterId)
	local entry = state().renewal[casterId]
	if not entry then
		return
	end
	local caster = Player(casterId)
	local target = Player(entry.target)
	if not caster or not target or not PRIEST.isAlly(caster, target) then
		state().renewal[casterId] = nil
		return
	end
	if target:getHealth() >= target:getMaxHealth() then
		-- skok na najbardziej rannego sojusznika obok obecnego celu
		local nextTarget = PRIEST.mostInjured(target, PRIEST.allyRange)
		if nextTarget:getId() ~= target:getId() and PRIEST.isAlly(caster, nextTarget) then
			target:getPosition():sendDistanceEffect(nextTarget:getPosition(), CONST_ANI_SMALLHOLY)
			target = nextTarget
			entry.target = nextTarget:getId()
		end
	end
	PRIEST.heal(caster, target, target:getMaxHealth() * entry.heal / 100, 0, {noSplash = true})
	entry.ticksLeft = entry.ticksLeft - 1
	if entry.ticksLeft > 0 then
		entry.event = addEvent(renewalTick, PRIEST.renewal.intervalMs, casterId)
	else
		state().renewal[casterId] = nil
	end
end

function PRIEST.placeRenewal(caster, target)
	local old = state().renewal[caster:getId()]
	if old and old.event then
		stopEvent(old.event)
	end
	local entry = {target = target:getId(), heal = PRIEST.value(caster, 2508, "heal"),
		ticksLeft = math.floor(PRIEST.renewal.durationMs / PRIEST.renewal.intervalMs)}
	state().renewal[caster:getId()] = entry
	target:getPosition():sendMagicEffect(CONST_ME_MAGIC_GREEN)
	entry.event = addEvent(renewalTick, PRIEST.renewal.intervalMs, caster:getId())
end

function PRIEST.renewalOf(caster)
	return state().renewal[caster:getId()]
end

-- Seraphic Ascension nosi efekt runiczny, dopoki trwa (prosba usera 24.11.2026).
local function ascensionRuneEnd(playerId)
	if not RUNE_OVERRIDE then
		return
	end
	local player = Player(playerId)
	if not player then
		RUNE_OVERRIDE.forget(playerId)
	elseif not PRIEST.ascended(player) then
		-- rzucony ponownie przed koncem: efekt zdejmie zdarzenie nowszego rzutu
		RUNE_OVERRIDE.clear(player, "Seraphic Ascension")
	end
end

function PRIEST.startAscension(player)
	local durationMs = math.floor(PRIEST.value(player, 2512, "duration") * 1000)
	state().ascension[player:getId()] = {expires = now() + durationMs}
	if RUNE_OVERRIDE then
		RUNE_OVERRIDE.set(player, "Seraphic Ascension", PRIEST.ascension.runeEffect)
		addEvent(ascensionRuneEnd, durationMs + 100, player:getId())
	end
	PRIEST.cleanse(player, true)
	player:getPosition():sendMagicEffect(CONST_ME_HOLYAREA)
	tell(player, "Six wings of light lift you up.")
	PRIEST.ensureLoop()
end

-- ------------------------------------------------------------------
-- Dusza i wskrzeszenie (Resurrection) - wersja Lua decyzji usera (pkt 9 notatki)
-- ------------------------------------------------------------------

-- Dusza powstaje tylko wtedy, gdy ktos moze ja wskrzesic: Priest z punktem w Resurrection,
-- w tej samej druzynie, w zasiegu i sam nie jest dusza.
function PRIEST.soulRescuer(player)
	if not player:getParty() then
		return nil
	end
	for _, ally in ipairs(PRIEST.alliesAround(player, PRIEST.soul.resurrectRange)) do
		if ally:getId() ~= player:getId() and PRIEST.isPriest(ally) and PRIEST.rawPoints(ally, 2510) >= 1 then
			return ally
		end
	end
	return nil
end

local function becomeSoul(player, attacker)
	local id = player:getId()
	state().souls[id] = {expires = now() + PRIEST.soul.durationMs, killer = attacker and attacker:getId() or 0}
	PRIEST.cleanse(player)
	-- bez ruchu: paraliz na caly czas duszy; wyglad ducha
	PRIEST.slow(player, 100, PRIEST.soul.durationMs, PRIEST.soul.subId)
	local outfit = Condition(CONDITION_OUTFIT)
	outfit:setParameter(CONDITION_PARAM_SUBID, PRIEST.soul.subId)
	outfit:setParameter(CONDITION_PARAM_TICKS, PRIEST.soul.durationMs)
	outfit:setOutfit({lookType = PRIEST.soul.lookType})
	player:addCondition(outfit)
	player:getPosition():sendMagicEffect(CONST_ME_HOLYAREA)
	tell(player, "You fall... Your soul lingers for 4 seconds - a Priest can still raise you.")
	PRIEST.ensureLoop()
end

local function endSoulConditions(player)
	player:removeCondition(CONDITION_PARALYZE, CONDITIONID_COMBAT, PRIEST.soul.subId)
	player:removeCondition(CONDITION_OUTFIT, CONDITIONID_COMBAT, PRIEST.soul.subId)
end

-- Koniec 4 s bez wskrzeszenia: zwykla smierc. ORIGIN_NONE omija haki (nic tego ciosu nie
-- zatrzyma), zabojca jak w chwili smiertelnego ciosu - fragi i kara exp jak dotad.
function PRIEST.soulExpire(playerId)
	local entry = state().souls[playerId]
	state().souls[playerId] = nil
	local player = Player(playerId)
	if not player or not entry then
		return
	end
	endSoulConditions(player)
	local killer = (entry.killer ~= 0 and Creature(entry.killer)) and entry.killer or 0
	local lethal = -(player:getHealth() + player:getMaxHealth())
	-- znacznik dla PRIEST.onPrepareDeath: ten cios ma zabic, drugiej duszy z niego nie bedzie
	PRIEST.expiringSoul = playerId
	pcall(doTargetCombat, killer, player, COMBAT_UNDEFINEDDAMAGE, lethal, lethal, CONST_ME_NONE, ORIGIN_NONE, false, false, true)
	PRIEST.expiringSoul = nil
end

-- Dusza: smiertelny cios zostawia 1 hp, gdy w zasiegu jest Priest z Resurrection.
-- Wolane ze zdarzenia onPrepareDeath (scripts/creaturescripts/priest_spells.lua), czyli dopiero wtedy,
-- gdy cios po WSZYSTKICH hakach zycia naprawde zabija. Wczesniej prog sprawdzal hak zycia Priesta,
-- ktory dziala przed obronami samej ofiary (blok, unik, bariery, Phylactery, przerzut Templara):
-- gracz z Priestem obok zostawal dusza - i po 4 s ginal - od ciosu, ktory bez Priesta by nie wszedl
-- (audyt 26.11.2026, znalezisko 10-01). Zwrot false wstrzymuje smierc; zycie ustawiamy wprost.
function PRIEST.onPrepareDeath(player, killer)
	local id = player:getId()
	if PRIEST.expiringSoul == id or PRIEST.isSoul(player) or not PRIEST.soulRescuer(player) then
		return true
	end
	becomeSoul(player, killer)
	player:setHealth(1)
	return false
end

function PRIEST.resurrect(caster, target)
	if not state().souls[target:getId()] then
		return false
	end
	state().souls[target:getId()] = nil
	endSoulConditions(target)
	local percent = PRIEST.value(caster, 2510, "life")
	local life = math.floor(target:getMaxHealth() * percent / 100) - target:getHealth()
	if life > 0 then
		target:addHealth(life)
	end
	local mana = math.floor(target:getMaxMana() * percent / 100) - target:getMana()
	if mana > 0 then
		target:addMana(mana)
	end
	local minimum, maximum = PRIEST.damage(caster, 2510, "damage")
	PRIEST.strikeArea(caster, target:getPosition(), 1, minimum, maximum, CONST_ME_HOLYAREA)
	target:getPosition():sendMagicEffect(CONST_ME_HOLYAREA)
	tell(target, caster:getName() .. " raises you from death.")
	return true
end

-- ------------------------------------------------------------------
-- Foresight (Oracle), Stasis, Rewind, Time Stop, Eye of Eternity, cooldowny
-- ------------------------------------------------------------------

-- Maksimum ladunkow: 2, Clairvoyance +1 od 5 i +1 od 10 punktow.
function PRIEST.foresightMax(player)
	local points = PRIEST.rawPoints(player, 2608)
	local bonus = 0
	for _, at in ipairs(PRIEST.clairvoyance.bonusChargeAt) do
		if points >= at then
			bonus = bonus + 1
		end
	end
	return PRIEST.foresight.max + bonus
end

function PRIEST.foresightOf(player)
	local entry = state().foresight[player:getId()]
	if not entry then
		return 0
	end
	if entry.expires < now() then
		state().foresight[player:getId()] = nil
		return 0
	end
	return entry.charges
end

function PRIEST.addForesight(player, count, durationMs)
	local charges = math.min(PRIEST.foresightMax(player), PRIEST.foresightOf(player) + (count or 1))
	state().foresight[player:getId()] = {charges = charges, expires = now() + (durationMs or PRIEST.foresight.durationMs)}
	player:getPosition():sendMagicEffect(CONST_ME_MAGIC_BLUE)
	tell(player, string.format("Foresight: %d.", charges))
	return charges
end

-- Zuzywa ladunek (all = wszystkie); zwraca liczbe zuzytych.
function PRIEST.consumeForesight(player, all)
	local charges = PRIEST.foresightOf(player)
	if charges <= 0 then
		return 0
	end
	if charges == 1 or all then
		state().foresight[player:getId()] = nil
		return charges
	end
	state().foresight[player:getId()].charges = charges - 1
	return 1
end

-- Prescience: chybienie dzieki Foresight leczy i spowalnia atakujacego.
local function prescience(player, attacker)
	local percent = PRIEST.passiveValue(player, 2611, "recover")
	if percent <= 0 then
		return
	end
	player:addHealth(math.floor(player:getMaxHealth() * percent / 100))
	player:addMana(math.floor(player:getMaxMana() * percent / 100))
	if attacker and attacker.getBaseSpeed then
		PRIEST.slow(attacker, PRIEST.prescience.slowPercent, PRIEST.prescience.slowMs, PRIEST.prescience.subId)
	end
end

function PRIEST.inStasis(creature)
	local expires = state().stasis[creature:getId()]
	if expires and expires < now() then
		state().stasis[creature:getId()] = nil
		return false
	end
	return expires ~= nil
end

function PRIEST.placeStasis(caster, target)
	local ms = math.floor(PRIEST.value(caster, 2605, "duration") * 1000)
	state().stasis[target:getId()] = now() + ms
	PRIEST.slow(target, 100, ms, PRIEST.stasis.subId)
	-- raty Time Ward czekaja na koniec stazy
	local delayed = state().delayed[target:getId()]
	if delayed then
		delayed.pausedUntil = now() + ms
	end
	target:getPosition():sendMagicEffect(CONST_ME_MAGIC_BLUE)
	tell(target, "Time stands still around you.")
end

-- Slad dla Rewind: co loopMs pozycja, zycie i mana kazdego gracza (ostatnie trailLength wpisow).
local function recordTrail(player, t)
	local trail = state().trail[player:getId()] or {}
	local position = player:getPosition()
	trail[#trail + 1] = {t = t, x = position.x, y = position.y, z = position.z,
		health = player:getHealth(), mana = player:getMana()}
	while #trail > PRIEST.rewind.trailLength do
		table.remove(trail, 1)
	end
	state().trail[player:getId()] = trail
end
PRIEST.recordTrail = recordTrail

-- Wpis sladu sprzed `seconds` (najstarszy, jesli slad krotszy).
function PRIEST.trailAt(player, seconds)
	local trail = state().trail[player:getId()]
	if not trail or #trail == 0 then
		return nil
	end
	local wanted = now() - seconds * 1000
	local best = trail[1]
	for _, point in ipairs(trail) do
		if point.t <= wanted then
			best = point
		end
	end
	return best
end

-- Czy mozna przeniesc gracza na pozycje (to samo pietro, podloga, bez przeszkod i innych stworow).
local function canStand(player, position)
	local origin = player:getPosition()
	if position.z ~= origin.z or PRIEST.distance(origin, position) > 10 then
		return false
	end
	local tile = Tile(position)
	if not tile or not tile:getGround() or tile:hasFlag(TILESTATE_BLOCKSOLID) then
		return false
	end
	-- Gracz zablokowany walka nie wejdzie do strefy ochronnej pieszo - Rewind i koniec Eye of
	-- Eternity tez go tam nie przeniosa (audyt 26.11.2026, znalezisko 10-03).
	if tile:hasFlag(TILESTATE_PROTECTIONZONE) and player.isPzLocked and player:isPzLocked() then
		return false
	end
	local top = tile:getTopCreature()
	return not top or top:getId() == player:getId()
end
PRIEST.canStand = canStand

function PRIEST.clearDelayed(player)
	local entry = state().delayed[player:getId()]
	if entry and entry.event then
		stopEvent(entry.event)
	end
	state().delayed[player:getId()] = nil
end

-- Powrot do stanu sprzed chwili: pozycja (gdy sie da), odzysk procentu straconego zycia i many,
-- kasuje raty Time Ward.
function PRIEST.rewindTo(player, point, percent)
	if not point then
		return false
	end
	local position = Position(point.x, point.y, point.z)
	if canStand(player, position) then
		player:getPosition():sendMagicEffect(CONST_ME_MAGIC_BLUE)
		player:teleportTo(position)
	end
	local lostHealth = point.health - player:getHealth()
	if lostHealth > 0 then
		player:addHealth(math.floor(lostHealth * percent / 100))
	end
	local lostMana = point.mana - player:getMana()
	if lostMana > 0 then
		player:addMana(math.floor(lostMana * percent / 100))
	end
	PRIEST.clearDelayed(player)
	player:getPosition():sendMagicEffect(CONST_ME_MAGIC_BLUE)
	return true
end

-- Czy potwor stoi w zatrzymanym czasie (Time Stop) - i premia do obrazen od Priesta.
function PRIEST.timeStopOf(creature)
	local entry = state().timeStop[creature:getId()]
	if entry and entry.expires < now() then
		state().timeStop[creature:getId()] = nil
		if creature.setIdle then
			creature:setIdle(false)
		end
		return nil
	end
	return entry
end

function PRIEST.stopTime(caster, position)
	local ms = math.floor(PRIEST.value(caster, 2610, "duration") * 1000)
	local bonus = PRIEST.value(caster, 2610, "bonus")
	local radius = PRIEST.timeStop.radius
	for _, creature in ipairs(Game.getSpectators(position, false, false, radius, radius, radius, radius) or {}) do
		if creature:isPlayer() then
			-- gracz stojacy w strefie ochronnej jest poza zasiegiem (audyt 26.11.2026, znalezisko 10-03)
			local tile = creature:getTile()
			local sheltered = tile ~= nil and tile:hasFlag(TILESTATE_PROTECTIONZONE)
			if not sheltered and not PRIEST.isAlly(caster, creature) then
				PRIEST.slow(creature, 80, ms, PRIEST.timeStop.subId) -- PvP: tylko spowolnienie (decyzja usera)
			end
		elseif PRIEST.isEnemyMonster(caster, creature) then
			state().timeStop[creature:getId()] = {expires = now() + ms, owner = caster:getId(), bonus = bonus}
			PRIEST.slow(creature, 100, ms, PRIEST.timeStop.subId)
			if creature.setIdle then
				creature:setIdle(true)
			end
			creature:getPosition():sendMagicEffect(CONST_ME_MAGIC_BLUE)
		end
	end
	PRIEST.ensureLoop()
end

-- Spellidy czarow drzewek wokacji gracza (ich cooldowny moze skrocic Oracle).
local function cooldownIds(player)
	local ids = {}
	for _, tree in ipairs(SPELL_TREE and SPELL_TREE.treesFor and SPELL_TREE.treesFor(player) or {}) do
		for _, node in ipairs(tree.nodes or {}) do
			ids[#ids + 1] = PRIEST.spellIdOf(node.id)
		end
	end
	return ids
end

-- Przelicza pozostaly czas cooldownu (fn(ms) -> nowe ms): warunek zdejmowany i nakladany od nowa,
-- zeby klient dostal nowy czas na pasku.
local function reshapeCooldowns(player, fn, withGroups)
	local kinds = {{CONDITION_SPELLCOOLDOWN, cooldownIds(player)}}
	if withGroups then
		kinds[2] = {CONDITION_SPELLGROUPCOOLDOWN, {1, 2, 3, 4}}
	end
	for _, pair in ipairs(kinds) do
		local kind, ids = pair[1], pair[2]
		for _, subId in ipairs(ids) do
			local condition = player:getCondition(kind, CONDITIONID_DEFAULT, subId)
			if condition then
				local left = math.floor(fn(condition:getTicks()) + 0.5)
				player:removeCondition(kind, CONDITIONID_DEFAULT, subId)
				if left > 50 then
					local fresh = Condition(kind, CONDITIONID_DEFAULT)
					fresh:setParameter(CONDITION_PARAM_SUBID, subId)
					fresh:setParameter(CONDITION_PARAM_TICKS, left)
					player:addCondition(fresh)
				end
			end
		end
	end
end

-- Temporal Shift: pozostale cooldowny krotsze o ulamek (0..1).
function PRIEST.cutCooldowns(player, fraction)
	reshapeCooldowns(player, function(ms) return ms * (1 - fraction) end, true)
end

-- Eye of Eternity: pozostale cooldowny krotsze o stala liczbe ms.
function PRIEST.cutCooldownsBy(player, ms)
	reshapeCooldowns(player, function(left) return left - ms end, false)
end

function PRIEST.openEye(player)
	local position = player:getPosition()
	state().eye[player:getId()] = {
		expires = now() + math.floor(PRIEST.value(player, 2612, "duration") * 1000),
		haste = PRIEST.value(player, 2612, "haste"),
		nextCharge = now(),
		nextHaste = now() + 1000,
		start = {x = position.x, y = position.y, z = position.z, health = player:getHealth(), mana = player:getMana()},
	}
	position:sendMagicEffect(CONST_ME_MAGIC_BLUE)
	tell(player, "The Eye of Eternity opens.")
	PRIEST.ensureLoop()
end

local function eyeTick(player, entry, t)
	if entry.expires <= t then
		state().eye[player:getId()] = nil
		local start = entry.start
		local position = Position(start.x, start.y, start.z)
		if canStand(player, position) then
			player:teleportTo(position)
		end
		if player:getHealth() < start.health then
			player:addHealth(start.health - player:getHealth())
		end
		if player:getMana() < start.mana then
			player:addMana(start.mana - player:getMana())
		end
		player:getPosition():sendMagicEffect(CONST_ME_MAGIC_BLUE)
		tell(player, "The Eye of Eternity closes and returns you to where it opened.")
		return
	end
	if entry.nextCharge <= t then
		entry.nextCharge = entry.nextCharge + PRIEST.eyeOfEternity.chargeEveryMs
		PRIEST.addForesight(player, 1)
	end
	if entry.nextHaste <= t then
		-- cooldowny o haste% szybciej: co sekunde dodatkowe haste% sekundy
		entry.nextHaste = entry.nextHaste + 1000
		PRIEST.cutCooldownsBy(player, math.floor(entry.haste * 10))
	end
end

-- ------------------------------------------------------------------
-- Retribution (Zealot): licznik, Conviction, Fanaticism, Burning Saint, Crusade, Penance, Holy War
-- ------------------------------------------------------------------

function PRIEST.saintActive(creature)
	local entry = state().saint[creature:getId()]
	-- ">=": wybuch na koncu (addEvent dokladnie w chwili wygasniecia) liczy sie jeszcze w swietosci
	return entry ~= nil and entry.expires >= now()
end

-- Maksimum bez Burning Saint (od niego liczy sie zanik i wybuch dzwonu).
function PRIEST.retributionBaseMax(player)
	local percent = PRIEST.retribution.maxPercent + PRIEST.passiveValue(player, 2711, "max")
	return math.floor(player:getMaxHealth() * percent / 100)
end

function PRIEST.retributionMax(player)
	if PRIEST.saintActive(player) then
		return math.huge
	end
	return PRIEST.retributionBaseMax(player)
end

-- Zanik liczony leniwie: po decayDelayMs bez przyrostu licznik traci decayPercentPerSecond maksimum
-- na sekunde (Conviction - wolniej). Slub (Fanaticism) i Burning Saint wstrzymuja zanik.
function PRIEST.retributionOf(player)
	local entry = state().retribution[player:getId()]
	if not entry then
		return 0
	end
	local amount = entry.amount
	if not PRIEST.vowActive(player) and not PRIEST.saintActive(player) then
		local idle = now() - entry.last - PRIEST.retribution.decayDelayMs
		if idle > 0 then
			local slower = 1 - PRIEST.passiveValue(player, 2711, "decay") / 100
			amount = amount - PRIEST.retributionBaseMax(player) * PRIEST.retribution.decayPercentPerSecond / 100
				* slower * idle / 1000
		end
	end
	amount = math.floor(math.max(0, math.min(PRIEST.retributionMax(player), amount)))
	if amount <= 0 then
		state().retribution[player:getId()] = nil
	end
	return amount
end

local function setRetribution(player, amount)
	amount = math.floor(math.max(0, math.min(PRIEST.retributionMax(player), amount)))
	if amount > 0 then
		state().retribution[player:getId()] = {amount = amount, last = now()}
	else
		state().retribution[player:getId()] = nil
	end
	return amount
end

function PRIEST.addRetribution(player, amount)
	if amount <= 0 then
		return PRIEST.retributionOf(player)
	end
	local vow = state().vow[player:getId()]
	if vow and vow.expires > now() then
		amount = amount * 2
		vow.gained = vow.gained + amount
	end
	if PRIEST.saintActive(player) then
		amount = amount * PRIEST.burningSaint.gainRate
	end
	local before = PRIEST.retributionOf(player)
	local after = setRetribution(player, before + amount)
	if before < after and after >= PRIEST.retributionMax(player) then
		PRIEST.holyWarToll(player)
	end
	return after
end

-- Zabiera czesc licznika (fraction 0..1); zwraca zuzyta ilosc.
function PRIEST.spendRetribution(player, fraction)
	local current = PRIEST.retributionOf(player)
	local spent = math.floor(current * (fraction or 1))
	if spent > 0 then
		local entry = state().retribution[player:getId()]
		local left = current - spent
		if left > 0 then
			-- Wydawanie nie odswieza zwloki zaniku. Zanik do tej chwili jest juz w `left`,
			-- wiec zegar zaniku przesuwamy tak, zeby nie odjac go drugi raz.
			local last = math.max(entry.last, now() - PRIEST.retribution.decayDelayMs)
			state().retribution[player:getId()] = {amount = left, last = last}
		else
			state().retribution[player:getId()] = nil
		end
	end
	return spent
end

function PRIEST.tellRetribution(player)
	local maximum = PRIEST.retributionMax(player)
	tell(player, string.format("Retribution: %d%s.", PRIEST.retributionOf(player),
		maximum == math.huge and "" or (" / " .. maximum)))
end

-- Poswiecenie zycia (Zealot): zdejmuje zycie (nigdy nie zabija) i dopisuje je do Retribution
-- razy `rate`. ofMax = procent maksymalnego zycia zamiast obecnego. Zwraca poswiecona ilosc.
function PRIEST.sacrifice(player, percent, rate, ofMax)
	local base = ofMax and player:getMaxHealth() or player:getHealth()
	local amount = math.floor(base * percent / 100)
	amount = math.min(amount, player:getHealth() - 1)
	if amount <= 0 then
		return 0
	end
	player:addHealth(-amount)
	player:getPosition():sendMagicEffect(CONST_ME_DRAWBLOOD)
	if PRIEST.isPriest(player) then
		PRIEST.addRetribution(player, amount * (rate or PRIEST.sacrificeRate))
	end
	return amount
end

local function fulfilVow(playerId)
	local vow = state().vow[playerId]
	state().vow[playerId] = nil
	local player = Player(playerId)
	if not player or not vow then
		return
	end
	local retribution = state().retribution[playerId]
	if retribution then
		retribution.last = now() -- zanik startuje od konca slubu
	end
	local heal = math.floor(vow.gained * vow.heal / 100)
	if heal > 0 then
		player:addHealth(heal)
	end
	player:getPosition():sendMagicEffect(CONST_ME_MAGIC_BLUE)
	tell(player, string.format("Your vow is fulfilled: you heal %d.", heal))
end

function PRIEST.swearVow(player)
	local id = player:getId()
	state().vow[id] = {expires = now() + PRIEST.fanaticism.durationMs, gained = 0, heal = PRIEST.value(player, 2708, "heal")}
	local retribution = state().retribution[id]
	if retribution then
		retribution.amount = PRIEST.retributionOf(player)
		retribution.last = now()
	end
	player:getPosition():sendMagicEffect(CONST_ME_HOLYAREA)
	tell(player, "You swear a vow: nothing heals you, your Retribution burns twice as bright.")
	addEvent(fulfilVow, PRIEST.fanaticism.durationMs, id)
end

local function saintErupts(playerId)
	local player = Player(playerId)
	if not player then
		state().saint[playerId] = nil
		return
	end
	-- licznik wypuszczamy jeszcze w swietosci (bez zaniku za jej czas), dopiero potem ja zdejmujemy
	local stored = PRIEST.spendRetribution(player, 1)
	state().saint[playerId] = nil
	local flat = math.floor(stored * PRIEST.value(player, 2712, "damage") / 100)
	if flat > 0 then
		PRIEST.strikeArea(player, player:getPosition(), 3, -flat, -flat, CONST_ME_HOLYAREA)
	end
	player:getPosition():sendMagicEffect(CONST_ME_HOLYAREA)
	tell(player, string.format("Your sainthood erupts: %d holy fire.", flat))
end

function PRIEST.startSaint(player)
	local id = player:getId()
	local ms = math.floor(PRIEST.value(player, 2712, "duration") * 1000)
	local retribution = state().retribution[id]
	if retribution then
		retribution.amount = PRIEST.retributionOf(player)
		retribution.last = now()
	end
	state().saint[id] = {expires = now() + ms}
	player:getPosition():sendMagicEffect(CONST_ME_HOLYAREA)
	tell(player, "You burn as a saint.")
	addEvent(saintErupts, ms, id)
end

-- Crusade: co sekunde (petla) sojusznicy z celem ciagna swiety ogien z licznika Zealota.
local function crusadeTick(player, entry, t)
	if entry.expires < t then
		state().crusade[player:getId()] = nil
		return
	end
	if (entry.next or 0) > t then
		return
	end
	entry.next = t + 1000
	for _, ally in ipairs(PRIEST.alliesAround(player, PRIEST.crusade.range)) do
		local target = ally:getTarget()
		if target and PRIEST.isEnemyMonster(player, target)
			and PRIEST.distance(ally:getPosition(), target:getPosition()) <= 7 then
			local current = PRIEST.retributionOf(player)
			if current <= 0 then
				return
			end
			local damage = math.floor(current * entry.draw / 100)
			PRIEST.spendRetribution(player, PRIEST.crusade.spendPercent / 100)
			if damage > 0 then
				PRIEST.strike(player, target, -damage, -damage, CONST_ME_HOLYDAMAGE)
			end
		end
	end
end

function PRIEST.startCrusade(player)
	state().crusade[player:getId()] = {expires = now() + PRIEST.crusade.durationMs, draw = PRIEST.value(player, 2706, "draw")}
	for _, ally in ipairs(PRIEST.alliesAround(player, PRIEST.crusade.range)) do
		local condition = Condition(CONDITION_HASTE)
		condition:setParameter(CONDITION_PARAM_SUBID, PRIEST.crusade.subId)
		condition:setParameter(CONDITION_PARAM_TICKS, PRIEST.crusade.durationMs)
		condition:setParameter(CONDITION_PARAM_SPEED, math.floor(ally:getBaseSpeed() * PRIEST.crusade.speed / 100))
		ally:addCondition(condition)
		ally:getPosition():sendMagicEffect(CONST_ME_HOLYAREA)
	end
	PRIEST.ensureLoop()
end

-- Penance: 10% maksymalnego zycia -> oczyszczenie druzyny i ochrona przed warunkami.
function PRIEST.castPenance(player)
	local given = PRIEST.sacrifice(player, PRIEST.penance.sacrificePercentOfMax, PRIEST.penance.sacrificeRate, true)
	if given <= 0 then
		return false
	end
	local ms = math.floor(PRIEST.value(player, 2709, "protect") * 1000)
	for _, ally in ipairs(PRIEST.alliesAround(player, PRIEST.penance.range)) do
		PRIEST.cleanse(ally)
		state().penance[ally:getId()] = now() + ms
		ally:getPosition():sendMagicEffect(CONST_ME_MAGIC_GREEN)
	end
	PRIEST.ensureLoop()
	return true
end

-- Holy War: totem-dzwon wlasciciela (TOTEMS, rodzaj priest_holy_war).
function PRIEST.holyWarBell(player)
	if not TOTEMS or not TOTEMS.list then
		return nil
	end
	return TOTEMS.list(player, "priest_holy_war")[1]
end

-- Pelny licznik przy stojacym dzwonie: dzwon bije, wybuch wokol wlasciciela i druzyny przy dzwonie.
function PRIEST.holyWarToll(player)
	local entry = PRIEST.holyWarBell(player)
	local bell = entry and TOTEMS.creature(entry)
	if not bell or PRIEST.saintActive(player) then
		return
	end
	local burst = math.floor(PRIEST.retributionBaseMax(player) * PRIEST.holyWar.burstPercent / 100)
	PRIEST.spendRetribution(player, 1)
	local bellPosition = bell:getPosition()
	bellPosition:sendMagicEffect(CONST_ME_SOUND_YELLOW)
	for _, ally in ipairs(PRIEST.alliesAround(player, 30)) do
		if ally:getId() == player:getId() or PRIEST.distance(bellPosition, ally:getPosition()) <= PRIEST.holyWar.range then
			PRIEST.strikeArea(player, ally:getPosition(), 1, -burst, -burst, CONST_ME_HOLYAREA)
		end
	end
	tell(player, "The war bell tolls!")
end

-- Obrazenia sojusznika przy dzwonie zasilaja Retribution wlasciciela dzwonu.
local function holyWarFeed(victim, damage)
	if damage <= 0 or not TOTEMS or not TOTEMS.byOwner then
		return
	end
	for ownerId, entries in pairs(TOTEMS.byOwner) do
		for _, entry in ipairs(entries) do
			if entry.kind == "priest_holy_war" and not entry.removed and ownerId ~= victim:getId() then
				local owner = Player(ownerId)
				local bell = TOTEMS.creature(entry)
				if owner and bell and PRIEST.isAlly(owner, victim)
					and PRIEST.distance(bell:getPosition(), victim:getPosition()) <= PRIEST.holyWar.range then
					PRIEST.addRetribution(owner, damage * (entry.data.share or 0) / 100)
				end
			end
		end
	end
end

-- ------------------------------------------------------------------
-- Odroczone obrazenia (Time Ward)
-- ------------------------------------------------------------------

local function delayedTick(playerId)
	local entry = state().delayed[playerId]
	if not entry then
		return
	end
	local player = Player(playerId)
	if not player then
		state().delayed[playerId] = nil
		return
	end
	if entry.pausedUntil and entry.pausedUntil > now() then
		entry.event = addEvent(delayedTick, entry.pausedUntil - now(), playerId)
		return
	end
	local total = 0
	local queue = {}
	for _, part in ipairs(entry.queue) do
		local hit = math.min(part.perTick, part.left)
		total = total + hit
		part.left = part.left - hit
		if part.left > 0 then
			queue[#queue + 1] = part
		end
	end
	entry.queue = queue
	if total > 0 and player:getHealth() > 0 and not PRIEST.isSoul(player) then
		-- addHealth idzie bez onHealthChange (origin NONE), wiec rata nie odracza sie drugi raz.
		player:addHealth(-total)
		player:getPosition():sendMagicEffect(CONST_ME_HITAREA)
	end
	if #queue > 0 then
		entry.event = addEvent(delayedTick, PRIEST.timeWard.intervalMs, playerId)
	else
		state().delayed[playerId] = nil
	end
end

function PRIEST.delayDamage(player, amount)
	amount = math.floor(amount)
	if amount <= 0 then
		return
	end
	local id = player:getId()
	local entry = state().delayed[id]
	local part = {perTick = math.ceil(amount / PRIEST.timeWard.installments), left = amount}
	if entry then
		entry.queue[#entry.queue + 1] = part
		return
	end
	state().delayed[id] = {queue = {part}}
	state().delayed[id].event = addEvent(delayedTick, PRIEST.timeWard.intervalMs, id)
end

function PRIEST.delayedOf(player)
	local entry = state().delayed[player:getId()]
	local total = 0
	for _, part in ipairs(entry and entry.queue or {}) do
		total = total + part.left
	end
	return total
end

-- ------------------------------------------------------------------
-- Aury: rezerwacja many i Blessing (aura obszarowa wokol rzucajacego)
-- ------------------------------------------------------------------

function PRIEST.reserveSubId(spellId)
	return PRIEST.reserveSubIdBase + spellId
end

-- Rezerwacja = warunek, ktory zmniejsza maksymalna mane o procent (ticks -1: nie zapisuje sie
-- w bazie, wiec po wylogowaniu i smierci nie zostaje). Wspolna wersja: PROFESSION_SPELLS.reserveMana.
function PRIEST.reserve(player, spellId)
	local percent = PRIEST.reservations[spellId]
	if PROFESSION_SPELLS and PROFESSION_SPELLS.reserveMana then
		return PROFESSION_SPELLS.reserveMana(player, spellId, percent)
	end
	local condition = Condition(CONDITION_ATTRIBUTES, CONDITIONID_DEFAULT)
	condition:setParameter(CONDITION_PARAM_SUBID, PRIEST.reserveSubId(spellId))
	condition:setParameter(CONDITION_PARAM_TICKS, -1)
	condition:setParameter(CONDITION_PARAM_STAT_MAXMANAPOINTSPERCENT, 100 - percent)
	player:addCondition(condition)
end

function PRIEST.unreserve(player, spellId)
	player:removeCondition(CONDITION_ATTRIBUTES, CONDITIONID_DEFAULT, PRIEST.reserveSubId(spellId))
end

function PRIEST.auraActive(player, name)
	return AURAS ~= nil and AURAS.isActive(player, name)
end

function PRIEST.blessingBonus(target)
	local casterId = state().blessedBy[target:getId()]
	local entry = casterId and state().blessing[casterId]
	if entry and entry.targets[target:getId()] then
		return entry.bonus
	end
	return 0
end

-- Zdejmuje blogoslawienstwo z jednej postaci. Halo, ktore do tej pory nie gaslo, dostaje pelny czas
-- zaniku od tej chwili - inaczej zniknelyby od razu po wyjsciu z zasiegu.
local function unblessOne(casterId, targetId)
	local s = state()
	local entry = s.blessing[casterId]
	if entry then
		entry.targets[targetId] = nil
	end
	if s.blessedBy[targetId] == casterId then
		s.blessedBy[targetId] = nil
		local halo = s.halo[targetId]
		if halo and halo.expires < now() + PRIEST.halo.fadeMs then
			halo.expires = now() + PRIEST.halo.fadeMs
		end
	end
end

local function unbless(casterId)
	local entry = state().blessing[casterId]
	if entry then
		local ids = {}
		for targetId in pairs(entry.targets) do
			ids[#ids + 1] = targetId
		end
		for _, targetId in ipairs(ids) do
			unblessOne(casterId, targetId)
		end
		state().blessing[casterId] = nil
	end
	return entry
end

-- Wlaczenie aury Blessing (od 24.11.2026 aura obszarowa zamiast jednego celu - prosba usera):
-- dziala na rzucajacego i sojusznikow z druzyny w PRIEST.blessingRange kratkach od niego.
function PRIEST.blessingStart(caster)
	PRIEST.reserve(caster, 2502)
	state().blessing[caster:getId()] = {bonus = PRIEST.value(caster, 2502, "healing"), targets = {}}
end

-- Przebieg aury: kto stoi w zasiegu, jest poblogoslawiony; kto odszedl, przestaje. Postac, ktora
-- blogoslawi juz inny Seraph, zostaje przy tamtym (jedno Blessing na postac).
function PRIEST.blessingTick(caster)
	local casterId = caster:getId()
	local entry = state().blessing[casterId]
	if not entry then
		return false
	end
	entry.bonus = PRIEST.value(caster, 2502, "healing")
	local inside = {}
	for _, ally in ipairs(PRIEST.alliesAround(caster, PRIEST.blessingRange)) do
		local allyId = ally:getId()
		local other = state().blessedBy[allyId]
		if other and other ~= casterId and not (state().blessing[other] and state().blessing[other].targets[allyId]) then
			other = nil -- wpis po Seraphie, ktorego aura juz zgasla
		end
		if not other or other == casterId then
			inside[allyId] = true
			if not entry.targets[allyId] then
				entry.targets[allyId] = true
				state().blessedBy[allyId] = casterId
				if allyId ~= casterId then
					ally:getPosition():sendMagicEffect(CONST_ME_HOLYAREA)
				end
			end
		end
	end
	local gone = {}
	for targetId in pairs(entry.targets) do
		if not inside[targetId] then
			gone[#gone + 1] = targetId
		end
	end
	for _, targetId in ipairs(gone) do
		unblessOne(casterId, targetId)
	end
	return true
end

function PRIEST.blessingStop(caster)
	PRIEST.unreserve(caster, 2502)
	unbless(caster:getId())
end

-- ------------------------------------------------------------------
-- Wspolna petla (co loopMs): slad, Clairvoyance, dusze, skrzydla, Eye, Crusade, Penance, Time Stop
-- ------------------------------------------------------------------

-- Obieg jednego gracza. Wolany pod pcall osobno dla kazdego: blad przy jednym graczu przerywal
-- wczesniej caly przebieg, w tym wygaszanie dusz pozostalych - a dusza nie przyjmuje obrazen
-- (audyt 26.11.2026, znalezisko 10-05).
local function playerTick(player, t, s)
	local id = player:getId()
	if not s.souls[id] then
		recordTrail(player, t)
	end
	-- Clairvoyance: ladunek co X s (od 1 punktu)
	local interval = PRIEST.passiveValue(player, 2608, "interval")
	if interval > 0 then
		local nextAt = s.clairvoyance[id]
		if not nextAt then
			s.clairvoyance[id] = t + math.floor(interval * 1000)
		elseif nextAt <= t then
			s.clairvoyance[id] = t + math.floor(interval * 1000)
			if PRIEST.foresightOf(player) < PRIEST.foresightMax(player) then
				PRIEST.addForesight(player, 1)
			end
		end
	else
		s.clairvoyance[id] = nil
	end
	local soul = s.souls[id]
	if soul and soul.expires <= t then
		PRIEST.soulExpire(id)
	end
	local wings = s.wings[id]
	if wings then
		wingsTick(player, wings, t)
	end
	if PRIEST.ascended(player) then
		PRIEST.cleanse(player, true)
	end
	local eye = s.eye[id]
	if eye then
		eyeTick(player, eye, t)
	end
	local crusade = s.crusade[id]
	if crusade then
		crusadeTick(player, crusade, t)
	end
	local protected = s.penance[id]
	if protected then
		if protected <= t then
			s.penance[id] = nil
		else
			PRIEST.cleanse(player)
		end
	end
end

function PRIEST.loopTick()
	local t = now()
	local s = state()
	for _, player in ipairs(Game.getPlayers() or {}) do
		local ok, err = pcall(playerTick, player, t, s)
		if not ok then
			print("[PRIEST] loop, player " .. tostring(player:getName()) .. ": " .. tostring(err))
		end
	end
	-- Time Stop: silnik budzi potwory przy ruchu graczy, wiec "bezczynnosc" odnawiamy co przebieg
	for creatureId, entry in pairs(s.timeStop) do
		local creature = Creature(creatureId)
		if not creature then
			s.timeStop[creatureId] = nil
		elseif entry.expires <= t then
			s.timeStop[creatureId] = nil
			if creature.setIdle then
				creature:setIdle(false)
			end
		elseif creature.setIdle then
			creature:setIdle(true)
		end
	end
end

local function loop()
	if not PRIEST then
		return
	end
	local ok, err = pcall(PRIEST.loopTick)
	if not ok then
		print("[PRIEST] loop: " .. tostring(err))
	end
	PRIEST.state.loop.event = addEvent(loop, PRIEST.loopMs)
end

-- Petla startuje leniwie (logowanie, rzucenie czaru) i jest jedna nawet po /reload (stan przezywa,
-- a stara petla wola PRIEST.loopTick z nowego pliku).
function PRIEST.ensureLoop()
	if state().loop.running then
		return
	end
	state().loop.running = true
	state().loop.event = addEvent(loop, PRIEST.loopMs)
end

-- ------------------------------------------------------------------
-- Hak obrazen i leczenia (onHealthChange, data/scripts/creaturescripts/priest_spells.lua)
-- ------------------------------------------------------------------

-- Dzieli nowa sume obrazen miedzy primary i secondary w proporcji, w jakiej przyszly.
local function split(primary, secondary, total)
	local before = primary + secondary
	if before <= 0 or total <= 0 then
		return 0, 0
	end
	local newPrimary = math.floor(total * primary / before)
	return newPrimary, total - newPrimary
end

function PRIEST.onHealthChange(creature, attacker, primary, primaryType, secondary, secondaryType, origin)
	local player = creature:isPlayer() and creature or nil

	if primaryType == COMBAT_HEALING then
		-- Dusza i slub Fanaticism: nic nie leczy.
		if player and (PRIEST.isSoul(player) or PRIEST.vowActive(player)) then
			return 0, primaryType, 0, secondaryType
		end
		-- Blessing: wiecej leczenia z kazdego zrodla, nadmiar ponad pelne zycie w Halo.
		local bonus = PRIEST.blessingBonus(creature)
		if bonus > 0 and primary > 0 then
			primary = math.floor(primary * (100 + bonus) / 100)
			local missing = math.max(0, creature:getMaxHealth() - creature:getHealth())
			if primary > missing then
				PRIEST.addHalo(creature, primary - missing, state().blessedBy[creature:getId()])
			end
		end
		return primary, primaryType, secondary, secondaryType
	end

	local total = primary + secondary
	if total <= 0 then
		return primary, primaryType, secondary, secondaryType
	end
	local hit = origin ~= ORIGIN_CONDITION -- tyki trucizny, ognia itp. to nie "trafienia"

	-- 0. Dusza i Stasis: nic nie rani; Penance: tyki warunkow nie wchodza w czasie ochrony.
	if player and (PRIEST.isSoul(player) or PRIEST.inStasis(player)) then
		return 0, primaryType, 0, secondaryType
	end
	if player and not hit and (state().penance[player:getId()] or 0) > now() then
		return 0, primaryType, 0, secondaryType
	end

	-- 1. Foresight: trafienie chybia (Prescience leczy i spowalnia atakujacego).
	if player and hit and PRIEST.consumeForesight(player) > 0 then
		player:getPosition():sendMagicEffect(TEXT_EFFECTS and TEXT_EFFECTS.dodge or CONST_ME_POFF)
		tell(player, string.format("Foresight! (%d left)", PRIEST.foresightOf(player)))
		prescience(player, attacker)
		return 0, primaryType, 0, secondaryType
	end

	-- 2. Time Ward: czesc trafienia spada w ratach.
	if player and hit and PRIEST.auraActive(player, "Time Ward") then
		local delayed = math.floor(total * PRIEST.value(player, 2602, "delayed") / 100)
		if delayed > 0 then
			PRIEST.delayDamage(player, delayed)
			total = total - delayed
		end
	end

	-- 3. Halo pochlania reszte.
	total = total - PRIEST.absorbHalo(creature, total)

	-- 4. Fervor: czesc obrazen idzie w Retribution zamiast w zycie; 5. reszta tez zasila licznik.
	if player and PRIEST.isPriest(player) then
		local converted = 0
		if PRIEST.auraActive(player, "Fervor") then
			converted = math.floor(total * PRIEST.value(player, 2702, "converted") / 100)
			total = total - converted
		end
		PRIEST.addRetribution(player, total + converted)
	end
	-- Holy War: obrazenia sojusznikow przy dzwonie zasilaja licznik wlasciciela dzwonu.
	if player then
		holyWarFeed(player, total)
	end

	-- 6. Divine Shield: spadek ponizej progu leczy przed trafieniem.
	checkDivineShield(creature, total)

	-- 7. Dusza: ratunek przed smiertelnym ciosem jest w PRIEST.onPrepareDeath - po obronach ofiary.

	local newPrimary, newSecondary = split(primary, secondary, total)
	return newPrimary, primaryType, newSecondary, secondaryType
end

-- Time Stop: obrazenia Priesta w zatrzymane potwory sa wieksze (hak PROFESSION_SPELLS).
function PRIEST.onDealDamage(player, target, primary, primaryType, secondary, secondaryType, origin, source)
	local entry = PRIEST.timeStopOf(target)
	if entry then
		local multiplier = (100 + entry.bonus) / 100
		primary = math.floor(primary * multiplier)
		secondary = math.floor(secondary * multiplier)
	end
	return primary, primaryType, secondary, secondaryType
end

-- Pasywy licza sie na biezaco z punktow (Clairvoyance, Conviction, Prescience, Angelic Grace);
-- tu tylko start petli i porzadek po zdjeciu punktu.
function PRIEST.refresh(player)
	PRIEST.ensureLoop()
	if PRIEST.rawPoints(player, 2608) < 1 then
		state().clairvoyance[player:getId()] = nil
	end
end

-- Wylogowanie / zalogowanie / smierc: zapomina stan gracza (id gracza jest staly miedzy sesjami).
function PRIEST.forget(playerId)
	local s = state()
	for _, name in ipairs({"halo", "foresight", "retribution", "divineShield", "wings", "flashCd", "souls",
		"ascension", "stasis", "trail", "clairvoyance", "eye", "crusade", "vow", "penance", "saint"}) do
		s[name][playerId] = nil
	end
	local delayed = s.delayed[playerId]
	if delayed and delayed.event then
		stopEvent(delayed.event)
	end
	s.delayed[playerId] = nil
	local renewal = s.renewal[playerId]
	if renewal and renewal.event then
		stopEvent(renewal.event)
	end
	s.renewal[playerId] = nil
	unbless(playerId)
	s.blessedBy[playerId] = nil
end

-- ------------------------------------------------------------------
-- Totemy Priesta (lib/core/totems.lua): Wellspring, klepsydra Slow Time, dzwon Holy War
-- ------------------------------------------------------------------

-- Znaczniki zasiegu Healing Totem (prosba usera 24.11.2026: "efekt zasiegu jak przy sztandarze"). Kratki
-- w PRIEST.wellspring.range od totemu, z podloga, widoczne od totemu i poza strefa ochronna. Wysylane
-- przy postawieniu i co tick (nowi widzowie, pulsowanie), w ostatnich sekundach znacznik gasnacy.
local function shiftedTiles(positions)
	-- znacznik 3x3 jest zakotwiczony w prawym dolnym rogu (tak samo jak w banners.lua)
	local list = {}
	for index, position in ipairs(positions) do
		list[index] = Position(position.x + 1, position.y + 1, position.z)
	end
	return list
end

function PRIEST.totemZone(totem, entry)
	if not GROUND_FX or not GROUND_FX.replace then
		return
	end
	local config = PRIEST.wellspring
	local center = totem:getPosition()
	local data = entry.data
	if not data.zoneTiles then
		data.zoneOwner = GROUND_FX.newOwner(1)
		data.zoneTiles = {}
		for dy = -config.range, config.range do
			for dx = -config.range, config.range do
				local position = Position(center.x + dx, center.y + dy, center.z)
				local tile = Tile(position)
				if tile and tile:getGround() and not tile:hasFlag(TILESTATE_PROTECTIONZONE)
						and (dx == 0 and dy == 0 or center:isSightClear(position)) then
					data.zoneTiles[#data.zoneTiles + 1] = position
				end
			end
		end
	end
	local ending = entry.expires - now() <= config.zoneEndingMs
	GROUND_FX.replace(GROUND_FX.viewers(center), data.zoneOwner, ending and config.zoneEndingEffect or config.zoneEffect,
		shiftedTiles(data.zoneTiles), {color = config.zoneColor, deep = true, loop = not ending, offsetX = -1, offsetY = -1})
end

function PRIEST.totemZoneClear(totem, entry)
	local data = entry.data
	if GROUND_FX and GROUND_FX.clear and data.zoneTiles then
		GROUND_FX.clear(GROUND_FX.viewers(totem:getPosition()), data.zoneOwner, shiftedTiles(data.zoneTiles))
		data.zoneTiles = nil
	end
end

PRIEST.totems = {
	priest_wellspring = {
		name = "Healing Totem",
		onPlace = function(totem, owner, entry)
			PRIEST.totemZone(totem, entry)
		end,
		onRemove = function(totem, owner, entry)
			PRIEST.totemZoneClear(totem, entry)
		end,
		outfit = {lookTypeEx = PRIEST.wellspring.lookTypeEx},
		durationMs = PRIEST.wellspring.durationMs,
		intervalMs = PRIEST.wellspring.intervalMs,
		group = "priest_wellspring",
		onTick = function(totem, owner, entry)
			if not owner then
				return
			end
			local position = totem:getPosition()
			for _, ally in ipairs(PRIEST.alliesAround(owner, 30)) do
				if PRIEST.distance(position, ally:getPosition()) <= PRIEST.wellspring.range then
					PRIEST.heal(owner, ally, ally:getMaxHealth() * entry.data.heal / 100, 1,
						{noSplash = true, capBonus = entry.data.cap})
				end
			end
			position:sendMagicEffect(CONST_ME_LOSEENERGY)
			PRIEST.totemZone(totem, entry)
		end,
	},
	priest_hourglass = {
		name = "Hourglass",
		outfit = {lookTypeEx = PRIEST.slowTime.lookTypeEx},
		durationMs = PRIEST.slowTime.durationMs,
		intervalMs = 1000,
		group = "priest_hourglass",
		onTick = function(totem, owner, entry)
			if not owner then
				return
			end
			entry.data.seconds = entry.data.seconds or {}
			for _, enemy in ipairs(PRIEST.enemiesAround(owner, totem:getPosition(), PRIEST.slowTime.range)) do
				PRIEST.slow(enemy, entry.data.slow, 1500, PRIEST.slowTime.subId)
				local id = enemy:getId()
				entry.data.seconds[id] = math.min(PRIEST.slowTime.maxSeconds, (entry.data.seconds[id] or 0) + 1)
			end
			totem:getPosition():sendMagicEffect(CONST_ME_MAGIC_BLUE)
		end,
		onRemove = function(totem, owner, entry, reason)
			if not owner then
				return
			end
			-- piasek sie skonczyl: kazdy wrog przy klepsydrze dostaje za kazda sekunde przy niej
			local minimum, maximum = PRIEST.damage(owner, 2604, "damage")
			for _, enemy in ipairs(PRIEST.enemiesAround(owner, totem:getPosition(), PRIEST.slowTime.range)) do
				local seconds = (entry.data.seconds or {})[enemy:getId()] or 0
				if seconds > 0 then
					PRIEST.strike(owner, enemy, minimum * seconds, maximum * seconds, CONST_ME_PURPLEENERGY)
				end
			end
			totem:getPosition():sendMagicEffect(CONST_ME_PURPLEENERGY)
		end,
	},
	priest_holy_war = {
		name = "War Bell",
		outfit = {lookTypeEx = PRIEST.holyWar.lookTypeEx},
		durationMs = function(owner)
			return math.floor(PRIEST.value(owner, 2710, "duration") * 1000)
		end,
		intervalMs = 2000,
		group = "priest_holy_war",
		onTick = function(totem, owner, entry)
			totem:getPosition():sendMagicEffect(CONST_ME_SOUND_YELLOW)
		end,
	},
}

if TOTEMS and TOTEMS.define then
	for key, kind in pairs(PRIEST.totems) do
		TOTEMS.define(key, kind)
	end
end

if PROFESSION_SPELLS and PROFESSION_SPELLS.register then
	PROFESSION_SPELLS.register({
		key = "priest",
		vocations = PRIEST.vocations,
		refresh = PRIEST.refresh,
		onDealDamage = PRIEST.onDealDamage,
		forget = PRIEST.forget,
	})
end
