-- Totemy: wspolny system czarow profesji (notes/28-czary-profesji.md, "Wspolne systemy").
--
-- Totem = nieruchome przywolanie gracza (potwor "Totem" z data/scripts/monsters/totems.lua,
-- speed 0, bez wlasnych atakow), stawiane na kratce, z zyciem liczonym od wlasciciela, czasem
-- zycia, limitem na gracza i akcja co tick. Potwory atakuja totem jak kazde przywolanie gracza
-- (moze przyjmowac ciosy i prowokowac). Co totem ROBI, opisuje rodzaj (kind) - kazda podklasa
-- definiuje wlasne rodzaje w swoim module:
--
--   TOTEMS.define("searing", {
--     name = "Searing Totem",               -- nazwa nad totemem i w battle liscie
--     outfit = {lookTypeEx = 2066},         -- wyglad (lookType albo lookTypeEx = item)
--     durationMs = 20000, intervalMs = 1000,
--     lifePercent = 30,                      -- % maksymalnego zycia wlasciciela
--     group = "chieftain",                  -- wspolny limit dla rodzajow z jednej grupy
--     limit = function(owner) return 1 end, -- ile totemow grupy naraz (nowy zastepuje najstarszy)
--     onPlace = function(totem, owner, entry) end,
--     onTick = function(totem, owner, entry) end,   -- akcja co intervalMs
--     onRemove = function(totem, owner, entry, reason) end,
--     effect = CONST_ME_MAGIC_GREEN,         -- efekt postawienia; removeEffect (+ removeEffectOffset = {x, y}) - znikania
--   })
--   local totem = TOTEMS.place(player, "searing", position, {any = "data"})
--
-- Totem trafia przez TOTEMS.strike/strikeArea - obrazenia ida od wlasciciela (PvP, exp, haki
-- onDealDamage z source = totem: TOTEMS.striking). Odejscie wlasciciela (inne pietro albo dalej
-- niz leashRange), wylogowanie i smierc usuwaja jego totemy.

local previous = rawget(_G, "TOTEMS")

TOTEMS = {
	monsterName = "Totem",
	leashRange = 12,
	defaultDurationMs = 20000,
	defaultIntervalMs = 1000,
	defaultLifePercent = 30,
	kinds = type(previous) == "table" and previous.kinds or {},
	-- [id wlasciciela] = { {cid, kind, group, placed, expires, data}, ... } w kolejnosci postawienia
	byOwner = type(previous) == "table" and previous.byOwner or {},
	striking = nil,
}

local function now()
	return os.mtime()
end

function TOTEMS.define(key, kind)
	kind.key = key
	TOTEMS.kinds[key] = kind
	return kind
end

local function ownerId(owner)
	return type(owner) == "number" and owner or owner:getId()
end

