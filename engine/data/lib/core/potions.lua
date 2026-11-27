-- Mikstury jak flaszki z Path of Exile (tfs1098, 21.11.2026).
--
-- Mikstura to trwaly, pojedynczy przedmiot: nie konczy sie, nie stackuje sie i moze miec
-- wlasna rzadkosc oraz afiksy (data/lib/core/rarity_affixes.lua, grupa "flask" -
-- losuja sie przy dropie jak na kazdym innym wyposazeniu).
--
-- Trzy zasady, ktorych pilnuje POTIONS.use:
--   1. Mikstura dziala WYLACZNIE z pola na mikstury (sloty 12 i 14, po bokach butow).
--      Z plecaka albo z ziemi gracz dostaje komunikat i nic sie nie dzieje.
--   2. Kazde pole ma wlasny cooldown (POTIONS.cooldown = 3 s) liczony od udanego lyku.
--      Cooldown nalezy do POLA, nie do sztuki - przelozenie innej mikstury w to samo
--      pole go nie zeruje.
--   3. Mikstura leczy tylko tego, kto ja pije. "Use with" na innym graczu juz nie
--      istnieje (jak w PoE); cel klikniecia jest ignorowany.
--
-- Leczenie leje sie porcjami przez POTIONS.duration (afiksy moga to zmienic), a pelny
-- pasek blokuje lyk - inaczej afiksy "during Potion effect" bylyby darmowym, stalym
-- buffem (mikstury nic nie kosztuja poza cooldownem).
--
-- Klient: modules/game_potions, opcode 74.
--   klient -> serwer  {action = "init"}
--   serwer -> klient  {action = "init", ids = {<client id>, ...}, slots = {12, 14},
--                      cooldowns = {{slot = 12, ms = 1800, total = 3000}, ...}}
--   serwer -> klient  {action = "cooldown", slot = 12, ms = 3000, total = 3000}
-- `ids` to mikstury, ktore klient ma pic od razu po kliknieciu, bez celownika.
--
-- Opis decyzji: notes/25-mikstury-flaszki.md.

