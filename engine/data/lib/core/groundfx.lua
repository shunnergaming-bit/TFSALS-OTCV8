-- Efekty na ziemi i celownik czarow (notes/24-efekty-runiczne.md). Klient: modules/game_groundfx, opcode 73.
--
-- Trzy rzeczy, ktorych zwykly efekt magiczny nie umie:
--   * efekty PRZYPIETE do kafli - rysowane pod postaciami i przedmiotami, barwione, trwaja do
--     odwolania (strefy sztandarow). Klient trzyma je w Tile::m_bottomEffects (nowy exe);
--     starszy exe po prostu ich nie pokazuje.
--   * jednorazowe efekty barwione,
--   * celownik: serwer prosi o wskazanie kratki, klient pokazuje pierscien zasiegu przy kursorze
--     i odsyla pozycje klikniecia.
--
-- Wiadomosci do klienta (JSON, krotkie klucze - ida co sekunde do kazdego widza):
--   {a="replace", o=wlasciciel, e=efekt, c="#rrggbb", d=1, lp=1, ox=, oy=, z=, l={x1,y1,x2,y2,...}}
--       na kazdej kratce z listy: usun efekty tego wlasciciela i postaw efekt od nowa
--       (animacja startuje od poczatku). d = rysuj najnizej, lp = animacja w kolko.
--   {a="clear", o=wlasciciel, z=, l={x1,y1,...}}
--   {a="fx", e=efekt, c=, ox=, oy=, z=, l={x1,y1,...}}   jednorazowy efekt barwiony (nad wszystkim)
--   {a="aim", s=klucz, size=srednica w kratkach}
-- Od klienta:
--   {a="aim", s=klucz, x=, y=, z=}  albo  {a="aim", s=klucz, cancel=true}
--
-- "Wlasciciel" to liczba wybrana przez skrypt (GROUND_FX.newOwner) - po niej klient wie, co sprzatac.

local previous = rawget(_G, "GROUND_FX")

GROUND_FX = {
	opcode = 73,
	viewRangeX = 17, -- widok klienta to 32x22 kratki; te same liczby co w casting.lua
	viewRangeY = 12,
	aimTimeout = 12,      -- sekundy na wskazanie kratki
	maxAimDistance = 7,   -- kratki od gracza
	maxTilesPerMessage = 120,
	protectionZoneMessage = "This action is not permitted in a protection zone.",
}

-- [id gracza] = {key = , expires = os.time(), callback = function(player, position)}
GROUND_FX.pendingAim = type(previous) == "table" and previous.pendingAim or {}
GROUND_FX.ownerCounter = type(previous) == "table" and previous.ownerCounter or 0

-- Kolejny wolny numer wlasciciela (1..2^30, potem od nowa). count = ile numerow z rzedu zarezerwowac.
function GROUND_FX.newOwner(count)
	local first = GROUND_FX.ownerCounter + 1
	GROUND_FX.ownerCounter = (GROUND_FX.ownerCounter + (count or 1)) % 1073741824
	return first
end

function GROUND_FX.viewers(position)
	return Game.getSpectators(position, false, true, GROUND_FX.viewRangeX, GROUND_FX.viewRangeX,
		GROUND_FX.viewRangeY, GROUND_FX.viewRangeY)
end