-- Zywe totemy wlasciciela (martwe i wygasle znikaja z listy po drodze).
function TOTEMS.list(owner, filter)
	local id = ownerId(owner)
	local entries = TOTEMS.byOwner[id]
	if not entries then
		return {}
	end
	local alive, result = {}, {}
	for _, entry in ipairs(entries) do
		local creature = Creature(entry.cid)
		if creature then
			alive[#alive + 1] = entry
			if not filter or entry.kind == filter or entry.group == filter then
				result[#result + 1] = entry
			end
		end
	end
	TOTEMS.byOwner[id] = #alive > 0 and alive or nil
	return result
end

function TOTEMS.count(owner, filter)
	return #TOTEMS.list(owner, filter)
end

function TOTEMS.creature(entry)
	return entry and Creature(entry.cid) or nil
end

-- Najblizszy totem wlasciciela w zasiegu od pozycji (domyslnie od wlasciciela).
function TOTEMS.nearest(owner, range, filter, position)
	position = position or owner:getPosition()
	local best, bestDistance
	for _, entry in ipairs(TOTEMS.list(owner, filter)) do
		local creature = Creature(entry.cid)
		local pos = creature and creature:getPosition()
		if pos and pos.z == position.z then
			local distance = math.max(math.abs(pos.x - position.x), math.abs(pos.y - position.y))
			if distance <= (range or TOTEMS.leashRange) and (not bestDistance or distance < bestDistance) then
				best, bestDistance = entry, distance
			end
		end
	end
	return best, bestDistance
end

function TOTEMS.entryOf(creature)
	if not creature then
		return nil
	end
	local master = creature:getMaster()
	if not master then
		return nil
	end
	for _, entry in ipairs(TOTEMS.byOwner[master:getId()] or {}) do
		if entry.cid == creature:getId() then
			return entry
		end
	end
	return nil
end

function TOTEMS.isTotem(creature)
	return TOTEMS.entryOf(creature) ~= nil
end

function TOTEMS.remove(entry, reason)
	if not entry or entry.removed then
		return
	end
	entry.removed = true
	local creature = Creature(entry.cid)
	local kind = TOTEMS.kinds[entry.kind]
	local owner = Player(entry.owner)
	if creature then
		if kind and kind.onRemove then
			local ok, err = pcall(kind.onRemove, creature, owner, entry, reason or "removed")
			if not ok then
				print("[TOTEMS] onRemove " .. entry.kind .. ": " .. tostring(err))
			end
		end
		-- removeEffect / removeEffectOffset: wlasny efekt znikania rodzaju (np. chowanie sie Dark Totem)
		local where = creature:getPosition()
		local shift = kind and kind.removeEffectOffset
		if shift then
			where = Position(where.x + shift.x, where.y + shift.y, where.z)
		end
		where:sendMagicEffect(kind and kind.removeEffect or CONST_ME_POFF)
		creature:remove()
	end
	local entries = TOTEMS.byOwner[entry.owner]
	if entries then
		for i = #entries, 1, -1 do
			if entries[i] == entry then
				table.remove(entries, i)
			end
		end
		if #entries == 0 then
			TOTEMS.byOwner[entry.owner] = nil
		end
	end
end

function TOTEMS.clear(owner, reason)
	local id = ownerId(owner)
	local entries = TOTEMS.byOwner[id]
	if not entries then
		return
	end
	for i = #entries, 1, -1 do
		TOTEMS.remove(entries[i], reason or "cleared")
	end
	TOTEMS.byOwner[id] = nil
end

local function tick(cid)
	local creature = Creature(cid)
	if not creature then
		return
	end
	local entry = TOTEMS.entryOf(creature)
	if not entry or entry.removed then
		creature:remove()
		return
	end
	local owner = Player(entry.owner)
	if not owner then
		TOTEMS.remove(entry, "owner")
		return
	end
	if now() >= entry.expires then
		TOTEMS.remove(entry, "expired")
		return
	end
	local a, b = owner:getPosition(), creature:getPosition()
	if a.z ~= b.z or math.max(math.abs(a.x - b.x), math.abs(a.y - b.y)) > TOTEMS.leashRange then
		TOTEMS.remove(entry, "leash")
		return
	end
	local kind = TOTEMS.kinds[entry.kind]
	if kind and kind.onTick then
		local ok, err = pcall(kind.onTick, creature, owner, entry)
		if not ok then
			print("[TOTEMS] onTick " .. entry.kind .. ": " .. tostring(err))
		end
	end
	if Creature(cid) and not entry.removed then
		addEvent(tick, entry.interval, cid)
	end
end

-- Stawia totem rodzaju key na pozycji. Zwraca (potwor, wpis) albo (nil, tekst bledu dla gracza).
function TOTEMS.place(owner, key, position, data)
	local kind = TOTEMS.kinds[key]
	if not kind then
		return nil, "Unknown totem."
	end
	local tile = Tile(position)
	if not tile or tile:hasFlag(TILESTATE_PROTECTIONZONE) then
		return nil, "You cannot place a totem there."
	end
	local group = kind.group or key
	local limit = kind.limit and kind.limit(owner) or 1

	local monster = Game.createMonster(TOTEMS.monsterName, position, false, false)
	if not monster then
		return nil, "There is not enough room for a totem."
	end
	-- Limit dopiero po udanym postawieniu: brak miejsca nie moze zabrac starego totemu.
	local existing = TOTEMS.list(owner, group)
	while #existing >= math.max(1, limit) do
		TOTEMS.remove(existing[1], "replaced")
		table.remove(existing, 1)
	end
	monster:setMaster(owner)
	if monster.rename then
		local name = kind.name or "Totem"
		monster:rename(name, "a " .. name:lower())
	end
	if kind.outfit then
		monster:setOutfit(kind.outfit)
	end
	local lifePercent = kind.lifePercent or TOTEMS.defaultLifePercent
	if type(lifePercent) == "function" then
		lifePercent = lifePercent(owner)
	end
	local health = math.max(1, math.floor(owner:getMaxHealth() * lifePercent / 100))
	monster:setMaxHealth(health)
	monster:addHealth(health)

	local duration = kind.durationMs or TOTEMS.defaultDurationMs
	if type(duration) == "function" then
		duration = duration(owner)
	end
	local entry = {
		cid = monster:getId(), owner = owner:getId(), kind = key, group = group,
		placed = now(), expires = now() + duration,
		interval = kind.intervalMs or TOTEMS.defaultIntervalMs, data = data or {},
	}
	local entries = TOTEMS.byOwner[entry.owner] or {}
	entries[#entries + 1] = entry
	TOTEMS.byOwner[entry.owner] = entries

	position:sendMagicEffect(kind.effect or CONST_ME_MAGIC_GREEN)
	if kind.onPlace then
		local ok, err = pcall(kind.onPlace, monster, owner, entry)
		if not ok then
			print("[TOTEMS] onPlace " .. key .. ": " .. tostring(err))
		end
	end
	addEvent(tick, entry.interval, entry.cid)
	return monster, entry
end

-- Trafienie od totemu: obrazenia od wlasciciela, a haki onDealDamage widza totem jako source.
-- min i max ujemne (jak doTargetCombat).
function TOTEMS.strike(totem, owner, target, combatType, minimum, maximum, effect, distanceEffect)
	if distanceEffect then
		totem:getPosition():sendDistanceEffect(target:getPosition(), distanceEffect)
	end
	TOTEMS.striking = totem
	local ok, err = pcall(doTargetCombat, owner:getId(), target, combatType, minimum, maximum, effect or CONST_ME_NONE, ORIGIN_SPELL)
	TOTEMS.striking = nil
	if not ok then
		print("[TOTEMS] strike: " .. tostring(err))
	end
end

-- Trafia wszystkich wrogow w promieniu od totemu; zwraca liczbe trafionych.
function TOTEMS.strikeArea(totem, owner, radius, combatType, minimum, maximum, effect)
	local hit = 0
	for _, enemy in ipairs(PROFESSION_SPELLS.enemiesAround(owner, totem:getPosition(), radius, radius)) do
		TOTEMS.strike(totem, owner, enemy, combatType, minimum, maximum, effect)
		hit = hit + 1
	end
	return hit
end

-- Najblizszy wrog w zasiegu totemu (do strzalow).
function TOTEMS.nearestEnemy(totem, owner, range)
	local position = totem:getPosition()
	local best, bestDistance
	for _, enemy in ipairs(PROFESSION_SPELLS.enemiesAround(owner, position, range, range)) do
		local pos = enemy:getPosition()
		local distance = math.max(math.abs(pos.x - position.x), math.abs(pos.y - position.y))
		if (not bestDistance or distance < bestDistance) and position:isSightClear(pos) then
			best, bestDistance = enemy, distance
		end
	end
	return best
end
