-- Czary przelaczane (aury).
--
-- Gracz wypowiada slowa raz i aura zostaje wlaczona: co tick robi swoje (u Holy Aura
-- to obrazenia wokol postaci), zdejmuje troche many i ciagnie za postacia kolko
-- czastek. Te same slowa drugi raz ja gasza.
--
-- Stan zyje wylacznie w pamieci procesu - po restarcie serwera i po wylogowaniu
-- aura jest zgaszona, tak samo jak ladowanie czaru w casting.lua. Nic nie siedzi
-- w storage, wiec nie ma czego czyscic po padzie.
--
-- Uzycie w skrypcie czaru:
--
--   AURAS.register({
--       name = "Holy Aura",
--       tick = 1000,
--       mana = 12,
--       particle = "holy_aura",
--       onTick = function(player)
--           return combat:execute(player, Variant(player:getPosition()))
--       end
--   })
--
--   function onCastSpell(creature, variant)
--       local player = creature:getPlayer()
--       if not player then
--           return false
--       end
--       return AURAS.toggle(player, "Holy Aura")
--   end
--
-- Czastki id a przez PARTICLES (opcode 70), wiec aura nie potrzebuje wlasnego opcodu.

-- /reload global wykonuje ten plik ponownie, ale NIE wczytuje skryptow czarow, ktore
-- rejestruja aury (AURAS.register w spells/scripts/...). Definicje i aktywne aury
-- musza wiec przezyc: inaczej aura gasla bez pakietu stop i nie dawala sie wlaczyc
-- do restartu serwera ("nie znam aury").
local previousAuras = rawget(_G, "AURAS")

AURAS = {
	-- Domyslny odstep miedzy przebiegami aury.
	tick = 1000,
	-- Zasieg pakietu z czastkami. Efekt czepia sie stwora, a klient zna stwory
	-- tylko w granicach swojego widoku (Map::maxClientViewportX/Y = 15x10 kratek) -
	-- dalej nie ma go do czego przyczepic, wiec nie ma po co wysylac.
	viewRangeX = 15,
	viewRangeY = 10,
	notEnoughManaMessage = "You do not have enough mana.",
	-- %s = nazwa czaru
	protectionZoneOffMessage = "Your %s fades in the protection zone.",
	protectionZoneOnMessage = "You cannot use %s in a protection zone.",
	-- Lista wlaczonych aur dla paska cooldownow klienta (modules/game_cooldown):
	-- {auras = {{id = <spellid>, name = <nazwa>}, ...}}. Ikona czaru stoi na pasku,
	-- dopoki aura trwa. Zawsze pelna lista, wiec zgubiony pakiet naprawia nastepny.
	opcode = 75,
}

-- [nazwa czaru] = spellid z spells.xml albo false (czar bez wpisu, np. aura pomocnicza)
local spellIds = {}

local function spellIdOf(name)
	local id = spellIds[name]
	if id == nil then
		id = false
		if type(Spell) == "function" or type(Spell) == "table" then
			local ok, spell = pcall(Spell, name)
			if ok and spell then
				id = spell:id()
			end
		end
		spellIds[name] = id
	end
	return id
end

