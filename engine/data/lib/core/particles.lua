-- Efekty czastek po stronie serwera.
--
-- Klient (modules/game_particles) ma wlasny silnik czastek i biblioteke gotowych
-- efektow; serwer tylko mowi "zagraj ten efekt tutaj". Cala praca dzieje sie u
-- gracza, wiec pakiet jest maly i leci raz - nie ma zadnego odliczania w petli.
--
-- Uzycie w czarze:
--
--   PARTICLES.playAt(variant:getPosition(), "fire_burst")
--   PARTICLES.playOnCreature(creature, "heal_sparkles")
--   PARTICLES.playOnCreature(player, "fire_aura", {loop = true, tag = "burning"})
--   PARTICLES.stop("burning", player)
--   PARTICLES.stop("aura", player, nil, true)  -- twarde: czastki gina od razu
--
-- Nazwy efektow: client/otcv8-dev-master/modules/game_particles/effects.lua.
-- Klient, ktory nie zna nazwy, po prostu nic nie zrobi (wpis w logu klienta).
--
-- Zajete opcody: 60 skillpoints, 61 itemtooltip, 62 creed, 63 lootlabels,
-- 64 energy shield, 65 rarity, 66 casting, 67 dialogi questow, 68, 69 tytuly,
-- 70 czastki.

PARTICLES = {
	opcode = 70,
	-- Ile kratek wokol efektu dostaje pakiet. Widok klienta to 32x22 kratki,
	-- wiec z zapasem - te same liczby, co przy cast barach.
	viewRangeX = 17,
	viewRangeY = 12,
}

--- Wysyla gotowy pakiet do jednego gracza.
local function sendTo(player, payload)
	if not player or not player:isPlayer() then
		return false
	end
	player:sendExtendedOpcode(PARTICLES.opcode, json.encode(payload))
	return true
end

--- Wysyla pakiet wszystkim graczom, ktorzy widza dana kratke.
local function broadcast(position, payload, options)
	options = options or {}
	if options.target then
		return sendTo(options.target, payload)
	end

	local rangeX = options.rangeX or PARTICLES.viewRangeX
	local rangeY = options.rangeY or PARTICLES.viewRangeY
	local spectators = Game.getSpectators(position, false, true, rangeX, rangeX, rangeY, rangeY)
	if #spectators == 0 then
		return false
	end

	local message = json.encode(payload)
	for _, spectator in ipairs(spectators) do
		spectator:sendExtendedOpcode(PARTICLES.opcode, message)
	end
	return true
end

--- Wspolne pola pakietu: petla, czas emisji, tag do gaszenia.
local function withOptions(payload, options)
	if not options then
		return payload
	end
	if options.loop then payload.loop = true end
	if options.duration then payload.duration = options.duration end
	if options.tag then payload.tag = options.tag end
	return payload
end

--- Efekt na kratce. Zostaje tam, gdzie zostal puszczony.
function PARTICLES.playAt(position, effect, options)
	if not position or not effect then
		return false
	end
	return broadcast(position, withOptions({
		effect = effect,
		pos = {x = position.x, y = position.y, z = position.z},
	}, options), options)
end

--- Efekt na stworze - idzie za nim, takze gdy chodzi.
function PARTICLES.playOnCreature(creature, effect, options)
	if not creature or not effect then
		return false
	end
	return broadcast(creature:getPosition(), withOptions({
		effect = effect,
		id = creature:getId(),
	}, options), options)
end

--- Efekt lecacy z kratki na kratke: smuga za pociskiem, pelzajacy ogien.
--- travel to czas przelotu w ms.
--- Opcje dodatkowe: fromCreature / toCreature (konce lotu ida za stworami) oraz
--- fromOffset / toOffset = {x, y} w pikselach mapy wzgledem srodka kratki.
function PARTICLES.playPath(from, to, travel, effect, options)
	if not from or not to or not effect then
		return false
	end
	local payload = withOptions({
		effect = effect,
		from = {x = from.x, y = from.y, z = from.z},
		to = {x = to.x, y = to.y, z = to.z},
		travel = travel or 500,
	}, options)
	if options then
		-- Konce lotu przypiete do stworow: pocisk wychodzi z idacej postaci i goni cel.
		-- Kratki from/to zostaja w pakiecie na wypadek, gdyby klient nie znal stwora.
		if options.fromCreature then payload.fromId = options.fromCreature:getId() end
		if options.toCreature then payload.toId = options.toCreature:getId() end
		payload.fromOffset = options.fromOffset
		payload.toOffset = options.toOffset
	end
	return broadcast(from, payload, options)
end

--- Gasi efekt puszczony z tagiem (petle: aura, plonaca postac).
--- target = konkretny gracz; bez niego pakiet leci do widzow spod position.
---
--- hard = true zabija czastki od razu. Bez tego emiter tylko przestaje wypuszczac
--- nowe, a te, ktore juz sa, dozywaja swojego - przy efekcie stojacym na jednej
--- czastce o bardzo dlugim zyciu (aura_ring, holy_aura) znaczy to "nie gasnie wcale".
function PARTICLES.stop(tag, target, position, hard)
	local payload = {action = "stop", tag = tag}
	if hard then
		payload.hard = true
	end
	if target then
		return sendTo(target, payload)
	end
	if not position then
		return false
	end
	return broadcast(position, payload, {})
end

--- Gasi wszystko u jednego gracza (np. po smierci).
function PARTICLES.stopAll(player)
	return sendTo(player, {action = "stop", all = true, hard = true})
end