POTIONS = {
	opcode = 74,

	-- pola na mikstury w ekwipunku
	slots = {CONST_SLOT_EXTRA1, CONST_SLOT_EXTRA3},

	cooldown = 3000,         -- przerwa miedzy lykami z jednego pola (ms)
	minCooldown = 1000,      -- ponizej tego afiksy cooldownu nie zejda (ms)
	duration = 3000,         -- ile trwa dzialanie mikstury (ms)
	tick = 500,              -- co ile leci porcja leczenia (ms)
	particleInterval = 1000, -- co ile leca czastki (ms)
	lowLifePercent = 35,     -- ponizej tylu % zycia dziala afiks "panicked"
	initInterval = 1000,     -- najczesciej co tyle odpowiadamy na "init" (ms)

	messages = {
		notEquipped = "You must equip this potion in a potion slot to use it.",
		cooldown = "This potion is not ready yet (%.1f s).",
		fullBoth = "You are already at full health and mana.",
		fullHealth = "You are already at full health.",
		fullMana = "You already have full mana.",
		nothingToCure = "You have nothing to cure.",
	},

	-- Mikstury pijalne i krew demona. health / mana = przedzial odnowienia na jeden lyk.
	-- Zadnych wymogow: ograniczen wokacyjnych nie ma (stare listy wskazywaly na Tibiowe
	-- profesje), a wymog poziomu zostal usuniety 22.11.2026 na prosbe wlasciciela -
	-- kazda miksture moze wypic kazdy. Opisy w items.xml tez juz o poziomie nie mowia.
	types = {
		-- Krew demona to nie napoj: zamienia sie w gotowa mikstura, takze w plecaku.
		[6558] = {transform = {7588, 7589}, effect = CONST_ME_DRAWBLOOD},

		[7439] = {buff = "berserk"},
		[7440] = {buff = "mastermind"},
		[7443] = {buff = "bullseye"},
		[8474] = {antidote = true},

		[8704] = {health = {60, 90}},      -- small health potion
		[7618] = {health = {125, 175}},    -- health potion
		[7620] = {mana = {75, 125}},       -- mana potion
		[7588] = {health = {250, 350}},    -- strong health potion
		[7589] = {mana = {115, 185}},      -- strong mana potion
		[7590] = {mana = {150, 250}},      -- great mana potion
		[7591] = {health = {425, 575}},    -- great health potion
		[8472] = {health = {250, 350}, mana = {100, 200}},   -- great spirit potion
		[8473] = {health = {650, 850}},    -- ultimate health potion
		[26029] = {mana = {425, 575}},     -- ultimate mana potion
		[26030] = {health = {410, 580}, mana = {150, 250}},  -- ultimate spirit potion
		[26031] = {health = {875, 1125}},  -- supreme health potion
	},

	-- Buffy z afiksow "during Potion effect". Kazdy ma wlasne subId, zeby nie podmienial
	-- czaru haste, mikstury berserka ani drugiego buffa z innej mikstury.
	buffs = {
		speed = {condition = CONDITION_HASTE, subId = 7401},
		shield = {condition = CONDITION_ATTRIBUTES, subId = 7402, param = CONDITION_PARAM_SKILL_SHIELD},
		melee = {condition = CONDITION_ATTRIBUTES, subId = 7403, param = CONDITION_PARAM_SKILL_MELEE},
		distance = {condition = CONDITION_ATTRIBUTES, subId = 7404, param = CONDITION_PARAM_SKILL_DISTANCE},
		magic = {condition = CONDITION_ATTRIBUTES, subId = 7405, param = CONDITION_PARAM_STAT_MAGICPOINTS},
	},

	-- Stare mikstury z 10-minutowym buffem (bez afiksow, sam cooldown pola).
	-- buffPotionsConsumed = true: lyk zuzywa sztuke (false przywraca zachowanie sprzed 26.11.2026).
	buffPotionsConsumed = true,
	buffPotions = {
		berserk = {
			effect = CONST_ME_MAGIC_RED, text = "You feel stronger.",
			params = {{CONDITION_PARAM_SKILL_MELEE, 5}, {CONDITION_PARAM_SKILL_SHIELD, -10}},
		},
		mastermind = {
			effect = CONST_ME_MAGIC_BLUE, text = "You feel smarter.",
			params = {{CONDITION_PARAM_STAT_MAGICPOINTS, 3}},
		},
		bullseye = {
			effect = CONST_ME_MAGIC_GREEN, text = "You feel more accurate.",
			params = {{CONDITION_PARAM_SKILL_DISTANCE, 5}, {CONDITION_PARAM_SKILL_SHIELD, -10}},
		},
	},
}

local REGEN = {
	health = {combat = COMBAT_HEALING, particle = "heal_sparkles"},
	-- COMBAT_MANADRAIN z dodatnia wartoscia dolewa many - tak to liczy silnik.
	mana = {combat = COMBAT_MANADRAIN, particle = "mana_sparkles"},
}

-- Stan zyje w zmiennej globalnej, zeby `/reload global` (biblioteki wykonuja sie
-- ponownie) nie rozdzielil go na dwie kopie: zdarzenia zaplanowane przed reloadem
-- trzymaja stare funkcje, ale przez te tabele widza ten sam stan co nowy kod.
--   running[id stwora][rodzaj] = przebieg leczenia
--   cooldowns[guid][slot] = {readyAt = os.mtime(), total = ms}
POTIONS_STATE = rawget(_G, "POTIONS_STATE") or {running = {}, cooldowns = {}, lastInit = {}, token = 0}
local state = POTIONS_STATE

-- === rozpoznanie ===

function POTIONS.typeOf(itemId)
	return POTIONS.types[itemId]
end

-- Definicja mikstury odnawiajacej zycie albo mane (tylko takie maja afiksy), albo nil.
function POTIONS.recoveryOf(itemId)
	local potion = POTIONS.types[itemId]
	if potion and (potion.health or potion.mana) then
		return potion
	end
	return nil
end

-- Pole na mikstury, w ktorym siedzi dokladnie ta sztuka, albo nil.
function POTIONS.slotOf(player, item)
	for _, slot in ipairs(POTIONS.slots) do
		if player:getSlotItem(slot) == item then
			return slot
		end
	end
	return nil
end

-- === staty jednej sztuki ===

local function scaleRange(range, percent)
	if not range then
		return nil
	end
	return {
		math.floor(range[1] * (100 + percent) / 100),
		math.floor(range[2] * (100 + percent) / 100),
	}
end

