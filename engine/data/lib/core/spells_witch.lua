-- Czary Witch (notes/28-czary-witch.md): 36 czarow trzech podklas, jeden modul profesji
-- (PROFESSION_SPELLS.register, notes/28-czary-profesji.md "Kontrakt wdrazania czarow").
--
--   Necromancer: zwloki (rejestr w pamieci, kupki kosci), armia krotko zyjacych slug, wybuch zwlok,
--                aura Bone Armor placona zwlokami, totem Desecrate (nagrobek z pelzaczami).
--   Occultist:   hexy z Doom (+1 na sekunde, +5% efektu za Doom), Decay (chaos w czasie, rosnacy),
--                aura Dark Shroud za rezerwacje 15% many.
--   Lich:        dusze z zabitych (wydawane na czary), Frost i zamrozenie, Phylactery, aura
--                Deathly Chill wiazaca 2 dusze.
--
-- Skrypty czarow (data/spells/scripts/witch/*.lua) wolaja tylko WITCH.cast(player, id, variant):
-- sposob rzucania (na siebie, w cel, celownikiem) i koszty sa w WITCH.casts, dzialanie w
-- WITCH.actions[id]. Pasywy dzialaja w hakach i w refresh. Chaos = obrazenia death silnika.
-- Stan zyje w pamieci procesu (jak AURAS): po smierci, wylogowaniu i restarcie przepada.
-- Uproszczenia wzgledem rozpiski: tabela "Stan wdrozenia" w notes/28-czary-witch.md.
--
-- Na hosta: lua5.4 tests/witch_spells.lua. Silnik: LuaJIT (Lua 5.1).

-- /reload global wykonuje ten plik ponownie - stan graczy musi przezyc podmiane tabeli.
local previous = rawget(_G, "WITCH")

WITCH = {
	key = "witch",
	-- Witch i jej podklasy (vocations.xml): Necromancer 25, Occultist 26, Lich 27.
	vocations = {[6] = true, [25] = true, [26] = true, [27] = true},
	branchOfVocation = {[25] = "necromancer", [26] = "occultist", [27] = "lich"},

	-- Czary aktywne (wpis w data/spells/blocks/witch.xml, spellid = 10000 + id). Nazwy = SPELL_TREE.trees[6].
	spells = {
		[1601] = "Raise Skeleton", [1602] = "Bone Armor", [1603] = "Corpse Explosion", [1604] = "Raise Zombie",
		[1605] = "Bone Spear", [1607] = "Skeletal Mage", [1608] = "Bone Prison", [1609] = "Army of the Dead",
		[1610] = "Desecrate", [1612] = "Lord of the Dead",
		[1701] = "Chaos Bolt", [1702] = "Dark Shroud", [1703] = "Hex", [1704] = "Vulnerability",
		[1706] = "Dark Totem", [1707] = "Void Sphere", [1709] = "Bond of Agony", [1710] = "Malediction",
		[1712] = "Void Gaze",
		[1801] = "Frost Bolt", [1802] = "Soul Ward", [1803] = "Chilling Touch", [1804] = "Wailing Soul",
		[1806] = "Frozen Soul", [1807] = "Death Coil", [1808] = "Deathly Chill", [1809] = "Soul Harvest",
		[1810] = "Glacial Tomb", [1812] = "Eternal Lich",
	},
	-- Pasywy: bez wpisu w spells.xml, dzialaja od 1 punktu.
	passives = {
		[1606] = "Restless Dead", [1611] = "Charnel House",
		[1705] = "Abyssal Mantle", [1708] = "Profane Bloom", [1711] = "Black Grimoire",
		[1805] = "Phylactery", [1811] = "Permafrost",
	},

	-- Skalowanie z punktow: wartosc = base + perPoint * punkty (pary {base, perPoint} z rozpiski).
	-- Procenty obrazen = % obrazen broni (rozdzka + Intelligence, spell_damage.lua).
	values = {
		[1601] = {hit = {30, 3}},                               -- Raise Skeleton: cios szkieletu
		[1602] = {layer = {5, 0.5}},                            -- Bone Armor: warstwa, % maks. zycia
		[1603] = {damage = {80, 5}, life = {4, 0.5}},           -- Corpse Explosion: bron + % zycia zmarlego
		[1604] = {life = {20, 2}, hit = {60, 6}},               -- Raise Zombie: % zycia potwora, cios
		[1605] = {damage = {100, 5}},                           -- Bone Spear
		[1606] = {damage = {0, 3}, rise = {0, 10}},             -- Restless Dead: +% obrazen slug, szansa
		[1607] = {bolt = {40, 4}},                              -- Skeletal Mage: pocisk
		[1608] = {duration = {2, 0.2}},                         -- Bone Prison: s
		[1609] = {count = {4.5, 0.55}, hit = {30, 3}},          -- Army of the Dead: szkielety (w dol), cios
		[1610] = {burst = {50, 5}},                             -- Desecrate: wybuch pelzacza
		[1611] = {life = {0, 5}, duration = {0, 0.3}},          -- Charnel House: +% zycia slug, +s
		[1612] = {duration = {10, 1}, damage = {10, 1}},        -- Lord of the Dead: s, +% obrazen slug
		[1701] = {damage = {100, 5}, decay = {40, 4}},          -- Chaos Bolt: obrazenia, Decay % trafienia
		[1702] = {frailty = {6, 0.5}},                          -- Dark Shroud: % mniej obrazen od atakujacego
		[1703] = {rot = {30, 3}},                               -- Hex: Decay % obrazen broni
		[1704] = {resist = {5, 0.5}},                           -- Vulnerability: % wiecej obrazen
		[1705] = {regen = {0, 0.1}, dot = {0, 3}},              -- Abyssal Mantle: % zycia/s, % mniej z DoT
		[1706] = {damage = {30, 3}},                            -- Dark Totem: obrazenia ataku totemu (lib/core/dark_totem.lua)
		[1707] = {damage = {100, 10}},                          -- Void Sphere: jedno trafienie 3x3
		[1708] = {doom = {0, 10}},                              -- Profane Bloom: % Doom, ktory przeskakuje
		[1709] = {share = {20, 2}},                             -- Bond of Agony: % dzielonych obrazen
		[1710] = {damage = {40, 4}},                            -- Malediction (dawna Void Sphere): na sekunde
		[1711] = {duration = {0, 0.4}, doomSpeed = {0, 5}},     -- Black Grimoire: +s hexow, +% szybkosci Doom
		[1712] = {damage = {50, 5}},                            -- Void Gaze: obrazenia pocisku kuli (lib/core/void_orb.lua)
		[1801] = {damage = {100, 5}},                           -- Frost Bolt
		[1802] = {cap = {10, 1}},                               -- Soul Ward: limit trafienia, % maks. zycia
		[1803] = {damage = {80, 5}, shatter = {150, 15}},       -- Chilling Touch
		[1804] = {damage = {105, 5}, perSoul = {20, 2}},        -- Wailing Soul
		[1805] = {life = {10, 1}, recharge = {200, -10}},       -- Phylactery: % zycia, odnowienie w s
		[1806] = {heal = {4, 0.4}},                             -- Frozen Soul: % maks. zycia za dusze
		[1807] = {damage = {115, 5}, perFrost = {20, 2}},       -- Death Coil
		[1808] = {reduction = {4, 0.5}},                        -- Deathly Chill: % mniej od wrogow z Frost
		[1809] = {damage = {60, 6}},                            -- Soul Harvest
		[1810] = {damage = {100, 10}, shatter = {120, 12}},     -- Glacial Tomb
		[1811] = {cold = {0, 3}, freeze = {0, 0.1}},            -- Permafrost: +% zimna, +s zamrozenia
		[1812] = {duration = {10, 1}, damage = {20, 2}},        -- Eternal Lich: s, +% zimna i smierci
	},

	-- Jak sie rzuca (zgodne z data/spells/blocks/witch.xml):
	--   mode = "self" (bez celu), "target" (cel z needtarget), "aim" (celownik GROUND_FX, mana i
	--   cooldown placone recznie po kliknieciu - w spells.xml mana="0"), cast = czas rzucania w ms.
	--   mana/cooldown przy "self"/"target" sa w spells.xml - tu tylko do testu zgodnosci.
	casts = {
		[1601] = {mode = "self", mana = 15, cooldown = 1000, cast = 600},
		[1602] = {mode = "self", mana = 0, cooldown = 2000},
		[1603] = {mode = "aim", mana = 20, cooldown = 2000, cast = 500, aim = 3},
		[1604] = {mode = "self", mana = 30, cooldown = 6000, cast = 800},
		[1605] = {mode = "self", mana = 18, cooldown = 3000, cast = 400},
		[1607] = {mode = "self", mana = 30, cooldown = 3000, cast = 800},
		[1608] = {mode = "target", mana = 30, cooldown = 15000, cast = 500, range = 6},
		[1609] = {mode = "self", mana = 60, cooldown = 45000, cast = 1000},
		[1610] = {mode = "aim", mana = 50, cooldown = 16000, cast = 800, aim = 1},
		[1612] = {mode = "self", mana = 90, cooldown = 120000},
		[1701] = {mode = "target", mana = 10, cooldown = 1000, cast = 500, range = 7},
		[1702] = {mode = "self", mana = 0, cooldown = 2000},
		[1703] = {mode = "aim", mana = 15, cooldown = 3000, cast = 500, aim = 3},
		[1704] = {mode = "aim", mana = 20, cooldown = 4000, cast = 500, aim = 3},
		[1706] = {mode = "aim", mana = 25, cooldown = 10000, aim = 1},
		[1707] = {mode = "aim", mana = 30, cooldown = 6000, cast = 500, aim = 3},
		[1709] = {mode = "self", mana = 35, cooldown = 15000, cast = 500},
		[1710] = {mode = "aim", mana = 40, cooldown = 10000, cast = 800, aim = 3},
		[1712] = {mode = "self", mana = 0, cooldown = 2000},
		[1801] = {mode = "target", mana = 10, cooldown = 1000, cast = 500, range = 7},
		[1802] = {mode = "self", mana = 15, cooldown = 18000},
		[1803] = {mode = "target", mana = 15, cooldown = 3000, range = 1},
		[1804] = {mode = "target", mana = 20, cooldown = 3000, cast = 600, range = 7},
		[1806] = {mode = "self", mana = 20, cooldown = 12000},
		[1807] = {mode = "target", mana = 30, cooldown = 5000, cast = 600, range = 7},
		[1808] = {mode = "self", mana = 0, cooldown = 2000},
		[1809] = {mode = "self", mana = 35, cooldown = 12000, cast = 500},
		[1810] = {mode = "aim", mana = 60, cooldown = 18000, cast = 1000, aim = 5},
		[1812] = {mode = "self", mana = 90, cooldown = 120000},
	},

	-- Zwloki: wpis w pamieci po smierci potwora (pozycja, wyglad, maks. zycie). Kupka kosci = wpis
	-- bez potwora (bones = true): da sie ja wysadzic (sama czesc z broni) i podniesc jako szkielet,
	-- ale nie jako zombie. Przedmiotu zwlok z lootem czary nie ruszaja.
	corpse = {lifeMs = 30000, recordRange = 7, useRange = 4, max = 300},

	-- Slugi: potwory z data/scripts/monsters/witch_minions.lua, akcje co tickMs (cios = % obrazen
	-- broni wlasciciela). Limit typu (bez slug "extra") i twardy limit wszystkich na gracza.
	army = {hardLimit = 15, tickMs = 500, searchRange = 6, leash = 9, skeletonLimit = 4},
	minionKinds = {
		-- monster = typ z witch_minions.lua; nazwa typu = nazwa nad sluga (rename po stworzeniu nie
		-- dochodzi do widzow, ktorzy juz go znaja). "Skeleton Warrior" jest zwyklym potworem Tibii.
		skeleton = {monster = "Risen Skeleton", lifePercent = 20, durationMs = 12000,
			attackMs = 1500, range = 1, combat = "physical"},
		mage = {monster = "Skeletal Mage", lifePercent = 15, durationMs = 15000,
			attackMs = 1500, range = 6, combat = "death"},
		zombie = {monster = "Risen Zombie", lifePercent = 30, durationMs = 15000,
			attackMs = 2000, range = 1, combat = "physical"},
		crawler = {monster = "Grave Crawler", lifePercent = 5, durationMs = 8000,
			seekMs = 4000, range = 5, combat = "physical"},
	},
	restlessRiseMs = 6000,
	zombieLifeCap = 150,          -- % maks. zycia gracza
	explosionLifeCap = 300,       -- czesc z zycia zmarlego: najwyzej % obrazen broni
	boneArmor = {maxLayers = 3, lordMaxLayers = 6},
	armyRange = 5, lordRange = 6, desecrateBurstRange = 1,

	-- Hexy (Occultist). Frailty z Dark Shroud nie zajmuje miejsca na hex.
	hex = {durationMs = 8000, doomMax = 10, doomPercent = 5, bossFactor = 0.5, rotIntervalMs = 1000},
	-- Decay: pula chaosu w `ticks` tikach co intervalMs, kazdy tik o `growth` wiekszy od poprzedniego.
	decay = {ticks = 6, intervalMs = 1000, growth = 0.25, subId = 11701},
	-- Efekty z Tibia.dat na srodku sfery (wybor usera 24.11.2026; podglad: /effect <id>):
	-- effectStart - pojawienie sie (1. puls), effectLoop - trwanie (kolejne pulsy), effectEnd - znikniecie.
	-- Od 25.11.2026 ta sfera to Malediction (1710) - zamiana na prosbe usera, nazwa pola zostala.
	voidSphere = {pulses = 4, intervalMs = 1000, pullRange = 2, coreRange = 1, doom = 3,
		effectStart = 834, effectLoop = 840, effectEnd = 841},
	-- Void Sphere (1707): jeden wybuch 3x3; efekt z Tibia.dat na srodku (wybor usera; podglad: /effect 3090).
	-- Sprite 3090 ma 5x5 kratek i jest rysowany od prawego dolnego rogu: jego srodek lezy 2 kratki
	-- w lewo i w gore od kratki efektu, dlatego efekt idzie na kratke przesunieta o effectAnchor.
	voidBlast = {range = 1, effect = 3090, effectAnchor = 2},
	bond = {range = 5, durationMs = 6000},
	mantleRange = 6,

	-- Frost (Lich): ladunki na wrogu, spowolnienie, zamrozenie (CONDITION_ROOT + blokada obrazen w haku).
	frost = {max = 5, slowPercent = 6, decayMs = 4000, freezeMs = 1500, immuneMs = 4000,
		bossFreezeMs = 500, bossImmuneMs = 10000, slowSubId = 21801, rootSubId = 31801},
	souls = {max = 10, eternalMax = 15, windowMs = 5000, range = 7, boss = 3, bonus = 2, reserved = 2},
	soulWard = {durationMs = 15000, maxSouls = 3},
	phylactery = {souls = 3, freezeRange = 2},
	harvest = {range = 2, maxSouls = 3, windowMs = 8000},
	eternal = {waveMs = 2000, waveRange = 1},
	chill = {range = 2},
	tomb = {range = 2},
	bonePrison = {subId = 11608, bossFactor = 0.5},

	-- Rezerwacja many Dark Shroud (PROFESSION_SPELLS.reserveMana, subId 40000 + id).
	darkShroudReserve = 15,
	pruneMs = 30000,

	effects = {
		bones = CONST_ME_BLOCKHIT, raise = CONST_ME_MORTAREA, corpse = CONST_ME_EXPLOSIONAREA,
		layer = CONST_ME_BLOCKHIT, hex = CONST_ME_PURPLEENERGY, decay = CONST_ME_SOUND_PURPLE,
		frost = CONST_ME_ICEATTACK, freeze = CONST_ME_ICETORNADO, shatter = CONST_ME_GIANTICE,
		soul = CONST_ME_MAGIC_BLUE, void = CONST_ME_PURPLEENERGY, prison = CONST_ME_GROUNDSHAKER,
	},
}

WITCH.state = type(previous) == "table" and previous.state or {
	corpses = {},     -- { {pos, look, maxHealth, bones, name, expires}, ... } dla wszystkich graczy
	minions = {},     -- [id gracza] = { {cid, kind, percent, expires, next, extra, noRise, pos}, ... }
	minionLoop = {},  -- [id gracza] = true, gdy petla slug chodzi
	layers = {},      -- [id gracza] = {pozostale pochloniecie warstwy, ...} (Bone Armor)
	hexes = {},       -- [id stwora] = { {kind, owner, applied, expires, bonus, speed}, ... }
	decay = {},       -- [id stwora] = {owner, start, ticks, expires}
	frost = {},       -- [id stwora] = {stacks, last, frozenUntil, immuneUntil}
	bonds = {},       -- [id stwora] = {owner, group, expires}
	rot = {},         -- [id stwora] = ostatni rozklad z Hex
	hits = {},        -- [id stwora] = {[id gracza] = czas trafienia} (dusze Licha)
	watched = {},     -- [id stwora] = true (zarejestrowany WitchDeath)
	souls = {},       -- [id gracza] = liczba dusz
	wards = {},       -- [id gracza] = {count, cap, expires} (Soul Ward)
	phylactery = {},  -- [id gracza] = czas, od ktorego Phylactery znow dziala
	buffs = {},       -- [id gracza] = {lord = koniec, eternal = koniec, harvest = koniec}
	passiveLoop = {}, -- [id gracza] = true
	mantle = {},      -- [id gracza] = true, gdy Abyssal Mantle dziala
	bondGroup = 0,
	lastPrune = 0,
}

local function now()
	return os.mtime()
end

local function state()
	return WITCH.state
end

local function tell(player, text)
	player:sendTextMessage(MESSAGE_STATUS_SMALL, text)
end

local function fx(position, effect)
	if position and effect and position.sendMagicEffect then
		position:sendMagicEffect(effect)
	end
end

local function shoot(from, to, effect)
	if from and to and effect and from.sendDistanceEffect then
		from:sendDistanceEffect(to, effect)
	end
end

local function cancel(player, text)
	if player.sendCancelMessage then
		player:sendCancelMessage(text)
	else
		tell(player, text)
	end
	fx(player:getPosition(), CONST_ME_POFF)
	return false
end

local function copyPosition(position)
	return Position(position.x, position.y, position.z)
end

-- Odleglosc w kratkach (szachowa), inne pietro = nieskonczenie daleko.
local function distance(a, b)
	if not a or not b or a.z ~= b.z then
		return math.huge
	end
	return math.max(math.abs(a.x - b.x), math.abs(a.y - b.y))
end
WITCH.distance = distance

local function removeValue(list, value)
	for i = #list, 1, -1 do
		if list[i] == value then
			table.remove(list, i)
		end
	end
end

local function alive(creature)
	return creature ~= nil and (not creature.isRemoved or not creature:isRemoved()) and creature:getHealth() > 0
end

-- Uwaga: Game.getSpectators z zasiegiem 0 to CALY widok, nie jedna kratka - stad enemiesAt.
local function enemiesAround(player, position, range)
	return PROFESSION_SPELLS.enemiesAround(player, position, math.max(1, range), math.max(1, range))
end

-- Wrogowie dokladnie na kratce.
local function enemiesAt(player, position)
	local result = {}
	for _, enemy in ipairs(enemiesAround(player, position, 1)) do
		local pos = enemy:getPosition()
		if pos.x == position.x and pos.y == position.y and pos.z == position.z then
			result[#result + 1] = enemy
		end
	end
	return result
end

-- Wrogowie posortowani od najblizszego pozycji.
local function nearestEnemies(player, position, range, exceptId)
	local list = {}
	for _, enemy in ipairs(enemiesAround(player, position, range)) do
		if enemy:getId() ~= exceptId then
			list[#list + 1] = {creature = enemy, d = distance(enemy:getPosition(), position)}
		end
	end
	table.sort(list, function(a, b)
		if a.d ~= b.d then
			return a.d < b.d
		end
		return a.creature:getId() < b.creature:getId()
	end)
	local result = {}
	for i, item in ipairs(list) do
		result[i] = item.creature
	end
	return result
end

local function combatOf(kind)
	if kind == "death" then
		return COMBAT_DEATHDAMAGE, "death"
	elseif kind == "cold" then
		return COMBAT_ICEDAMAGE, "cold"
	end
	return COMBAT_PHYSICALDAMAGE, "physical"
end

-- ------------------------------------------------------------------
-- Punkty, liczby, obrazenia
-- ------------------------------------------------------------------

function WITCH.isWitch(player)
	local vocation = player and player:getVocation()
	return vocation ~= nil and WITCH.vocations[vocation:getId()] == true
end

-- Podklasa wedlug wokacji (25-27) albo wybranego drzewka w oknie Spells.
function WITCH.branch(player)
	local vocation = player:getVocation()
	local byVocation = vocation and WITCH.branchOfVocation[vocation:getId()]
	if byVocation then
		return byVocation
	end
	if SPELL_TREE and SPELL_TREE.chosen and SPELL_TREE.treesFor then
		local tree = SPELL_TREE.chosen(player, SPELL_TREE.treesFor(player))
		return tree and tree.key or nil
	end
	return nil
end

-- Surowe punkty 0..10 (pasyw dziala od 1).
function WITCH.points(player, spellId)
	return PROFESSION_SPELLS.points(player, spellId)
end

-- Punkty czaru aktywnego: bez punktu sie nie rzuci, wiec zawsze 1..10.
function WITCH.level(player, spellId)
	return math.max(1, math.min(SPELL_TREE and SPELL_TREE.maxPoints or 10, WITCH.points(player, spellId)))
end

function WITCH.value(player, spellId, key, points)
	local pair = WITCH.values[spellId][key]
	return pair[1] + pair[2] * (points or WITCH.level(player, spellId))
end

-- Wartosc pasywu albo 0, gdy pasyw nie ma punktow.
function WITCH.passive(player, spellId, key)
	local points = WITCH.points(player, spellId)
	if points < 1 then
		return 0
	end
	return WITCH.value(player, spellId, key, points)
end

-- "base, +1 przy 5 i przy 10 punktach".
function WITCH.steps(points, base)
	return base + (points >= 5 and 1 or 0) + (points >= 10 and 1 or 0)
end

-- Przedzial obrazen: bron (rozdzka) i Intelligence razy percent %. Wartosci ujemne.
function WITCH.damage(player, percent, element)
	local minimum, maximum = SPELL_DAMAGE.values(player, "intelligence", element)
	return math.floor(minimum * percent / 100), math.floor(maximum * percent / 100)
end

-- Srednia z przedzialu, wartosc dodatnia (pule Decay, czesc z zycia w Corpse Explosion).
function WITCH.average(player, percent, element)
	local minimum, maximum = WITCH.damage(player, percent, element)
	return -(minimum + maximum) / 2
end

-- Trafienie od gracza (PvP, exp i haki jak przy zwyklym czarze).
function WITCH.hit(player, target, combatType, minimum, maximum, effect, origin)
	return doTargetCombat(player:getId(), target, combatType, minimum, maximum, effect or CONST_ME_NONE, origin or ORIGIN_SPELL)
end

-- Trafienie od slugi: obrazenia od wlasciciela, haki widza slugi jako source (jak totemy).
local function strike(source, owner, target, combatType, minimum, maximum, effect, shot)
	if TOTEMS and TOTEMS.strike then
		TOTEMS.strike(source, owner, target, combatType, minimum, maximum, effect, shot)
		return
	end
	shoot(source:getPosition(), target:getPosition(), shot)
	doTargetCombat(owner:getId(), target, combatType, minimum, maximum, effect or CONST_ME_NONE, ORIGIN_SPELL)
end

function WITCH.isBoss(creature)
	if not creature or not creature.isMonster or not creature:isMonster() or not creature.getType then
		return false
	end
	local mType = creature:getType()
	return mType ~= nil and mType.isBoss ~= nil and mType:isBoss() == true
end

-- Potwor, ktory nie jest niczyim przywolaniem (zwloki, dusze, rejestr trafien).
local function wildMonster(creature)
	return creature ~= nil and creature.isMonster ~= nil and creature:isMonster() and creature:getMaster() == nil
end

-- Zdarzenie smierci (data/scripts/creaturescripts/witch_spells.lua) na potworze, ktorego dotknela
-- Witch, jej sluga albo hex/Frost/Decay: zwloki, dusze, Profane Bloom i sprzatanie stanu.
function WITCH.watch(creature)
	if not wildMonster(creature) then
		return
	end
	local id = creature:getId()
	if state().watched[id] then
		return
	end
	state().watched[id] = true
	creature:registerEvent("WitchDeath")
end

-- ------------------------------------------------------------------
-- Zwloki i kupki kosci (Necromancer)
-- ------------------------------------------------------------------

function WITCH.addCorpse(position, look, maxHealth, bones, name)
	local list = state().corpses
	local entry = {pos = copyPosition(position), look = look, maxHealth = maxHealth or 0, bones = bones == true,
		name = name, expires = now() + WITCH.corpse.lifeMs}
	list[#list + 1] = entry
	while #list > WITCH.corpse.max do
		table.remove(list, 1)
	end
	if bones then
		fx(entry.pos, WITCH.effects.bones)
	end
	return entry
end

function WITCH.addBonePile(position)
	return WITCH.addCorpse(position, nil, 0, true)
end

-- Zwloki w zasiegu od pozycji, od najblizszych (przy rownej odleglosci najswiezsze).
-- allowBones = false pomija kupki kosci (zombie).
function WITCH.corpsesNear(position, range, allowBones)
	local list, result, t = state().corpses, {}, now()
	for i = #list, 1, -1 do
		local entry = list[i]
		if entry.expires <= t then
			table.remove(list, i)
		elseif (allowBones ~= false or not entry.bones) and distance(entry.pos, position) <= range then
			result[#result + 1] = entry
		end
	end
	table.sort(result, function(a, b)
		local da, db = distance(a.pos, position), distance(b.pos, position)
		if da ~= db then
			return da < db
		end
		return a.expires > b.expires
	end)
	return result
end

function WITCH.consumeCorpse(entry)
	removeValue(state().corpses, entry)
	return entry
end

function WITCH.takeCorpse(position, range, allowBones)
	local entry = WITCH.corpsesNear(position, range, allowBones)[1]
	if entry then
		WITCH.consumeCorpse(entry)
	end
	return entry
end

-- Wolne kratki wokol pozycji (8 sasiednich), na kupki kosci.
local function tilesAround(position, count)
	local result = {}
	for dx = -1, 1 do
		for dy = -1, 1 do
			if (dx ~= 0 or dy ~= 0) and #result < count then
				local pos = Position(position.x + dx, position.y + dy, position.z)
				local tile = Tile(pos)
				if tile and tile:getGround() and not tile:hasProperty(CONST_PROP_BLOCKSOLID) then
					result[#result + 1] = pos
				end
			end
		end
	end
	return result
end

-- ------------------------------------------------------------------
-- Slugi (Necromancer)
-- ------------------------------------------------------------------

-- Zywe wpisy slug gracza (lista w kolejnosci przywolania - najstarszy pierwszy).
function WITCH.minions(player)
	local id = type(player) == "number" and player or player:getId()
	local list = state().minions[id]
	if not list then
		list = {}
		state().minions[id] = list
	end
	return list
end

function WITCH.minionCount(player, kind, countExtra)
	local count = 0
	for _, entry in ipairs(WITCH.minions(player)) do
		if (not kind or entry.kind == kind) and (countExtra or not entry.extra) then
			count = count + 1
		end
	end
	return count
end

function WITCH.minionLimit(player, kind)
	if kind == "skeleton" then
		return WITCH.army.skeletonLimit + WITCH.steps(WITCH.points(player, 1611), 0)
	elseif kind == "mage" then
		return WITCH.level(player, 1607) >= 10 and 3 or 2
	elseif kind == "zombie" then
		return WITCH.level(player, 1604) >= 10 and 2 or 1
	end
	return nil
end

-- Mnoznik obrazen slug: Restless Dead i Lord of the Dead.
function WITCH.minionBonus(player)
	local percent = WITCH.passive(player, 1606, "damage")
	if WITCH.buffActive(player, "lord") then
		percent = percent + WITCH.value(player, 1612, "damage")
	end
	return 1 + percent / 100
end

-- Usuwa sluge z gry i z listy. reason: "replaced", "expired", "burst", "forget".
function WITCH.dismiss(owner, entry, reason)
	if entry.gone then
		return
	end
	entry.gone = true
	local ownerId = type(owner) == "number" and owner or owner:getId()
	removeValue(WITCH.minions(ownerId), entry)
	local creature = Creature(entry.cid)
	if creature then
		entry.pos = copyPosition(creature:getPosition())
		fx(entry.pos, reason == "burst" and WITCH.effects.corpse or CONST_ME_POFF)
		creature:remove()
	end
	local player = type(owner) ~= "number" and owner or Player(ownerId)
	if reason == "expired" and player and WITCH.points(player, 1611) >= 1 and entry.pos then
		WITCH.addBonePile(entry.pos)
	end
end

-- Przywoluje sluge. opts: percent (cios), durationMs, exactDuration, extra (poza limitem typu),
-- noRise (nie wstanie z Restless Dead), look (wyglad), maxHealth (zycie wprost).
function WITCH.spawnMinion(player, kind, position, opts)
	opts = opts or {}
	local config = WITCH.minionKinds[kind]
	local limit = not opts.extra and WITCH.minionLimit(player, kind)
	if limit then
		local same = {}
		for _, entry in ipairs(WITCH.minions(player)) do
			if entry.kind == kind and not entry.extra then
				same[#same + 1] = entry
			end
		end
		while #same >= limit do
			WITCH.dismiss(player, table.remove(same, 1), "replaced")
		end
	end
	local list = WITCH.minions(player)
	while #list >= WITCH.army.hardLimit do
		WITCH.dismiss(player, list[1], "replaced")
	end

	local monster = Game.createMonster(config.monster, position, true, false, CONST_ME_NONE)
	if not monster then
		return nil
	end
	monster:setMaster(player)
	if opts.look then
		monster:setOutfit(opts.look)
	end
	local health = opts.maxHealth or player:getMaxHealth() * config.lifePercent / 100
	health = math.max(1, math.floor(health * (1 + WITCH.passive(player, 1611, "life") / 100)))
	monster:setMaxHealth(health)
	monster:addHealth(health)

	local duration = opts.durationMs or config.durationMs
	if not opts.exactDuration then
		duration = duration + math.floor(WITCH.passive(player, 1611, "duration") * 1000)
	end
	local t = now()
	local entry = {cid = monster:getId(), kind = kind, percent = opts.percent or 0, expires = t + duration,
		next = t + 500, extra = opts.extra == true, noRise = opts.noRise == true,
		pos = copyPosition(monster:getPosition())}
	if kind == "crawler" then
		entry.burstAt = t + config.seekMs
	end
	list = WITCH.minions(player)
	list[#list + 1] = entry
	fx(entry.pos, WITCH.effects.raise)
	WITCH.startMinionLoop(player)
	return monster, entry
end

local function validEnemy(owner, creature, from, range)
	return creature ~= nil and alive(creature) and PROFESSION_SPELLS.isEnemy(owner, creature, false)
		and distance(creature:getPosition(), from) <= range
end

-- Cel slugi: obecny, potem cel pana, potem najblizszy wrog wokol slugi.
function WITCH.minionTarget(owner, minion, range)
	local position = minion:getPosition()
	local current = minion:getTarget()
	if validEnemy(owner, current, position, range + 2) then
		return current
	end
	local ordered = owner:getTarget()
	if validEnemy(owner, ordered, position, range + 4) then
		return ordered
	end
	return nearestEnemies(owner, position, range)[1]
end

local function order(minion, target)
	local current = minion:getTarget()
	if current and current:getId() == target:getId() then
		return
	end
	if minion.selectTarget and minion:selectTarget(target) then
		return
	end
	if minion.addTarget then
		minion:addTarget(target)
		if minion:selectTarget(target) then
			return
		end
	end
	minion:setTarget(target)
	minion:setFollowCreature(target)
end

function WITCH.minionStrike(owner, minion, entry, target)
	local config = WITCH.minionKinds[entry.kind]
	local combatType, element = combatOf(config.combat)
	local minimum, maximum = WITCH.damage(owner, entry.percent * WITCH.minionBonus(owner), element)
	local effect = entry.kind == "mage" and CONST_ME_MORTAREA or CONST_ME_DRAWBLOOD
	local shot = entry.kind == "mage" and CONST_ANI_SUDDENDEATH or nil
	strike(minion, owner, target, combatType, minimum, maximum, effect, shot)
end

-- Pelzacz z Desecrate: wybuch przy wrogu (albo po seekMs bez wroga) - 3x3 wokol siebie.
function WITCH.crawlerBurst(owner, minion, entry)
	local position = minion:getPosition()
	local minimum, maximum = WITCH.damage(owner, entry.percent * WITCH.minionBonus(owner), "physical")
	for _, enemy in ipairs(enemiesAround(owner, position, WITCH.desecrateBurstRange)) do
		strike(minion, owner, enemy, COMBAT_PHYSICALDAMAGE, minimum, maximum, CONST_ME_HITAREA)
	end
	WITCH.dismiss(owner, entry, "burst")
end

-- Sluga zabity (nie wygasly): Lord of the Dead dokleja warstwe Bone Armor, Restless Dead moze go
-- podniesc raz jeszcze, a Charnel House zostawia kupke kosci.
function WITCH.minionDied(owner, entry)
	entry.gone = true
	removeValue(WITCH.minions(owner), entry)
	if entry.kind == "crawler" then
		return
	end
	if WITCH.buffActive(owner, "lord") then
		WITCH.addLayer(owner, WITCH.boneArmor.lordMaxLayers)
	end
	local chance = WITCH.passive(owner, 1606, "rise")
	if not entry.noRise and chance > 0 and math.random(100) <= chance then
		WITCH.spawnMinion(owner, "skeleton", entry.pos, {percent = WITCH.value(owner, 1601, "hit"),
			durationMs = WITCH.restlessRiseMs, exactDuration = true, extra = true, noRise = true})
	elseif WITCH.points(owner, 1611) >= 1 then
		WITCH.addBonePile(entry.pos)
	end
end

function WITCH.minionAct(owner, minion, entry)
	local config = WITCH.minionKinds[entry.kind]
	local t = now()
	if entry.kind == "crawler" then
		local target = WITCH.minionTarget(owner, minion, config.range)
		if target and distance(target:getPosition(), minion:getPosition()) <= 1 then
			WITCH.crawlerBurst(owner, minion, entry)
		elseif t >= entry.burstAt and not target then
			WITCH.crawlerBurst(owner, minion, entry)
		elseif target then
			order(minion, target)
		end
		return
	end
	local target = WITCH.minionTarget(owner, minion, WITCH.army.searchRange)
	if not target then
		return
	end
	order(minion, target)
	if t < entry.next then
		return
	end
	local from, to = minion:getPosition(), target:getPosition()
	if distance(from, to) <= config.range and (config.range <= 1 or from:isSightClear(to)) then
		entry.next = t + config.attackMs
		WITCH.minionStrike(owner, minion, entry, target)
	end
end

function WITCH.startMinionLoop(player)
	local id = player:getId()
	if state().minionLoop[id] then
		return
	end
	state().minionLoop[id] = true
	addEvent(WITCH.minionTick, WITCH.army.tickMs, id)
end

function WITCH.minionTick(playerId)
	local player = Player(playerId)
	local list = state().minions[playerId]
	if not player then
		state().minionLoop[playerId] = nil
		WITCH.dropMinions(playerId)
		return
	end
	if not list or #list == 0 then
		state().minionLoop[playerId] = nil
		return
	end
	local t = now()
	local lord = WITCH.buffActive(player, "lord")
	local snapshot = {}
	for i, entry in ipairs(list) do
		snapshot[i] = entry
	end
	for _, entry in ipairs(snapshot) do
		if not entry.gone then
			local minion = Creature(entry.cid)
			if not minion or minion:getHealth() <= 0 then
				WITCH.minionDied(player, entry)
			elseif t >= entry.expires and not lord then
				WITCH.dismiss(player, entry, "expired")
			else
				entry.pos = copyPosition(minion:getPosition())
				local ok, err = pcall(WITCH.minionAct, player, minion, entry)
				if not ok then
					print("[WITCH] minion: " .. tostring(err))
				end
			end
		end
	end
	addEvent(WITCH.minionTick, WITCH.army.tickMs, playerId)
end

-- Gracz zniknal (wylogowanie, smierc): slugi znikaja bez kupek kosci.
function WITCH.dropMinions(playerId)
	local list = state().minions[playerId]
	if not list then
		return
	end
	for i = #list, 1, -1 do
		WITCH.dismiss(playerId, list[i], "forget")
	end
	state().minions[playerId] = nil
end

-- ------------------------------------------------------------------
-- Bone Armor (warstwy kosci) i Soul Ward (pochlanianie)
-- ------------------------------------------------------------------

function WITCH.layerCount(player)
	local layers = state().layers[player:getId()]
	return layers and #layers or 0
end

function WITCH.addLayer(player, cap)
	local id = player:getId()
	local layers = state().layers[id] or {}
	if #layers >= cap then
		return false
	end
	layers[#layers + 1] = math.max(1, math.floor(player:getMaxHealth() * WITCH.value(player, 1602, "layer") / 100))
	state().layers[id] = layers
	fx(player:getPosition(), WITCH.effects.layer)
	tell(player, string.format("Bone Armor: %d/%d layers.", #layers, cap))
	return true
end

-- Pochlania `amount` warstwami od wierzchu; zwraca to, co przeszlo dalej.
function WITCH.absorbLayers(player, amount)
	local id = player:getId()
	local layers = state().layers[id]
	if not layers or amount <= 0 then
		return amount
	end
	while amount > 0 and #layers > 0 do
		local top = layers[#layers]
		if top > amount then
			layers[#layers] = top - amount
			amount = 0
		else
			amount = amount - top
			layers[#layers] = nil
			fx(player:getPosition(), CONST_ME_POFF)
		end
	end
	if #layers == 0 then
		state().layers[id] = nil
		tell(player, "Your Bone Armor shatters.")
	end
	return amount
end

-- Tick aury Bone Armor (co 3 s): zjada zwloki w 4 kratkach i dokleja warstwe. Bez zwlok nic.
function WITCH.boneArmorTick(player)
	if WITCH.layerCount(player) >= WITCH.boneArmor.maxLayers then
		return true
	end
	local position = player:getPosition()
	local corpse = WITCH.takeCorpse(position, WITCH.corpse.useRange, true)
	if corpse then
		shoot(corpse.pos, position, CONST_ANI_WHIRLWINDCLUB)
		fx(corpse.pos, WITCH.effects.bones)
		WITCH.addLayer(player, WITCH.boneArmor.maxLayers)
	end
	return true
end

function WITCH.wardAbsorb(player, total)
	local id = player:getId()
	local ward = state().wards[id]
	if not ward or ward.expires <= now() or ward.count <= 0 then
		state().wards[id] = nil
		return 0
	end
	local absorbed = math.min(total, ward.cap)
	ward.count = ward.count - 1
	if ward.count <= 0 then
		state().wards[id] = nil
	end
	fx(player:getPosition(), WITCH.effects.soul)
	return absorbed
end

-- Zdejmuje `amount` z obrazen: najpierw z glownych, potem z drugich.
local function reduce(primary, secondary, amount)
	local fromPrimary = math.min(primary, amount)
	primary = primary - fromPrimary
	secondary = math.max(0, secondary - (amount - fromPrimary))
	return primary, secondary
end

-- ------------------------------------------------------------------
-- Bufy czasowe (Lord of the Dead, Eternal Lich, Soul Harvest)
-- ------------------------------------------------------------------

function WITCH.buffActive(player, key)
	local id = type(player) == "number" and player or player:getId()
	local buffs = state().buffs[id]
	return buffs ~= nil and (buffs[key] or 0) > now()
end

function WITCH.setBuff(player, key, ms)
	local id = player:getId()
	local buffs = state().buffs[id] or {}
	buffs[key] = now() + ms
	state().buffs[id] = buffs
end

-- ------------------------------------------------------------------
-- Dusze (Lich)
-- ------------------------------------------------------------------

function WITCH.soulMax(player)
	return WITCH.buffActive(player, "eternal") and WITCH.souls.eternalMax or WITCH.souls.max
end

function WITCH.soulsOf(player)
	local id = player:getId()
	local souls = state().souls[id] or 0
	local max = WITCH.soulMax(player)
	if souls > max then
		souls = max
		state().souls[id] = souls
	end
	return souls
end

-- Dusze zwiazane przez aure Deathly Chill - zostaja, ale nie da sie ich wydac.
function WITCH.reservedSouls(player)
	if AURAS and AURAS.isActive and AURAS.isActive(player, "Deathly Chill") then
		return WITCH.souls.reserved
	end
	return 0
end

function WITCH.spendable(player)
	return math.max(0, WITCH.soulsOf(player) - WITCH.reservedSouls(player))
end

function WITCH.addSouls(player, count, quiet)
	local id = player:getId()
	local before = WITCH.soulsOf(player)
	local souls = math.min(WITCH.soulMax(player), before + math.max(0, math.floor(count)))
	state().souls[id] = souls
	if souls ~= before then
		fx(player:getPosition(), WITCH.effects.soul)
		if not quiet then
			tell(player, string.format("Souls: %d/%d.", souls, WITCH.soulMax(player)))
		end
	end
	return souls
end

-- Wydaje do `upTo` dusz (tylko niezwiazane); zwraca, ile wydal.
function WITCH.spendSouls(player, upTo)
	local spent = math.min(upTo, WITCH.spendable(player))
	if spent <= 0 then
		return 0
	end
	state().souls[player:getId()] = WITCH.soulsOf(player) - spent
	return spent
end

-- Ile dusz daje zabity wrog: boss 3, w Soul Harvest i Eternal Lich 2, zwykle 1.
function WITCH.soulsForKill(player, creature)
	if WITCH.isBoss(creature) then
		return WITCH.souls.boss
	end
	if WITCH.buffActive(player, "harvest") or WITCH.buffActive(player, "eternal") then
		return WITCH.souls.bonus
	end
	return 1
end

-- ------------------------------------------------------------------
-- Frost i zamrozenie (Lich)
-- ------------------------------------------------------------------

function WITCH.frostOf(target)
	local entry = state().frost[target:getId()]
	if entry and entry.stacks > 0 and now() - entry.last > WITCH.frost.decayMs then
		entry.stacks = 0
	end
	return entry
end

function WITCH.frostStacks(target)
	local entry = WITCH.frostOf(target)
	return entry and entry.stacks or 0
end

function WITCH.isFrozen(target)
	local entry = target and state().frost[target:getId()]
	return entry ~= nil and (entry.frozenUntil or 0) > now()
end

function WITCH.freezeThreshold(owner)
	return WITCH.points(owner, 1811) >= 10 and WITCH.frost.max - 1 or WITCH.frost.max
end

function WITCH.applySlow(target, stacks)
	target:removeCondition(CONDITION_PARALYZE, CONDITIONID_COMBAT, WITCH.frost.slowSubId)
	if stacks <= 0 then
		return
	end
	local base = target.getBaseSpeed and target:getBaseSpeed() or 200
	local delta = math.floor(base * WITCH.frost.slowPercent * stacks / 100)
	if delta < 1 then
		return
	end
	local condition = Condition(CONDITION_PARALYZE)
	condition:setParameter(CONDITION_PARAM_SUBID, WITCH.frost.slowSubId)
	condition:setParameter(CONDITION_PARAM_TICKS, WITCH.frost.decayMs)
	condition:setParameter(CONDITION_PARAM_SPEED, -delta)
	target:addCondition(condition)
end

-- Zamrozenie: stoi w miejscu (CONDITION_ROOT) i nie zadaje obrazen Lichowi (hak), potem odpornosc.
function WITCH.freeze(owner, target)
	local t = now()
	local id = target:getId()
	local entry = state().frost[id] or {stacks = 0, last = t, frozenUntil = 0, immuneUntil = 0}
	state().frost[id] = entry
	local boss = WITCH.isBoss(target)
	local duration = boss and WITCH.frost.bossFreezeMs
		or math.floor(WITCH.frost.freezeMs + WITCH.passive(owner, 1811, "freeze") * 1000)
	entry.frozenUntil = t + duration
	entry.immuneUntil = entry.frozenUntil + (boss and WITCH.frost.bossImmuneMs or WITCH.frost.immuneMs)
	entry.stacks = 0
	WITCH.applySlow(target, 0)
	local condition = Condition(CONDITION_ROOT)
	condition:setParameter(CONDITION_PARAM_SUBID, WITCH.frost.rootSubId)
	condition:setParameter(CONDITION_PARAM_TICKS, duration)
	target:addCondition(condition)
	WITCH.watch(target)
	fx(target:getPosition(), WITCH.effects.freeze)
	return duration
end

function WITCH.shatter(target)
	local entry = state().frost[target:getId()]
	if entry then
		entry.frozenUntil = 0
	end
	target:removeCondition(CONDITION_ROOT, CONDITIONID_COMBAT, WITCH.frost.rootSubId)
	fx(target:getPosition(), WITCH.effects.shatter)
end

-- Dodaje Frost; przy progu (5, z Permafrost 10 pkt: 4) wrog zamarza, chyba ze ma odpornosc.
function WITCH.addFrost(owner, target, count)
	if not target or count < 1 then
		return 0
	end
	local t = now()
	local id = target:getId()
	local entry = WITCH.frostOf(target) or {stacks = 0, last = t, frozenUntil = 0, immuneUntil = 0}
	state().frost[id] = entry
	if entry.frozenUntil > t then
		return 0
	end
	entry.stacks = math.min(WITCH.frost.max, entry.stacks + count)
	entry.last = t
	WITCH.watch(target)
	if entry.stacks >= WITCH.freezeThreshold(owner) and entry.immuneUntil <= t then
		WITCH.freeze(owner, target)
		return 0
	end
	WITCH.applySlow(target, entry.stacks)
	fx(target:getPosition(), WITCH.effects.frost)
	return entry.stacks
end

function WITCH.consumeFrost(target)
	local stacks = WITCH.frostStacks(target)
	local entry = state().frost[target:getId()]
	if entry then
		entry.stacks = 0
	end
	if stacks > 0 then
		WITCH.applySlow(target, 0)
	end
	return stacks
end

-- ------------------------------------------------------------------
-- Hexy z Doom i Decay (Occultist)
-- ------------------------------------------------------------------

function WITCH.hexList(creatureId)
	local list = state().hexes[creatureId]
	if not list then
		return nil
	end
	local t = now()
	for i = #list, 1, -1 do
		if list[i].expires <= t then
			table.remove(list, i)
		end
	end
	if #list == 0 then
		state().hexes[creatureId] = nil
		return nil
	end
	return list
end

function WITCH.hexOf(target, kind, ownerId)
	for _, entry in ipairs(WITCH.hexList(target:getId()) or {}) do
		if entry.kind == kind and (not ownerId or entry.owner == ownerId) then
			return entry
		end
	end
	return nil
end

-- Hexy gracza na wrogu (bez Frailty - ta nie zajmuje miejsca).
function WITCH.hexesOf(target, ownerId)
	local result = {}
	for _, entry in ipairs(WITCH.hexList(target:getId()) or {}) do
		if entry.owner == ownerId and entry.kind ~= "frailty" then
			result[#result + 1] = entry
		end
	end
	return result
end

function WITCH.doom(entry)
	local elapsed = (now() - entry.applied) / 1000
	return math.max(0, math.min(WITCH.hex.doomMax, math.floor(elapsed * entry.speed + entry.bonus)))
end

function WITCH.addDoom(entry, amount)
	entry.bonus = entry.bonus + amount
end

-- Sila efektu hexa: +5% za Doom, na bossie polowa.
function WITCH.hexFactor(entry, target)
	local factor = 1 + WITCH.doom(entry) * WITCH.hex.doomPercent / 100
	if WITCH.isBoss(target) then
		factor = factor * WITCH.hex.bossFactor
	end
	return factor
end

-- Ile hexow gracza zmiesci wrog: 1, z Black Grimoire +1 (+2 przy 10 pkt).
function WITCH.hexSlots(player)
	local points = WITCH.points(player, 1711)
	if points < 1 then
		return 1
	end
	return points >= 10 and 3 or 2
end

function WITCH.hexDuration(player)
	return WITCH.hex.durationMs + math.floor(WITCH.passive(player, 1711, "duration") * 1000)
end

-- Naklada hex. Ten sam hex odswieza czas (Doom zostaje), nowy ponad limit zastepuje najstarszy.
-- extra.doom = Doom na start (Profane Bloom).
function WITCH.applyHex(owner, target, kind, extra)
	local t = now()
	local id = target:getId()
	local ownerId = owner:getId()
	local list = WITCH.hexList(id) or {}
	local duration = WITCH.hexDuration(owner)
	for _, entry in ipairs(list) do
		if entry.kind == kind and entry.owner == ownerId then
			entry.expires = t + duration
			if extra and extra.doom and extra.doom > WITCH.doom(entry) then
				entry.bonus = entry.bonus + extra.doom - WITCH.doom(entry)
			end
			return entry, false
		end
	end
	if kind ~= "frailty" then
		local mine = WITCH.hexesOf(target, ownerId)
		while #mine >= WITCH.hexSlots(owner) do
			removeValue(list, table.remove(mine, 1))
		end
	end
	local entry = {kind = kind, owner = ownerId, applied = t, expires = t + duration,
		bonus = extra and extra.doom or 0, speed = 1 + WITCH.passive(owner, 1711, "doomSpeed") / 100}
	list[#list + 1] = entry
	state().hexes[id] = list
	WITCH.watch(target)
	if kind ~= "frailty" then
		fx(target:getPosition(), WITCH.effects.hex)
	end
	return entry, true
end

function WITCH.removeHex(target, entry)
	local list = state().hexes[target:getId()]
	if list then
		removeValue(list, entry)
		if #list == 0 then
			state().hexes[target:getId()] = nil
		end
	end
end

-- Wagi tikow Decay: kazdy kolejny o `growth` wiekszy, suma = 1.
function WITCH.decayWeights(growth, count)
	local weights, sum = {}, 0
	for i = 1, count do
		weights[i] = (1 + growth) ^ (i - 1)
		sum = sum + weights[i]
	end
	for i = 1, count do
		weights[i] = weights[i] / sum
	end
	return weights
end

-- Pozostala pula Decay (tiki, ktore jeszcze nie zeszly).
function WITCH.decayRemaining(entry)
	local done = math.floor((now() - entry.start) / WITCH.decay.intervalMs)
	local rest = 0
	for i = done + 1, #entry.ticks do
		rest = rest + entry.ticks[i]
	end
	return rest
end

-- Decay: `pool` chaosu w 6 tikach rosnacych o 25% (na Vulnerability o 50%). Jeden Decay na wroga -
-- nowy dodaje swoja pule do reszty starego i liczy tiki od nowa.
function WITCH.applyDecay(owner, target, pool)
	pool = math.floor(pool)
	if not target or pool < 1 then
		return nil
	end
	local id = target:getId()
	local t = now()
	local old = state().decay[id]
	if old and old.expires > t then
		pool = pool + WITCH.decayRemaining(old)
	end
	local growth = WITCH.decay.growth
	if WITCH.hexOf(target, "vulnerability") then
		growth = growth * 2
	end
	local ticks = {}
	for i, weight in ipairs(WITCH.decayWeights(growth, WITCH.decay.ticks)) do
		ticks[i] = math.max(1, math.floor(pool * weight + 0.5))
	end
	local entry = {owner = owner:getId(), start = t, ticks = ticks, expires = t + WITCH.decay.ticks * WITCH.decay.intervalMs}
	state().decay[id] = entry
	local condition = Condition(CONDITION_CURSED)
	condition:setParameter(CONDITION_PARAM_SUBID, WITCH.decay.subId)
	condition:setParameter(CONDITION_PARAM_OWNER, owner:getId())
	condition:setParameter(CONDITION_PARAM_DELAYED, true)
	for _, value in ipairs(ticks) do
		condition:addDamage(1, WITCH.decay.intervalMs, -value)
	end
	target:removeCondition(CONDITION_CURSED, CONDITIONID_COMBAT, WITCH.decay.subId)
	target:addCondition(condition)
	WITCH.watch(target)
	fx(target:getPosition(), WITCH.effects.decay)
	return entry
end

function WITCH.hasDecay(target)
	local entry = state().decay[target:getId()]
	return entry ~= nil and entry.expires > now()
end

-- Czy ktorys wrog w zasiegu gnije od Decay gracza (Abyssal Mantle).
function WITCH.decayNearby(player, range)
	local t, position, id = now(), player:getPosition(), player:getId()
	for creatureId, entry in pairs(state().decay) do
		if entry.owner == id and entry.expires > t then
			local creature = Creature(creatureId)
			if creature and distance(creature:getPosition(), position) <= range then
				return true
			end
		end
	end
	return false
end

-- Krok stwora w kierunku (dx, dy), tylko na kratke, na ktora moze wejsc; przy skosie probuje osi.
local function sign(v)
	return v > 0 and 1 or (v < 0 and -1 or 0)
end

function WITCH.step(creature, dx, dy)
	if dx == 0 and dy == 0 then
		return false
	end
	local position = creature:getPosition()
	local options = {{dx, dy}}
	if dx ~= 0 and dy ~= 0 then
		options[2] = {dx, 0}
		options[3] = {0, dy}
	end
	for _, option in ipairs(options) do
		local tile = Tile(Position(position.x + option[1], position.y + option[2], position.z))
		if tile and creature:move(tile, 0) == RETURNVALUE_NOERROR then
			return true
		end
	end
	return false
end

function WITCH.stepToward(creature, center)
	local position = creature:getPosition()
	return WITCH.step(creature, sign(center.x - position.x), sign(center.y - position.y))
end

-- Profane Bloom: hexy zmarlego wroga przeskakuja na wrogow w 3 kratkach z czescia Doom.
function WITCH.bloom(creature)
	local list = WITCH.hexList(creature:getId())
	if not list then
		return 0
	end
	local position = creature:getPosition()
	local jumped = 0
	for _, entry in ipairs(list) do
		local owner = entry.kind ~= "frailty" and Player(entry.owner)
		local points = owner and WITCH.points(owner, 1708) or 0
		if points >= 1 then
			local keep = WITCH.value(owner, 1708, "doom", points) / 100
			local doom = math.floor(WITCH.doom(entry) * keep)
			local targets = nearestEnemies(owner, position, 3, creature:getId())
			for i = 1, math.min(#targets, WITCH.steps(points, 1)) do
				WITCH.applyHex(owner, targets[i], entry.kind, {doom = doom})
				shoot(position, targets[i]:getPosition(), CONST_ANI_DEATH)
				jumped = jumped + 1
			end
		end
	end
	return jumped
end

-- Bond of Agony: czesc obrazen od Occultista na zwiazanym wrogu idzie na pozostalych zwiazanych.
function WITCH.bondOf(target)
	local bond = state().bonds[target:getId()]
	if bond and bond.expires <= now() then
		state().bonds[target:getId()] = nil
		return nil
	end
	return bond
end

function WITCH.shareDamage(owner, target, amount, combatType)
	local bond = WITCH.bondOf(target)
	if not bond or bond.owner ~= owner:getId() or WITCH.sharing then
		return 0
	end
	local share = math.floor(amount * WITCH.value(owner, 1709, "share") / 100)
	if share < 1 then
		return 0
	end
	local others = {}
	for creatureId, other in pairs(state().bonds) do
		if creatureId ~= target:getId() and other.group == bond.group and other.expires > now() then
			others[#others + 1] = creatureId
		end
	end
	local ownerId = owner:getId()
	-- Po zakonczeniu biezacego trafienia (bez rekurencji w haku); dzielone obrazenia nie dziela sie dalej.
	addEvent(function()
		local caster = Player(ownerId)
		if not caster then
			return
		end
		WITCH.sharing = true
		for _, creatureId in ipairs(others) do
			local other = Creature(creatureId)
			if other and alive(other) then
				pcall(doTargetCombat, ownerId, other, combatType, -share, -share, CONST_ME_DRAWBLOOD, ORIGIN_NONE)
			end
		end
		WITCH.sharing = false
	end, 0)
	return share * #others
end

-- ------------------------------------------------------------------
-- Wspolne sposoby rzucania (skrypty czarow wolaja WITCH.cast)
-- ------------------------------------------------------------------

function WITCH.payMana(player, cost)
	if cost <= 0 then
		return true
	end
	if player:getMana() < cost then
		return cancel(player, "You do not have enough mana.")
	end
	player:addMana(-cost)
	player:addManaSpent(cost)
	return true
end

-- Cooldown nakladany recznie (czary z celownikiem): ten sam warunek, ktory sprawdza silnik.
function WITCH.cooldown(player, spellId, ms)
	local condition = Condition(CONDITION_SPELLCOOLDOWN, CONDITIONID_DEFAULT)
	condition:setParameter(CONDITION_PARAM_SUBID, PROFESSION_SPELLS.spellIdOf(spellId))
	condition:setParameter(CONDITION_PARAM_TICKS, ms)
	player:addCondition(condition)
end

local function inProtectionZone(player)
	local tile = player:getTile()
	return tile ~= nil and tile:hasFlag(TILESTATE_PROTECTIONZONE)
end

-- Zwraca to, co ma oddac onCastSpell (true = silnik zdejmie mane z spells.xml i nalozy cooldown).
function WITCH.cast(player, spellId, variant)
	local config = WITCH.casts[spellId]
	local action = WITCH.actions[spellId]
	local name = WITCH.spells[spellId]
	if not config or not action then
		return false
	end
	local castMs = config.cast or 0

	if config.mode == "aim" then
		if not GROUND_FX then
			return false
		end
		GROUND_FX.requestAim(player, name, config.aim or 1, function(caster, position)
			if caster:getMana() < config.mana then
				cancel(caster, "You do not have enough mana.")
				return
			end
			local function finish(c)
				if not WITCH.payMana(c, config.mana) then
					return false
				end
				if action(c, position) == false then
					c:addMana(config.mana)
					return false
				end
				WITCH.cooldown(c, spellId, config.cooldown)
				return true
			end
			if castMs > 0 and CASTING then
				CASTING.start(caster, {spell = name, time = castMs, followDirection = false}, Variant(position), finish)
			else
				finish(caster)
			end
		end)
		return true
	end

	local run
	if config.mode == "target" then
		run = function(caster, var)
			local target = var and Creature(var:getNumber())
			if not target or not alive(target) then
				return false
			end
			return action(caster, target) ~= false
		end
	else
		run = function(caster)
			return action(caster) ~= false
		end
	end
	if castMs > 0 and CASTING then
		return CASTING.start(player, {spell = name, time = castMs, followDirection = false}, variant, run)
	end
	return run(player, variant)
end

-- ------------------------------------------------------------------
-- Dzialanie czarow aktywnych
-- ------------------------------------------------------------------

WITCH.actions = {}
local A = WITCH.actions

local function noSummonsHere(player)
	if inProtectionZone(player) then
		return cancel(player, "You cannot raise the dead in a protection zone.")
	end
	return true
end

-- Raise Skeleton (1601): ze zwlok 2 szkielety (+1 przy 5 i 10 pkt), bez zwlok 1 z ziemi.
A[1601] = function(player)
	if not noSummonsHere(player) then
		return false
	end
	local position = player:getPosition()
	local corpse = WITCH.takeCorpse(position, WITCH.corpse.useRange, true)
	local count = corpse and WITCH.steps(WITCH.level(player, 1601), 2) or 1
	local at = corpse and corpse.pos or position
	local percent = WITCH.value(player, 1601, "hit")
	local raised = 0
	for _ = 1, count do
		if WITCH.spawnMinion(player, "skeleton", at, {percent = percent}) then
			raised = raised + 1
		end
	end
	if raised == 0 then
		return cancel(player, "There is not enough room to raise the dead.")
	end
	return true
end

-- Corpse Explosion (1603): najblizsze zwloki przy wskazanej kratce wybuchaja (3x3).
A[1603] = function(player, position)
	local points = WITCH.level(player, 1603)
	local corpses = WITCH.corpsesNear(position, 6, true)
	if #corpses == 0 then
		return cancel(player, "There is no corpse to detonate.")
	end
	local cap = WITCH.average(player, WITCH.explosionLifeCap, "physical")
	local lifePercent = WITCH.value(player, 1603, "life", points)
	local minimum, maximum = WITCH.damage(player, WITCH.value(player, 1603, "damage", points), "physical")
	for i = 1, math.min(#corpses, WITCH.steps(points, 1)) do
		local corpse = WITCH.consumeCorpse(corpses[i])
		local flat = math.floor(math.min(cap, corpse.maxHealth * lifePercent / 100))
		for dx = -1, 1 do
			for dy = -1, 1 do
				fx(Position(corpse.pos.x + dx, corpse.pos.y + dy, corpse.pos.z), WITCH.effects.corpse)
			end
		end
		for _, enemy in ipairs(enemiesAround(player, corpse.pos, 1)) do
			WITCH.hit(player, enemy, COMBAT_PHYSICALDAMAGE, minimum - flat, maximum - flat, CONST_ME_HITAREA)
		end
	end
	return true
end

-- Raise Zombie (1604): zwloki (nie kupka kosci) wstaja jako kopia potwora.
A[1604] = function(player)
	if not noSummonsHere(player) then
		return false
	end
	local corpse = WITCH.takeCorpse(player:getPosition(), WITCH.corpse.useRange, false)
	if not corpse then
		return cancel(player, "There is no corpse to raise.")
	end
	local life = math.min(corpse.maxHealth * WITCH.value(player, 1604, "life") / 100,
		player:getMaxHealth() * WITCH.zombieLifeCap / 100)
	if not WITCH.spawnMinion(player, "zombie", corpse.pos, {percent = WITCH.value(player, 1604, "hit"),
			look = corpse.look, maxHealth = math.max(1, life)}) then
		WITCH.state.corpses[#WITCH.state.corpses + 1] = corpse
		return cancel(player, "There is not enough room to raise the dead.")
	end
	return true
end

-- Kratki linii od gracza: w strone celu ataku (jesli jest) albo w kierunku patrzenia.
function WITCH.lineFrom(player, length)
	local from = player:getPosition()
	local dx, dy
	local target = player:getTarget()
	if target and target:getPosition().z == from.z then
		local to = target:getPosition()
		dx, dy = to.x - from.x, to.y - from.y
	end
	if not dx or (dx == 0 and dy == 0) then
		local offset = Position.directionOffset and Position.directionOffset[player:getDirection()] or {x = 0, y = 1}
		dx, dy = offset.x, offset.y
	end
	local d = math.max(math.abs(dx), math.abs(dy))
	local tiles = {}
	for i = 1, length do
		local pos = Position(from.x + math.floor(dx * i / d + 0.5), from.y + math.floor(dy * i / d + 0.5), from.z)
		local tile = Tile(pos)
		if not tile or tile:hasProperty(CONST_PROP_BLOCKPROJECTILE) then
			break
		end
		tiles[#tiles + 1] = pos
	end
	return tiles
end

-- Bone Spear (1605): linia 6 kratek, kazdy wrog w niej; pierwsi trafieni gubia kupke kosci.
A[1605] = function(player)
	local points = WITCH.level(player, 1605)
	local tiles = WITCH.lineFrom(player, 6)
	if #tiles == 0 then
		return cancel(player, "There is no room to throw.")
	end
	shoot(player:getPosition(), tiles[#tiles], CONST_ANI_SPEAR)
	local minimum, maximum = WITCH.damage(player, WITCH.value(player, 1605, "damage", points), "physical")
	local piles, hitIds = WITCH.steps(points, 1), {}
	for _, pos in ipairs(tiles) do
		for _, enemy in ipairs(enemiesAt(player, pos)) do
			if not hitIds[enemy:getId()] then
				hitIds[enemy:getId()] = true
				WITCH.hit(player, enemy, COMBAT_PHYSICALDAMAGE, minimum, maximum, CONST_ME_HITAREA)
				if piles > 0 then
					WITCH.addBonePile(enemy:getPosition())
					piles = piles - 1
				end
			end
		end
	end
	return true
end

-- Skeletal Mage (1607): mag ze zwlok (takze z kupki kosci) w 4 kratkach.
A[1607] = function(player)
	if not noSummonsHere(player) then
		return false
	end
	local corpse = WITCH.takeCorpse(player:getPosition(), WITCH.corpse.useRange, true)
	if not corpse then
		return cancel(player, "There is no corpse to raise.")
	end
	if not WITCH.spawnMinion(player, "mage", corpse.pos, {percent = WITCH.value(player, 1607, "bolt")}) then
		return cancel(player, "There is not enough room to raise the dead.")
	end
	return true
end

-- Bone Prison (1608): wrog nie moze sie ruszyc (CONDITION_ROOT), po czasie zostaja kupki kosci.
A[1608] = function(player, target)
	if not PROFESSION_SPELLS.isEnemy(player, target, false) then
		return cancel(player, "You can only imprison monsters.")
	end
	local points = WITCH.level(player, 1608)
	local ms = math.floor(WITCH.value(player, 1608, "duration", points) * 1000)
	if WITCH.isBoss(target) then
		ms = math.floor(ms * WITCH.bonePrison.bossFactor)
	end
	local condition = Condition(CONDITION_ROOT)
	condition:setParameter(CONDITION_PARAM_SUBID, WITCH.bonePrison.subId)
	condition:setParameter(CONDITION_PARAM_TICKS, ms)
	target:addCondition(condition)
	WITCH.watch(target)
	local center = copyPosition(target:getPosition())
	for dx = -1, 1 do
		for dy = -1, 1 do
			if dx ~= 0 or dy ~= 0 then
				fx(Position(center.x + dx, center.y + dy, center.z), WITCH.effects.prison)
			end
		end
	end
	local piles = WITCH.steps(points, 1)
	local targetId = target:getId()
	addEvent(function()
		local creature = Creature(targetId)
		local at = creature and creature:getPosition() or center
		for _, pos in ipairs(tilesAround(at, piles)) do
			WITCH.addBonePile(pos)
		end
	end, ms)
	return true
end

-- Army of the Dead (1609): wszystkie zwloki i kupki kosci w 5 kratkach naraz (do X), poza limitem.
A[1609] = function(player)
	if not noSummonsHere(player) then
		return false
	end
	local points = WITCH.level(player, 1609)
	local corpses = WITCH.corpsesNear(player:getPosition(), WITCH.armyRange, true)
	if #corpses == 0 then
		return cancel(player, "There are no corpses to raise.")
	end
	local count = math.floor(WITCH.value(player, 1609, "count", points))
	local percent = WITCH.value(player, 1609, "hit", points)
	for i = 1, math.min(count, #corpses) do
		local corpse = WITCH.consumeCorpse(corpses[i])
		WITCH.spawnMinion(player, "skeleton", corpse.pos, {percent = percent, durationMs = 10000, extra = true})
	end
	return true
end

-- Desecrate (1610): totem-nagrobek (lib/core/totems.lua), co 1.5 s pelzacz.
A[1610] = function(player, position)
	if not TOTEMS then
		return false
	end
	WITCH.defineTotem()
	local totem, err = TOTEMS.place(player, "desecrated_gravestone", position, {})
	if not totem then
		return cancel(player, err or "You cannot place it there.")
	end
	return true
end

-- Lord of the Dead (1612): buf ostateczny.
A[1612] = function(player)
	local ms = math.floor(WITCH.value(player, 1612, "duration") * 1000)
	WITCH.setBuff(player, "lord", ms)
	fx(player:getPosition(), WITCH.effects.raise)
	tell(player, string.format("Death answers to you for %d seconds.", math.floor(ms / 1000)))
	return true
end

-- Chaos Bolt (1701): pocisk chaosu + Decay z czesci trafienia.
A[1701] = function(player, target)
	local points = WITCH.level(player, 1701)
	local percent = WITCH.value(player, 1701, "damage", points)
	local minimum, maximum = WITCH.damage(player, percent, "death")
	shoot(player:getPosition(), target:getPosition(), CONST_ANI_DEATH)
	WITCH.hit(player, target, COMBAT_DEATHDAMAGE, minimum, maximum, CONST_ME_MORTAREA)
	if alive(target) then
		WITCH.applyDecay(player, target, WITCH.average(player, percent, "death") * WITCH.value(player, 1701, "decay", points) / 100)
	end
	return true
end

-- Hexy obszarowe 3x3 z celownikiem (Hex, Vulnerability).
local function hexArea(player, position, kind, after)
	for dx = -1, 1 do
		for dy = -1, 1 do
			fx(Position(position.x + dx, position.y + dy, position.z), WITCH.effects.hex)
		end
	end
	for _, enemy in ipairs(enemiesAround(player, position, 1)) do
		local entry = WITCH.applyHex(player, enemy, kind)
		if after then
			after(enemy, entry)
		end
	end
	return true
end

A[1703] = function(player, position)
	return hexArea(player, position, "hex")
end

A[1704] = function(player, position)
	return hexArea(player, position, "vulnerability")
end

-- Dark Totem (dawniej Despair): totem wstaje na wskazanej kratce, stoi 15 s i co sekunde bije
-- najblizszego wroga w 5 kratkach obrazeniami death. Wyglad i przebieg: lib/core/dark_totem.lua.
local DARK_TOTEM_KIND = "witch_dark_totem"
A[1706] = function(player, position)
	if not TOTEMS or not DARK_TOTEM then
		return false
	end
	DARK_TOTEM.define(DARK_TOTEM_KIND, function(owner)
		return WITCH.damage(owner, WITCH.value(owner, 1706, "damage"), "death")
	end)
	if not DARK_TOTEM.raise(player, DARK_TOTEM_KIND, position) then
		cancel(player, DARK_TOTEM.cannotPlace)
		return false
	end
	return true
end

-- Void Sphere (1707): jeden wybuch na wskazanej kratce - obrazenia death w 3x3, efekt 3090 na srodku.
A[1707] = function(player, position)
	local config = WITCH.voidBlast
	fx(Position(position.x + config.effectAnchor, position.y + config.effectAnchor, position.z), config.effect)
	local minimum, maximum = WITCH.damage(player, WITCH.value(player, 1707, "damage"), "death")
	for _, enemy in ipairs(enemiesAround(player, position, config.range)) do
		-- ostatni argument (hideHitEffect): bez domyslnych chmurek obrazen death - zostaje sam efekt wybuchu
		doTargetCombat(player:getId(), enemy, COMBAT_DEATHDAMAGE, minimum, maximum, CONST_ME_NONE, ORIGIN_SPELL,
			false, false, false, true)
	end
	return true
end

-- Bond of Agony (1709): wiaze do X hexowanych wrogow w 5 kratkach na 6 s.
A[1709] = function(player)
	local points = WITCH.level(player, 1709)
	local candidates = {}
	for _, enemy in ipairs(nearestEnemies(player, player:getPosition(), WITCH.bond.range)) do
		if #WITCH.hexesOf(enemy, player:getId()) > 0 then
			candidates[#candidates + 1] = enemy
		end
	end
	if #candidates < 2 then
		return cancel(player, "You need at least two hexed enemies nearby.")
	end
	state().bondGroup = state().bondGroup + 1
	local group = state().bondGroup
	local expires = now() + WITCH.bond.durationMs
	for i = 1, math.min(#candidates, WITCH.steps(points, 3)) do
		state().bonds[candidates[i]:getId()] = {owner = player:getId(), group = group, expires = expires}
		fx(candidates[i]:getPosition(), CONST_ME_SOUND_RED)
		if i > 1 then
			shoot(candidates[1]:getPosition(), candidates[i]:getPosition(), CONST_ANI_DEATH)
		end
	end
	return true
end

-- Malediction (1710): sfera pustki - 4 pulsy co sekunde, przyciaga o krok (2 kratki), bije rdzen 3x3;
-- na koniec +3 Doom. Do 25.11.2026 to dzialanie mial Void Sphere (1707); zamiana na prosbe usera.
A[1710] = function(player, position)
	local ownerId = player:getId()
	local center = copyPosition(position)
	local percent = WITCH.value(player, 1710, "damage")
	local config = WITCH.voidSphere
	local function pulse(index)
		local owner = Player(ownerId)
		if not owner then
			return
		end
		if index > config.pulses then
			for _, enemy in ipairs(enemiesAround(owner, center, config.coreRange)) do
				for _, entry in ipairs(WITCH.hexesOf(enemy, ownerId)) do
					WITCH.addDoom(entry, config.doom)
				end
			end
			fx(center, config.effectEnd)
			return
		end
		for _, enemy in ipairs(enemiesAround(owner, center, config.pullRange)) do
			if distance(enemy:getPosition(), center) >= 1 and not WITCH.isBoss(enemy) then
				WITCH.stepToward(enemy, center)
			end
		end
		fx(center, index == 1 and config.effectStart or config.effectLoop)
		local minimum, maximum = WITCH.damage(owner, percent, "death")
		for _, enemy in ipairs(enemiesAround(owner, center, config.coreRange)) do
			WITCH.hit(owner, enemy, COMBAT_DEATHDAMAGE, minimum, maximum, CONST_ME_MORTAREA)
		end
		addEvent(pulse, config.intervalMs, index + 1)
	end
	pulse(1)
	return true
end

-- Petla bufa z akcja co intervalMs, dopoki trwa (Eternal Lich).
local function buffLoop(player, key, intervalMs, fn)
	local id = player:getId()
	local function run()
		local p = Player(id)
		if not p or not WITCH.buffActive(p, key) then
			return
		end
		local ok, err = pcall(fn, p)
		if not ok then
			print("[WITCH] " .. key .. ": " .. tostring(err))
		end
		addEvent(run, intervalMs)
	end
	addEvent(run, intervalMs)
end

-- Frost Bolt (1801): zimno + 1 Frost (2 przy 10 pkt).
A[1801] = function(player, target)
	local points = WITCH.level(player, 1801)
	local minimum, maximum = WITCH.damage(player, WITCH.value(player, 1801, "damage", points), "cold")
	shoot(player:getPosition(), target:getPosition(), CONST_ANI_ICE)
	WITCH.hit(player, target, COMBAT_ICEDAMAGE, minimum, maximum, CONST_ME_ICEATTACK)
	if alive(target) and PROFESSION_SPELLS.isEnemy(player, target, false) then
		WITCH.addFrost(player, target, points >= 10 and 2 or 1)
	end
	return true
end

-- Soul Ward (1802): 1 oslona + 1 za kazda wydana dusze (do 3), kazda polyka jedno trafienie.
A[1802] = function(player)
	local spent = WITCH.spendSouls(player, WITCH.soulWard.maxSouls)
	local count = 1 + spent
	local cap = math.max(1, math.floor(player:getMaxHealth() * WITCH.value(player, 1802, "cap") / 100))
	state().wards[player:getId()] = {count = count, cap = cap, expires = now() + WITCH.soulWard.durationMs}
	fx(player:getPosition(), WITCH.effects.soul)
	tell(player, string.format("Soul Ward: %d wards for %d seconds.", count, math.floor(WITCH.soulWard.durationMs / 1000)))
	return true
end

-- Chilling Touch (1803): zimno + 3 Frost; zamrozony wrog peka (rozbicie) i mrozi sasiadow.
A[1803] = function(player, target)
	local points = WITCH.level(player, 1803)
	if WITCH.isFrozen(target) then
		WITCH.shatter(target)
		local minimum, maximum = WITCH.damage(player, WITCH.value(player, 1803, "shatter", points), "cold")
		local center = target:getPosition()
		WITCH.hit(player, target, COMBAT_ICEDAMAGE, minimum, maximum, WITCH.effects.shatter)
		for _, enemy in ipairs(enemiesAround(player, center, 1)) do
			if enemy:getId() ~= target:getId() then
				WITCH.addFrost(player, enemy, 2)
			end
		end
		return true
	end
	local minimum, maximum = WITCH.damage(player, WITCH.value(player, 1803, "damage", points), "cold")
	WITCH.hit(player, target, COMBAT_ICEDAMAGE, minimum, maximum, CONST_ME_ICEATTACK)
	if alive(target) and PROFESSION_SPELLS.isEnemy(player, target, false) then
		WITCH.addFrost(player, target, 3)
	end
	return true
end

-- Wailing Soul (1804): wydaje do 3 dusz (+Y% kazda); gdy cel zginie, dusze wracaja.
A[1804] = function(player, target)
	local points = WITCH.level(player, 1804)
	local spent = WITCH.spendSouls(player, 3)
	local percent = WITCH.value(player, 1804, "damage", points) + spent * WITCH.value(player, 1804, "perSoul", points)
	local minimum, maximum = WITCH.damage(player, percent, "death")
	shoot(player:getPosition(), target:getPosition(), CONST_ANI_SUDDENDEATH)
	WITCH.hit(player, target, COMBAT_DEATHDAMAGE, minimum, maximum, CONST_ME_MORTAREA)
	if spent > 0 and not alive(target) then
		WITCH.addSouls(player, spent)
	end
	return true
end

-- Frozen Soul (1806): rozbija do 3 dusz - leczenie i Frost wokol.
A[1806] = function(player)
	if WITCH.spendable(player) < 1 then
		return cancel(player, "You have no souls to shatter.")
	end
	local spent = WITCH.spendSouls(player, 3)
	player:addHealth(math.floor(player:getMaxHealth() * WITCH.value(player, 1806, "heal") * spent / 100))
	fx(player:getPosition(), CONST_ME_ICEAREA)
	if not inProtectionZone(player) then
		for _, enemy in ipairs(enemiesAround(player, player:getPosition(), 2)) do
			WITCH.addFrost(player, enemy, spent)
		end
	end
	return true
end

-- Death Coil (1807): smierc + Y% za kazdy Frost celu (zuzywa Frost).
A[1807] = function(player, target)
	local points = WITCH.level(player, 1807)
	local stacks = WITCH.consumeFrost(target)
	local percent = WITCH.value(player, 1807, "damage", points) + stacks * WITCH.value(player, 1807, "perFrost", points)
	local minimum, maximum = WITCH.damage(player, percent, "death")
	shoot(player:getPosition(), target:getPosition(), CONST_ANI_DEATH)
	WITCH.hit(player, target, COMBAT_DEATHDAMAGE, minimum, maximum, CONST_ME_MORTAREA)
	return true
end

-- Tick aury Deathly Chill (co 2 s): +1 Frost wrogom w 2 kratkach.
function WITCH.deathlyChillTick(player)
	for _, enemy in ipairs(enemiesAround(player, player:getPosition(), WITCH.chill.range)) do
		WITCH.addFrost(player, enemy, 1)
	end
	return true
end

-- Soul Harvest (1809): 5x5 wokol, dusza za trafionego (do 3), przez 8 s 2 dusze za zabicie.
A[1809] = function(player)
	local position = player:getPosition()
	local minimum, maximum = WITCH.damage(player, WITCH.value(player, 1809, "damage"), "death")
	local hit = 0
	for _, enemy in ipairs(enemiesAround(player, position, WITCH.harvest.range)) do
		WITCH.hit(player, enemy, COMBAT_DEATHDAMAGE, minimum, maximum, CONST_ME_MORTAREA)
		shoot(enemy:getPosition(), position, CONST_ANI_DEATH)
		hit = hit + 1
	end
	WITCH.setBuff(player, "harvest", WITCH.harvest.windowMs)
	if hit > 0 then
		WITCH.addSouls(player, math.min(WITCH.harvest.maxSouls, hit))
	end
	return true
end

-- Glacial Tomb (1810): 5x5 z celownikiem - zimno i natychmiastowe zamrozenie; zamrozeni pekaja.
A[1810] = function(player, position)
	local points = WITCH.level(player, 1810)
	local minimum, maximum = WITCH.damage(player, WITCH.value(player, 1810, "damage", points), "cold")
	local sMin, sMax = WITCH.damage(player, WITCH.value(player, 1810, "shatter", points), "cold")
	for dx = -WITCH.tomb.range, WITCH.tomb.range do
		for dy = -WITCH.tomb.range, WITCH.tomb.range do
			fx(Position(position.x + dx, position.y + dy, position.z), CONST_ME_ICEAREA)
		end
	end
	for _, enemy in ipairs(enemiesAround(player, position, WITCH.tomb.range)) do
		if WITCH.isFrozen(enemy) then
			WITCH.shatter(enemy)
			WITCH.hit(player, enemy, COMBAT_ICEDAMAGE, sMin, sMax, WITCH.effects.shatter)
		else
			WITCH.hit(player, enemy, COMBAT_ICEDAMAGE, minimum, maximum, CONST_ME_ICEATTACK)
			if alive(enemy) then
				WITCH.freeze(player, enemy)
			end
		end
	end
	return true
end

-- Eternal Lich (1812): buf ostateczny; fala mrozu co 2 s (3x3).
function WITCH.eternalWave(player)
	fx(player:getPosition(), CONST_ME_ICETORNADO)
	for _, enemy in ipairs(enemiesAround(player, player:getPosition(), WITCH.eternal.waveRange)) do
		WITCH.addFrost(player, enemy, 1)
	end
	return true
end

A[1812] = function(player)
	local ms = math.floor(WITCH.value(player, 1812, "duration") * 1000)
	WITCH.setBuff(player, "eternal", ms)
	fx(player:getPosition(), CONST_ME_ICETORNADO)
	tell(player, string.format("You shed your mortal flesh for %d seconds.", math.floor(ms / 1000)))
	buffLoop(player, "eternal", WITCH.eternal.waveMs, WITCH.eternalWave)
	return true
end

-- Aury: przelaczanie w skryptach (bone_armor.lua, dark_shroud.lua, deathly_chill.lua, void_gaze.lua) - tu tylko toggle.
A[1602] = function(player)
	return AURAS.toggle(player, "Bone Armor")
end

A[1702] = function(player)
	return AURAS.toggle(player, "Dark Shroud")
end

-- Void Gaze: kula Pustki strzelajaca pociskami, dzialanie w lib/core/void_orb.lua.
A[1712] = function(player)
	return AURAS.toggle(player, "Void Gaze")
end

A[1808] = function(player)
	if not AURAS.isActive(player, "Deathly Chill") and WITCH.soulsOf(player) < WITCH.souls.reserved then
		return cancel(player, string.format("Deathly Chill binds %d souls.", WITCH.souls.reserved))
	end
	return AURAS.toggle(player, "Deathly Chill")
end

-- ------------------------------------------------------------------
-- Totem Desecrate (lib/core/totems.lua)
-- ------------------------------------------------------------------

function WITCH.defineTotem()
	if not TOTEMS or TOTEMS.kinds["desecrated_gravestone"] then
		return
	end
	TOTEMS.define("desecrated_gravestone", {
		name = "Desecrated Gravestone",
		outfit = {lookTypeEx = 1407}, -- grave stone (items.xml 1407-1409)
		durationMs = 9000,
		intervalMs = 1500,
		lifePercent = 25,
		group = "desecrate",
		limit = function()
			return 1
		end,
		effect = CONST_ME_MORTAREA,
		onTick = function(totem, owner)
			WITCH.spawnMinion(owner, "crawler", totem:getPosition(), {percent = WITCH.value(owner, 1610, "burst")})
		end,
		onRemove = function(totem)
			for _, pos in ipairs(tilesAround(totem:getPosition(), 3)) do
				WITCH.addBonePile(pos)
			end
		end,
	})
end
WITCH.defineTotem()

-- ------------------------------------------------------------------
-- Pasywy i petla co sekunde (Abyssal Mantle)
-- ------------------------------------------------------------------

function WITCH.passiveTick(playerId)
	local player = Player(playerId)
	if not player or WITCH.points(player, 1705) < 1 then
		state().passiveLoop[playerId] = nil
		state().mantle[playerId] = nil
		return
	end
	local active = WITCH.decayNearby(player, WITCH.mantleRange)
	state().mantle[playerId] = active or nil
	if active and player:getHealth() < player:getMaxHealth() then
		local heal = math.floor(player:getMaxHealth() * WITCH.value(player, 1705, "regen", WITCH.points(player, 1705)) / 100)
		if heal > 0 then
			player:addHealth(heal)
		end
	end
	addEvent(WITCH.passiveTick, 1000, playerId)
end

function WITCH.refresh(player)
	local id = player:getId()
	if WITCH.points(player, 1705) >= 1 and not state().passiveLoop[id] then
		state().passiveLoop[id] = true
		addEvent(WITCH.passiveTick, 1000, id)
	end
end

function WITCH.phylacteryReady(player)
	return WITCH.points(player, 1805) >= 1 and (state().phylactery[player:getId()] or 0) <= now()
end

-- ------------------------------------------------------------------
-- Haki (PROFESSION_SPELLS): obrazenia zadane i otrzymane, smierc potworow
-- ------------------------------------------------------------------

local function prune()
	local t = now()
	if t - state().lastPrune < WITCH.pruneMs then
		return
	end
	state().lastPrune = t
	for _, name in ipairs({"hexes", "decay", "frost", "bonds", "rot", "hits", "watched"}) do
		local map = state()[name]
		for id in pairs(map) do
			if not Creature(id) then
				map[id] = nil
			end
		end
	end
end

function WITCH.forgetCreature(id)
	for _, name in ipairs({"hexes", "decay", "frost", "bonds", "rot", "hits", "watched"}) do
		state()[name][id] = nil
	end
end

function WITCH.onDealDamage(player, target, primary, primaryType, secondary, secondaryType, origin, source)
	prune()
	local id = target:getId()
	if wildMonster(target) then
		WITCH.watch(target)
		if WITCH.branch(player) == "lich" then
			local hits = state().hits[id] or {}
			hits[player:getId()] = now()
			state().hits[id] = hits
		end
	end
	local function factorFor(combatType)
		local factor = 1
		local vulnerability = WITCH.hexOf(target, "vulnerability", player:getId())
		if vulnerability then
			factor = factor * (1 + WITCH.value(player, 1704, "resist") * WITCH.hexFactor(vulnerability, target) / 100)
		end
		if combatType == COMBAT_ICEDAMAGE then
			factor = factor * (1 + WITCH.passive(player, 1811, "cold") / 100)
		end
		if (combatType == COMBAT_ICEDAMAGE or combatType == COMBAT_DEATHDAMAGE) and WITCH.buffActive(player, "eternal") then
			factor = factor * (1 + WITCH.value(player, 1812, "damage") / 100)
		end
		return factor
	end
	if primary > 0 then
		primary = primary * factorFor(primaryType)
	end
	if secondary > 0 then
		secondary = secondary * factorFor(secondaryType)
	end
	-- Bond of Agony: dzieli trafienia, nie tiki Decay (te sie nie rozchodza).
	if not WITCH.sharing and origin ~= ORIGIN_CONDITION then
		WITCH.shareDamage(player, target, primary + secondary, primaryType)
	end
	return primary, primaryType, secondary, secondaryType
end

function WITCH.onTakeDamage(player, attacker, primary, primaryType, secondary, secondaryType, origin)
	local id = player:getId()
	local enemy = attacker ~= nil and attacker:getId() ~= id and PROFESSION_SPELLS.isEnemy(player, attacker, true)
	if enemy and WITCH.isFrozen(attacker) then
		return 0, primaryType, 0, secondaryType
	end
	local factor = 1
	if enemy then
		local frailty = WITCH.hexOf(attacker, "frailty", id)
		if frailty then
			factor = factor * math.max(0, 1 - WITCH.value(player, 1702, "frailty") * WITCH.hexFactor(frailty, attacker) / 100)
		end
		if AURAS and AURAS.isActive(player, "Dark Shroud") then
			WITCH.applyHex(player, attacker, "frailty")
		end
		local hex = WITCH.hexOf(attacker, "hex", id)
		if hex and now() - (state().rot[attacker:getId()] or 0) >= WITCH.hex.rotIntervalMs then
			state().rot[attacker:getId()] = now()
			WITCH.applyDecay(player, attacker, WITCH.average(player, WITCH.value(player, 1703, "rot"), "death") * WITCH.hexFactor(hex, attacker))
		end
		if AURAS and AURAS.isActive(player, "Deathly Chill") and WITCH.frostStacks(attacker) > 0 then
			factor = factor * (1 - WITCH.value(player, 1808, "reduction") / 100)
		end
	end
	if origin == ORIGIN_CONDITION and state().mantle[id] then
		factor = factor * (1 - WITCH.passive(player, 1705, "dot") / 100)
	end
	primary, secondary = primary * factor, secondary * factor

	if origin ~= ORIGIN_CONDITION and primary + secondary > 0 then
		local absorbed = WITCH.wardAbsorb(player, primary + secondary)
		if absorbed > 0 then
			primary, secondary = reduce(primary, secondary, absorbed)
		end
	end
	local total = primary + secondary
	if total > 0 then
		local passed = WITCH.absorbLayers(player, total)
		if passed < total then
			primary, secondary = reduce(primary, secondary, total - passed)
		end
	end

	-- Smiertelny cios: Eternal Lich (dusza zamiast zycia), potem Phylactery (3 dusze).
	total = primary + secondary
	if total > 0 and total >= player:getHealth() then
		if WITCH.buffActive(player, "eternal") and WITCH.spendSouls(player, 1) == 1 then
			fx(player:getPosition(), WITCH.effects.soul)
			tell(player, "A soul takes the blow for you.")
			return 0, primaryType, 0, secondaryType
		end
		if WITCH.phylacteryReady(player) and WITCH.spendable(player) >= WITCH.phylactery.souls then
			local points = WITCH.points(player, 1805)
			WITCH.spendSouls(player, WITCH.phylactery.souls)
			state().phylactery[id] = now() + math.floor(WITCH.value(player, 1805, "recharge", points) * 1000)
			local keep = math.max(1, math.floor(player:getMaxHealth() * WITCH.value(player, 1805, "life", points) / 100))
			local health = player:getHealth()
			for _, near in ipairs(enemiesAround(player, player:getPosition(), WITCH.phylactery.freezeRange)) do
				WITCH.freeze(player, near)
			end
			fx(player:getPosition(), WITCH.effects.shatter)
			tell(player, "Your phylactery shatters - you cheat death.")
			if health < keep then
				addEvent(function()
					local p = Player(id)
					if p and p:getHealth() > 0 and p:getHealth() < keep then
						p:addHealth(keep - p:getHealth())
					end
				end, 0)
				return 0, primaryType, 0, secondaryType
			end
			return health - keep, primaryType, 0, secondaryType
		end
	end
	return primary, primaryType, secondary, secondaryType
end

-- Smierc potwora z WitchDeath: zwloki (gdy Necromancer w 7 kratkach), Lord of the Dead, dusze Licha,
-- Profane Bloom, sprzatanie stanu.
function WITCH.onCreatureDeath(creature)
	local id = creature:getId()
	if not wildMonster(creature) then
		WITCH.forgetCreature(id)
		return true
	end
	local position = copyPosition(creature:getPosition())
	local t = now()
	local necromancer, raised = false, false
	for _, spectator in ipairs(Game.getSpectators(position, false, true, WITCH.corpse.recordRange, WITCH.corpse.recordRange,
			WITCH.corpse.recordRange, WITCH.corpse.recordRange) or {}) do
		local player = spectator:getPlayer()
		if player and WITCH.isWitch(player) and WITCH.branch(player) == "necromancer" then
			necromancer = true
			if not raised and WITCH.buffActive(player, "lord") and distance(player:getPosition(), position) <= WITCH.lordRange then
				raised = WITCH.spawnMinion(player, "skeleton", position, {percent = WITCH.value(player, 1601, "hit"), extra = true}) ~= nil
			end
		end
	end
	if necromancer and not raised then
		WITCH.addCorpse(position, creature:getOutfit(), creature:getMaxHealth(), false, creature:getName())
	end
	for playerId, time in pairs(state().hits[id] or {}) do
		local player = Player(playerId)
		if player and t - time <= WITCH.souls.windowMs and distance(player:getPosition(), position) <= WITCH.souls.range
				and WITCH.branch(player) == "lich" then
			WITCH.addSouls(player, WITCH.soulsForKill(player, creature))
		end
	end
	WITCH.bloom(creature)
	WITCH.forgetCreature(id)
	return true
end

function WITCH.forget(playerId)
	WITCH.dropMinions(playerId)
	state().minionLoop[playerId] = nil
	state().layers[playerId] = nil
	state().souls[playerId] = nil
	state().wards[playerId] = nil
	state().buffs[playerId] = nil
	state().mantle[playerId] = nil
	state().phylactery[playerId] = nil
end

PROFESSION_SPELLS.register({
	key = WITCH.key,
	vocations = WITCH.vocations,
	refresh = WITCH.refresh,
	onDealDamage = WITCH.onDealDamage,
	onTakeDamage = WITCH.onTakeDamage,
	forget = WITCH.forget,
})