-- positions: lista Position (ta sama podloga). message: tabela z polami wspolnymi (a, o, e, c, ...).
local function sendTiles(players, message, positions)
	if #positions == 0 or #players == 0 then
		return
	end
	message.z = positions[1].z
	local index = 1
	while index <= #positions do
		local flat = {}
		local last = math.min(#positions, index + GROUND_FX.maxTilesPerMessage - 1)
		for i = index, last do
			flat[#flat + 1] = positions[i].x
			flat[#flat + 1] = positions[i].y
		end
		message.l = flat
		local text = json.encode(message)
		for _, player in ipairs(players) do
			player:sendExtendedOpcode(GROUND_FX.opcode, text)
		end
		index = last + 1
	end
end

-- options: {color = "#rrggbb", deep = true, loop = false, offsetX = 0, offsetY = 0}
function GROUND_FX.replace(players, owner, effect, positions, options)
	options = options or {}
	sendTiles(players, {a = "replace", o = owner, e = effect, c = options.color,
		d = options.deep and 1 or 0, lp = options.loop and 1 or 0,
		ox = options.offsetX or 0, oy = options.offsetY or 0}, positions)
end

function GROUND_FX.clear(players, owner, positions)
	sendTiles(players, {a = "clear", o = owner}, positions)
end

function GROUND_FX.effect(players, effect, positions, options)
	options = options or {}
	sendTiles(players, {a = "fx", e = effect, c = options.color,
		ox = options.offsetX or 0, oy = options.offsetY or 0}, positions)
end

-- Prosi gracza o wskazanie kratki. callback(player, position) dostaje pozycje juz sprawdzona
-- (ta sama podloga, zasieg, linia wzroku, kratka z podloga); przy anulowaniu nie jest wolany.
local function inProtectionZone(player)
	local tile = player:getTile()
	return tile ~= nil and tile:hasFlag(TILESTATE_PROTECTIONZONE)
end

function GROUND_FX.requestAim(player, key, size, callback)
	-- fromProtectionZone: czar rzucony w strefie ochronnej (silnik wpuszcza tam tylko czary
	-- nieagresywne) wolno w niej tez wycelowac; patrz handleOpcode
	GROUND_FX.pendingAim[player:getId()] = {key = key, expires = os.time() + GROUND_FX.aimTimeout, callback = callback,
		fromProtectionZone = inProtectionZone(player)}
	player:sendExtendedOpcode(GROUND_FX.opcode, json.encode({a = "aim", s = key, size = size}))
end

local function coordinate(value, max)
	return type(value) == "number" and value >= 0 and value <= max and value == math.floor(value)
end

function GROUND_FX.handleOpcode(player, buffer)
	if #buffer > 256 then
		return
	end
	local ok, request = pcall(json.decode, buffer)
	if not ok or type(request) ~= "table" or request.a ~= "aim" then
		return
	end

	local playerId = player:getId()
	local pending = GROUND_FX.pendingAim[playerId]
	if not pending or pending.key ~= request.s then
		return
	end
	GROUND_FX.pendingAim[playerId] = nil
	if request.cancel or os.time() > pending.expires then
		return
	end
	if not coordinate(request.x, 65535) or not coordinate(request.y, 65535) or not coordinate(request.z, 15) then
		return
	end

	-- Miedzy rzuceniem a kliknieciem mija do 12 s: czar rzucony poza strefa ochronna dalo sie
	-- "dokonczyc" juz z jej wnetrza i razic potwory na zewnatrz, stojac bezpiecznie (audyt 26.11.2026,
	-- znaleziska 07-05, 08-03, 09-05, 09-07, 10-04). Sprawdzenie jest tutaj, zeby zaden czar
	-- z celownikiem nie musial o nim pamietac.
	if not pending.fromProtectionZone and inProtectionZone(player) then
		player:sendCancelMessage(GROUND_FX.protectionZoneMessage)
		return
	end

	local origin = player:getPosition()
	local target = Position(request.x, request.y, request.z)
	if target.z ~= origin.z
		or math.max(math.abs(target.x - origin.x), math.abs(target.y - origin.y)) > GROUND_FX.maxAimDistance then
		player:sendCancelMessage("That spot is too far away.")
		return
	end
	local tile = Tile(target)
	if not tile or not tile:getGround() or tile:hasProperty(CONST_PROP_BLOCKSOLID) then
		player:sendCancelMessage("You cannot place it there.")
		return
	end
	if not origin:isSightClear(target) then
		player:sendCancelMessage("You cannot see that spot.")
		return
	end
	pending.callback(player, target)
end