-- Baza mikstury razem z afiksami tej sztuki. Jedyne miejsce, ktore tlumaczy afiksy
-- na liczby - korzysta z niego i lyk, i dymek przedmiotu.
--   health, mana  - przedzialy odnowienia (albo nil)
--   ticks         - na ile porcji rozklada sie odnowienie
--   duration      - ile to trwa (ms); tyle samo trwaja buffy
--   cooldown      - przerwa pola po lyku (ms)
--   instant       - ile % odnowienia wchodzi od razu
--   lowLife       - o ile % wiecej odnawia lyk przy niskim zyciu
--   cures         - nazwy stanow do zdjecia ("POISON" -> CONDITION_POISON)
--   buffs         - lista {kind, value} z POTIONS.buffs
function POTIONS.statsOf(item)
	local potion = item and POTIONS.types[item:getId()]
	if not potion then
		return nil
	end

	local amount, rate, instant, cooldownCut, lowLife = 0, 0, 0, 0, 0
	local cures, buffs = {}, {}
	if RARITY and potion ~= nil and (potion.health or potion.mana) then
		for _, entry in ipairs(RARITY.affixesOf(item)) do
			local affix, value = entry.affix, entry.value
			if affix.flask == "amount" then
				amount = amount + value
			elseif affix.flask == "rate" then
				rate = rate + value
			elseif affix.flask == "instant" then
				instant = instant + value
			elseif affix.flask == "cooldown" then
				cooldownCut = cooldownCut + value
			elseif affix.flask == "lowlife" then
				lowLife = lowLife + value
			elseif affix.flask == "cure" then
				cures[#cures + 1] = affix.cure
			elseif affix.flask == "buff" then
				buffs[#buffs + 1] = {kind = affix.buff, value = value}
			end
		end
	end

	-- Czas dzialania zaokraglamy do pelnych tickow - dymek pokazuje wtedy dokladnie
	-- tyle, ile mikstura naprawde dziala.
	local ticks = math.max(1, math.floor(POTIONS.duration * 100 / (100 + rate) / POTIONS.tick + 0.5))

	return {
		potion = potion,
		health = scaleRange(potion.health, amount),
		mana = scaleRange(potion.mana, amount),
		ticks = ticks,
		duration = ticks * POTIONS.tick,
		cooldown = math.max(POTIONS.minCooldown,
			math.floor(POTIONS.cooldown * (100 - math.min(100, cooldownCut)) / 100)),
		instant = math.min(100, instant),
		lowLife = lowLife,
		cures = cures,
		buffs = buffs,
	}
end

local function seconds(ms)
	return string.format("%.1f s", ms / 1000)
end

-- Wiersze dymka przedmiotu (opcode 61, pole `potion`): odnowienie, czas, cooldown.
-- Wartosci sa juz z afiksami, tak jak Attack broni w tym samym dymku.
function POTIONS.tooltip(item)
	local stats = POTIONS.statsOf(item)
	if not stats or stats.potion.transform then
		return nil
	end

	local rows = {}
	if stats.health then
		rows[#rows + 1] = {label = "Recovers Health", value = stats.health[1] .. " - " .. stats.health[2]}
	end
	if stats.mana then
		rows[#rows + 1] = {label = "Recovers Mana", value = stats.mana[1] .. " - " .. stats.mana[2]}
	end
	if stats.health or stats.mana then
		rows[#rows + 1] = {label = "Recovery Time", value = seconds(stats.duration)}
	end
	rows[#rows + 1] = {label = "Cooldown", value = seconds(stats.cooldown)}

	return {rows = rows, note = "Works only in a potion slot."}
end

-- === cooldown pola ===

local function sendCooldown(player, slot, left, total)
	player:sendExtendedOpcode(POTIONS.opcode, json.encode({
		action = "cooldown", slot = slot, ms = left, total = total,
	}))
end

-- Ile jeszcze milisekund pole jest zablokowane (0 = gotowe).
function POTIONS.cooldownLeft(player, slot)
	local guid = player:getGuid()
	local bySlot = state.cooldowns[guid]
	local entry = bySlot and bySlot[slot]
	if not entry then
		return 0, 0
	end

	local left = entry.readyAt - os.mtime()
	if left <= 0 then
		bySlot[slot] = nil
		if not next(bySlot) then
			state.cooldowns[guid] = nil
		end
		return 0, 0
	end
	return left, entry.total
end

function POTIONS.startCooldown(player, slot, duration)
	local guid = player:getGuid()
	local bySlot = state.cooldowns[guid]
	if not bySlot then
		bySlot = {}
		state.cooldowns[guid] = bySlot
	end
	bySlot[slot] = {readyAt = os.mtime() + duration, total = duration}
	sendCooldown(player, slot, duration, duration)
end

-- === leczenie w czasie ===
--
-- Przebieg trzyma sie w running[id stwora][rodzaj]. Powtorny lyk NIE dokleja sie do
-- poprzedniego: nalewa pule od nowa, ale rytm tickow zostaje nietkniety. Dwa pola to
-- dwa lyki co cooldown, wiec bez tego dwie mikstury zdrowia leczylyby podwojnie.
-- Token pilnuje, by zdarzenia przebiegu zgaszonego razem z postacia nie wskrzesily go.

local function dropRun(creatureId, kind)
	local byKind = state.running[creatureId]
	if not byKind then
		return
	end
	byKind[kind] = nil
	if not next(byKind) then
		state.running[creatureId] = nil
	end
end

--- Przebieg, ktory jeszcze zyje pod tym tokenem, albo nil.
local function liveRun(creatureId, kind, token)
	local byKind = state.running[creatureId]
	local run = byKind and byKind[kind]
	if not run or run.token ~= token then
		return nil
	end
	return run
end

--- Stwor nadal na mapie i zywy - inaczej przebieg gasnie razem z nim.
local function drinkerOf(creatureId, kind)
	local creature = Creature(creatureId)
	if not creature or creature:isRemoved() or creature:getHealth() <= 0 then
		dropRun(creatureId, kind)
		return nil
	end
	return creature
end

local function regenTick(creatureId, kind, token)
	local run = liveRun(creatureId, kind, token)
	if not run then
		return
	end

	local creature = drinkerOf(creatureId, kind)
	if not creature then
		return
	end

	-- Ostatnia porcja bierze reszte z dzielenia: suma tickow ma sie zgadzac
	-- z wylosowana wartoscia co do punktu.
	local portion = run.ticks > 1 and math.floor(run.left / run.ticks) or run.left
	run.left = run.left - portion
	run.ticks = run.ticks - 1

	if portion > 0 then
		doTargetCombat(0, creature, REGEN[kind].combat, portion, portion)
	end

	if run.ticks > 0 then
		addEvent(regenTick, POTIONS.tick, creatureId, kind, token)
	elseif run.bursts <= 0 then
		dropRun(creatureId, kind)
	end
end

local function particleTick(creatureId, kind, token)
	local run = liveRun(creatureId, kind, token)
	if not run then
		return
	end

	local creature = drinkerOf(creatureId, kind)
	if not creature then
		return
	end

	if PARTICLES then
		PARTICLES.playOnCreature(creature, REGEN[kind].particle)
	end
	run.bursts = run.bursts - 1

	if run.bursts > 0 then
		addEvent(particleTick, POTIONS.particleInterval, creatureId, kind, token)
	elseif run.ticks <= 0 then
		dropRun(creatureId, kind)
	end
end

--- Rozlewa `total` punktow zdrowia albo many na `ticks` porcji.
local function startRegen(creature, kind, total, ticks)
	if not total or total <= 0 then
		return
	end

	local bursts = math.max(1, math.ceil(ticks * POTIONS.tick / POTIONS.particleInterval))
	local creatureId = creature:getId()
	local byKind = state.running[creatureId]
	if not byKind then
		byKind = {}
		state.running[creatureId] = byKind
	end

	local run = byKind[kind]
	if run then
		-- Poprzedni lyk jeszcze dziala: dolewamy do niego, a lancuchy zdarzen chodza
		-- dalej swoim rytmem. Wznawiamy tylko ten, ktory zdazyl dobiec.
		local healIdle, particleIdle = run.ticks <= 0, run.bursts <= 0
		-- Lyk nigdy nie ZMNIEJSZA leczenia: slaba mikstura z drugiego pola nie kasuje
		-- reszty mocnej. Ta sama mikstura nalewa od nowa, bo jej pelna wartosc jest
		-- zawsze wieksza od napoczetej reszty.
		if total >= run.left then
			run.left = total
			run.ticks = ticks
		end
		run.bursts = bursts
		if healIdle then
			addEvent(regenTick, POTIONS.tick, creatureId, kind, run.token)
		end
		if particleIdle then
			particleTick(creatureId, kind, run.token)
		end
		return
	end

	state.token = state.token + 1
	byKind[kind] = {
		token = state.token,
		left = total,
		ticks = ticks,
		bursts = bursts,
	}

	-- Czastki od razu (widac, ze lyk poszedl), leczenie od pierwszego ticku.
	particleTick(creatureId, kind, state.token)
	addEvent(regenTick, POTIONS.tick, creatureId, kind, state.token)
end

-- === buffy ===

-- Jeden obiekt Condition na rodzaj buffa: przed kazdym uzyciem ustawiamy czas
-- i wartosc, a creature:addCondition i tak bierze kopie. Tworzenie nowego obiektu
-- przy kazdym lyku zostawialoby je w pamieci do restartu.
local buffConditions = {}
local buffPotionConditions = {}

local function applyBuff(creature, kind, value, duration)
	local def = POTIONS.buffs[kind]
	if not def or value <= 0 then
		return
	end

	local condition = buffConditions[kind]
	if not condition then
		condition = Condition(def.condition)
		condition:setParameter(CONDITION_PARAM_SUBID, def.subId)
		if def.param then
			condition:setParameter(CONDITION_PARAM_BUFF_SPELL, true)
		end
		buffConditions[kind] = condition
	end

	condition:setParameter(CONDITION_PARAM_TICKS, duration)
	if def.param then
		condition:setParameter(def.param, value)
	else
		-- ConditionSpeed liczy przyrost jako baza * a + b; baza predkosci jest stala
		-- (360), wiec a = procent / 100 daje dokladnie "+N% Movement Speed".
		condition:setFormula(value / 100, 0, value / 100, 0)
	end
	creature:addCondition(condition)
end

local function buffPotionCondition(key)
	local condition = buffPotionConditions[key]
	if not condition then
		condition = Condition(CONDITION_ATTRIBUTES)
		condition:setParameter(CONDITION_PARAM_TICKS, 10 * 60 * 1000)
		for _, param in ipairs(POTIONS.buffPotions[key].params) do
			condition:setParameter(param[1], param[2])
		end
		condition:setParameter(CONDITION_PARAM_BUFF_SPELL, true)
		buffPotionConditions[key] = condition
	end
	return condition
end

-- === lyk ===

local function conditionOf(name)
	return name and _G["CONDITION_" .. name] or nil
end

-- Uzycie mikstury (data/actions/scripts/others/potions.lua). Cel klikniecia jest
-- ignorowany - pije zawsze ten, kto ma mikstura w polu.
function POTIONS.use(player, item)
	local potion = POTIONS.types[item:getId()]
	if not potion then
		return false
	end

	-- Krew demona dziala wszedzie i zamienia sie W MIEJSCU (to zawsze jedna sztuka):
	-- tak samo w plecaku, w polu na mikstury i na ziemi, bez wolnego slotu.
	if potion.transform then
		local reward = potion.transform[math.random(#potion.transform)]
		local position = item:getPosition()
		if not item:transform(reward) then
			return false
		end
		position:sendMagicEffect(potion.effect)
		return true
	end

	local slot = POTIONS.slotOf(player, item)
	if not slot then
		player:sendCancelMessage(POTIONS.messages.notEquipped)
		return true
	end

	local left = POTIONS.cooldownLeft(player, slot)
	if left > 0 then
		player:sendCancelMessage(string.format(POTIONS.messages.cooldown, left / 1000))
		return true
	end

	if potion.buff then
		local buff = POTIONS.buffPotions[potion.buff]
		player:addCondition(buffPotionCondition(potion.buff))
		player:say(buff.text, TALKTYPE_MONSTER_SAY)
		player:getPosition():sendMagicEffect(buff.effect)
		POTIONS.startCooldown(player, slot, POTIONS.cooldown)
		-- Te trzy stare mikstury daja buff na 10 minut. Bez zuzycia jedna sztuka w polu byla stalym
		-- bonusem - a zasada "flaszek" zaklada, ze mikstura nic nie kosztuje, wiec nie moze dawac
		-- nic trwalego (notes/25; audyt 26.11.2026, znalezisko 05-02). Zuzywaja sie wiec jak dawniej.
		if POTIONS.buffPotionsConsumed then
			item:remove(1)
		end
		return true
	end

	if potion.antidote then
		player:removeCondition(CONDITION_POISON)
		player:getPosition():sendMagicEffect(CONST_ME_MAGIC_BLUE)
		player:say("Aaaah...", TALKTYPE_MONSTER_SAY)
		POTIONS.startCooldown(player, slot, POTIONS.cooldown)
		return true
	end

	local stats = POTIONS.statsOf(item)

	-- Pelny pasek = mikstura nie idzie. Wyjatek: afiks leczacy stan, ktory gracz
	-- wlasnie ma - wtedy lyk zdejmuje stan, a buffy i tak czekaja na prawdziwe leczenie.
	local needsHealth = stats.health ~= nil and player:getHealth() < player:getMaxHealth()
	local needsMana = stats.mana ~= nil and player:getMana() < player:getMaxMana()
	local curable = {}
	for _, name in ipairs(stats.cures) do
		local condition = conditionOf(name)
		if condition and player:hasCondition(condition) then
			curable[#curable + 1] = condition
		end
	end

	if not needsHealth and not needsMana and #curable == 0 then
		if stats.health and stats.mana then
			player:sendCancelMessage(POTIONS.messages.fullBoth)
		elseif stats.health then
			player:sendCancelMessage(POTIONS.messages.fullHealth)
		else
			player:sendCancelMessage(POTIONS.messages.fullMana)
		end
		return true
	end

	-- Niskie zycie liczymy przed lykiem - po porcji natychmiastowej byloby juz wyzsze.
	local more = 0
	if stats.lowLife > 0 and player:getHealth() * 100 < player:getMaxHealth() * POTIONS.lowLifePercent then
		more = stats.lowLife
	end

	local function pour(kind, range)
		local total = math.floor(math.random(range[1], range[2]) * (100 + more) / 100)
		local instant = math.floor(total * stats.instant / 100)
		if instant > 0 then
			doTargetCombat(0, player, REGEN[kind].combat, instant, instant)
		end
		startRegen(player, kind, total - instant, stats.ticks)
	end

	if needsHealth then
		pour("health", stats.health)
	end
	if needsMana then
		pour("mana", stats.mana)
	end

	for _, condition in ipairs(curable) do
		player:removeCondition(condition)
	end

	if needsHealth or needsMana then
		for _, buff in ipairs(stats.buffs) do
			applyBuff(player, buff.kind, buff.value, stats.duration)
		end
	end

	player:addAchievementProgress("Potion Addict", 100000)
	player:say("Aaaah...", TALKTYPE_MONSTER_SAY)

	-- Mikstura zostaje w calosci; blokuje sie tylko pole, z ktorego poszedl lyk.
	POTIONS.startCooldown(player, slot, stats.cooldown)
	return true
end

-- === klient ===

local directUseIds = nil

-- Client id mikstur, ktore klient pije od razu (bez celownika "use with").
local function clientIds()
	if not directUseIds then
		directUseIds = {}
		for itemId in pairs(POTIONS.types) do
			local clientId = ItemType(itemId):getClientId()
			if clientId and clientId > 0 then
				directUseIds[#directUseIds + 1] = clientId
			end
		end
		table.sort(directUseIds)
	end
	return directUseIds
end

function POTIONS.sendInit(player)
	local cooldowns = {}
	for _, slot in ipairs(POTIONS.slots) do
		local left, total = POTIONS.cooldownLeft(player, slot)
		if left > 0 then
			cooldowns[#cooldowns + 1] = {slot = slot, ms = left, total = total}
		end
	end
	player:sendExtendedOpcode(POTIONS.opcode, json.encode({
		action = "init", ids = clientIds(), slots = POTIONS.slots, cooldowns = cooldowns,
	}))
end

function POTIONS.handleOpcode(player, buffer)
	local ok, request = pcall(json.decode, buffer)
	if not ok or type(request) ~= "table" then
		return
	end

	if request.action == "init" then
		-- Odpowiedz jest tania, ale klient prosi o nia tylko przy wejsciu do gry -
		-- czestsze prosby to nie jest zwykly klient.
		local guid, now = player:getGuid(), os.mtime()
		local last = state.lastInit[guid]
		if last and now - last < POTIONS.initInterval then
			return
		end
		state.lastInit[guid] = now
		POTIONS.sendInit(player)
	end
end