--- Wysyla graczowi liste jego wlaczonych aur (pasek cooldownow pokazuje ich ikony).
function AURAS.sendActive(player)
	-- atrapy z tests/ nie maja json ani pakietow
	if not json or not player.sendExtendedOpcode then
		return
	end
	local list = {}
	for name in pairs(AURAS.active[player:getId()] or {}) do
		local id = spellIdOf(name)
		if id then
			list[#list + 1] = {id = id, name = name}
		end
	end
	table.sort(list, function(a, b) return a.id < b.id end)
	player:sendExtendedOpcode(AURAS.opcode, json.encode({auras = list}))
end

-- [nazwa czaru] = konfiguracja
AURAS.definitions = type(previousAuras) == "table" and previousAuras.definitions or {}

-- [playerId] = {[nazwa czaru] = state}
AURAS.active = type(previousAuras) == "table" and previousAuras.active or {}

--- Konfiguracja aury. Pola:
---   name       nazwa czaru z spells.xml (klucz dla toggle/isActive)
---   tick       odstep miedzy przebiegami w ms (domyslnie AURAS.tick)
---   mana       ile many schodzi na przebieg (0 = za darmo)
---   particle   nazwa efektu z biblioteki klienta (modules/game_particles/effects.lua)
---   onTick     function(player) - wlasciwe dzialanie aury; false gasi aure
---   (strefa ochronna: od 24.11.2026 kazda aura gasnie w PZ i nie da sie jej tam wlaczyc -
---    prosba usera; dawne pole pauseInProtectionZone nie ma juz znaczenia)
---   runeEffect id efektu runicznego (lib/core/runeeffects.lua), ktory postac nosi, dopoki aura trwa;
---              zaklada go lib/core/rune_override.lua, po zgaszeniu wraca wlasny efekt gracza
---   messageOn / messageOff komunikaty dla gracza
function AURAS.register(config)
	assert(type(config) == "table" and config.name, "AURAS.register: brak nazwy czaru")
	AURAS.definitions[config.name] = config
	return config
end

local function inProtectionZone(player)
	local tile = player:getTile()
	return tile ~= nil and tile:hasFlag(TILESTATE_PROTECTIONZONE)
end

local function definitionOf(name)
	local definition = AURAS.definitions[name]
	if not definition then
		print(string.format("[auras] nie znam aury \"%s\" - sprawdz AURAS.register", tostring(name)))
	end
	return definition
end

--- Tag czastek jest jeden na aure I na postac: klient trzyma efekty w tablicy po
--- tagu, wiec wspolny tag kasowalby aure sasiada stojacego obok.
local function particleTag(name, playerId)
	return string.format("aura:%s:%d", name, playerId)
end

--- Dosyla czastki tym, ktorzy weszli w pole widzenia juz po wlaczeniu aury, i
--- gasi je tym, ktorzy odeszli. Zasieg aury (15x10, jedno pietro) jest wezszy niz
--- to, co klient naprawde widzi (skrajna kolumna/wiersz, sasiednie pietra), wiec
--- "wypadl z listy" nie znaczy "postac zniknela mu z mapy" - bez jawnego stop efekt
--- zostawal u takiego widza na stale. Po powrocie dostaje start jeszcze raz.
local function refreshParticles(player, state)
	local definition = state.definition
	if not definition.particle then
		return
	end

	local spectators = Game.getSpectators(player:getPosition(), false, true,
		AURAS.viewRangeX, AURAS.viewRangeX, AURAS.viewRangeY, AURAS.viewRangeY)

	local present = {}
	for _, spectator in ipairs(spectators) do
		local viewerId = spectator:getId()
		present[viewerId] = true
		if not state.viewers[viewerId] then
			state.viewers[viewerId] = true
			PARTICLES.playOnCreature(player, definition.particle,
				{tag = state.tag, target = spectator})
		end
	end

	for viewerId in pairs(state.viewers) do
		if not present[viewerId] then
			state.viewers[viewerId] = nil
			local viewer = Player(viewerId)
			if viewer then
				PARTICLES.stop(state.tag, viewer, nil, true)
			end
		end
	end
end

--- Gasi czastki u wszystkich, ktorzy je dostali.
local function clearParticles(state)
	if not state.definition.particle then
		return
	end
	for viewerId in pairs(state.viewers) do
		local viewer = Player(viewerId)
		if viewer then
			-- Twardo: kolko aury to jedna czastka o godzinnym zyciu, wiec miekkie
			-- gaszenie (sam koniec emisji) zostawiloby ja na ekranie na godzine,
			-- a klient zapomnialby tag - kazde kolejne wlaczenie dokladaloby nowe kolko.
			PARTICLES.stop(state.tag, viewer, nil, true)
		end
	end
	state.viewers = {}
end

local function forget(playerId, name)
	local auras = AURAS.active[playerId]
	if not auras then
		return nil
	end

	local state = auras[name]
	if not state then
		return nil
	end

	auras[name] = nil
	if next(auras) == nil then
		AURAS.active[playerId] = nil
	end
	if state.event then
		stopEvent(state.event)
		state.event = nil
	end
	return state
end

function AURAS.isActive(player, name)
	local auras = AURAS.active[player:getId()]
	return auras ~= nil and auras[name] ~= nil
end

--- Gasi aure: czastki znikaja, przebiegi sie koncza. "message" nil = bez komunikatu.
function AURAS.disable(player, name, message)
	local state = forget(player:getId(), name)
	if not state then
		return false
	end

	clearParticles(state)
	if message then
		player:sendTextMessage(MESSAGE_STATUS_SMALL, message)
	end
	if state.definition.onStop then
		state.definition.onStop(player)
	end
	if state.definition.runeEffect and RUNE_OVERRIDE then
		RUNE_OVERRIDE.clear(player, "aura:" .. name)
	end
	AURAS.sendActive(player)
	return true
end

local tick

--- Wlacza aure. Zwraca false, gdy nie ma z czego jej utrzymac.
function AURAS.enable(player, name)
	local definition = definitionOf(name)
	if not definition then
		return false
	end
	if AURAS.isActive(player, name) then
		return false
	end
	if inProtectionZone(player) then
		player:sendTextMessage(MESSAGE_STATUS_SMALL, string.format(AURAS.protectionZoneOnMessage, name))
		player:getPosition():sendMagicEffect(CONST_ME_POFF)
		return false
	end

	local cost = definition.mana or 0
	if cost > 0 and player:getMana() < cost then
		player:sendTextMessage(MESSAGE_STATUS_SMALL, AURAS.notEnoughManaMessage)
		player:getPosition():sendMagicEffect(CONST_ME_POFF)
		return false
	end

	local playerId = player:getId()
	local state = {
		name = name,
		definition = definition,
		tag = particleTag(name, playerId),
		viewers = {}
	}

	AURAS.active[playerId] = AURAS.active[playerId] or {}
	AURAS.active[playerId][name] = state

	if definition.messageOn then
		player:sendTextMessage(MESSAGE_STATUS_SMALL, definition.messageOn)
	end
	if definition.onStart then
		definition.onStart(player)
	end
	if definition.runeEffect and RUNE_OVERRIDE then
		RUNE_OVERRIDE.set(player, "aura:" .. name, definition.runeEffect)
	end
	AURAS.sendActive(player)

	-- Pierwszy przebieg od razu: gracz ma widziec, ze cos sie stalo, jeszcze zanim
	-- minie pelen tick.
	tick(playerId, name)
	return true
end

--- Przelacza aure. Zwraca to, co ma oddac onCastSpell: true = czar poszedl
--- (silnik zdejmie mane z spells.xml i nalozy cooldown).
function AURAS.toggle(player, name)
	if AURAS.isActive(player, name) then
		local definition = AURAS.definitions[name]
		return AURAS.disable(player, name, definition and definition.messageOff)
	end
	return AURAS.enable(player, name)
end

--- Zapomina wszystkie aury gracza bez komunikatow i bez pakietow - dla gracza,
--- ktorego juz nie ma (wylogowanie, smierc). Czastki gasna u niego razem z sesja,
--- a u reszty razem z postacia zdjeta z mapy.
function AURAS.clear(playerId)
	local auras = AURAS.active[playerId]
	if not auras then
		return false
	end

	for name in pairs(auras) do
		forget(playerId, name)
	end
	AURAS.active[playerId] = nil
	if RUNE_OVERRIDE then
		RUNE_OVERRIDE.forget(playerId)
	end
	return true
end

--- Gasi wszystkie aury gracza, ktory nadal jest w grze (czastki tez).
function AURAS.stopAll(player, message)
	local auras = AURAS.active[player:getId()]
	if not auras then
		return false
	end

	local names = {}
	for name in pairs(auras) do
		names[#names + 1] = name
	end
	for _, name in ipairs(names) do
		AURAS.disable(player, name, message)
	end
	return true
end

tick = function(playerId, name)
	local auras = AURAS.active[playerId]
	local state = auras and auras[name]
	if not state then
		return
	end

	local player = Player(playerId)
	if not player then
		-- gracz wyszedl z gry: nie ma komu wysylac pakietow ani czego zdejmowac
		AURAS.clear(playerId)
		return
	end
	if player:getHealth() <= 0 then
		AURAS.disable(player, name)
		return
	end

	local definition = state.definition
	-- zmiana outfitu w oknie Outfits zdejmuje nieodblokowany efekt runiczny - wraca przy ticku
	if definition.runeEffect and RUNE_OVERRIDE then
		RUNE_OVERRIDE.apply(player)
	end
	-- strefa ochronna gasi kazda aure (najpozniej po jednym ticku od wejscia)
	if inProtectionZone(player) then
		AURAS.disable(player, name, string.format(AURAS.protectionZoneOffMessage, name))
		return
	end

	local cost = definition.mana or 0
	if cost > 0 then
		if player:getMana() < cost then
			AURAS.disable(player, name, AURAS.notEnoughManaMessage)
			return
		end
		player:addMana(-cost)
		player:addManaSpent(cost)
	end

	if definition.onTick and definition.onTick(player) == false then
		AURAS.disable(player, name, definition.messageOff)
		return
	end

	refreshParticles(player, state)
	state.event = addEvent(tick, definition.tick or AURAS.tick, playerId, name)
end
