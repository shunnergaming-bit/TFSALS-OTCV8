-- Blokady przejsc a czary przenoszace postac (audyt 26.11.2026, znalezisko 12-02).
--
-- Straznicy (lib/core/wolf_guard.lua, gate_guards.lua) pilnuja przejsc zdarzeniem "stepin":
-- gracz, ktory STANIE na pilnowanej kratce, wraca tam, skad przyszedl. Czar, ktory przenosi
-- postac o kilka kratek (Blink, Heroic Leap, szarze, Swift Stride, Grand Illusion, Intervene),
-- ladowal od razu za blokada i zadna kratka go nie widziala.
--
-- Ten plik zamyka te droge w jednym miejscu: owija creature:teleportTo i odmawia przeniesienia
-- gracza, gdy odcinek "skad - dokad" przecina pilnowana kratke, ktorej gracz nie moze minac.
-- Dzieki temu nie trzeba pamietac o blokadach w kazdym czarze (takze w tych, ktore dopiero
-- powstana). Dotyczy tylko graczy, tylko tego samego pietra i tylko krotkich przeniesien
-- (GATES.maxDistance) - teleport do swiatyni, wyjscie z dungeonu czy /goto ida jak dotad.
--
-- Zalozenie: pilnowane kratki tworza linie przez CALA szerokosc przejscia (sciany po bokach).
-- Wtedy kazda droga z jednej strony na druga przecina te linie. Blokada, ktora zostawia wolna
-- kratke obok, nie zatrzyma ani pieszego, ani czaru.
--
-- Najpewniejsza blokada to nadal przeszkoda na mapie (drzwi, krata): zatrzymuje tez wzrok.

local previousGates = rawget(_G, "GATES")

GATES = {
	-- Najdluzsze przeniesienie, ktore jeszcze sprawdzamy (kratki). Celownik czarow siega 7.
	maxDistance = 12,
	-- "x:y:z" -> {mayPass = function(player), message = tekst}
	tiles = {},
	-- oryginalne creature:teleportTo z silnika; przezywa /reload global, zeby nie owijac dwa razy
	rawTeleportTo = type(previousGates) == "table" and previousGates.rawTeleportTo or nil,
}

local function tileKey(x, y, z)
	return x .. ":" .. y .. ":" .. z
end

-- Zbiera pilnowane kratki ze wszystkich straznikow. Wolane przy wczytaniu pliku.
function GATES.rebuild()
	GATES.tiles = {}
	if WOLF_GUARD then
		for _, tile in ipairs(WOLF_GUARD.gate) do
			GATES.tiles[tileKey(tile.x, tile.y, tile.z)] = {
				mayPass = function(player) return WOLF_GUARD.mayPass(player) end,
				message = WOLF_GUARD.blockedMessage,
			}
		end
	end
	if GATE_GUARDS then
		for _, guard in pairs(GATE_GUARDS.list) do
			for _, tile in ipairs(guard.tiles) do
				GATES.tiles[tileKey(tile.x, tile.y, tile.z)] = {
					mayPass = function(player) return GATE_GUARDS.mayPass(player, guard) end,
					message = guard.blockedMessage,
				}
			end
		end
	end
end

-- Komunikat blokady, gdy przeniesienie gracza z `from` na `to` przecina pilnowana kratke,
-- ktorej ten gracz nie moze minac; nil, gdy wolno. Kratka `to` tez sie liczy, `from` nie.
function GATES.blocked(player, from, to)
	if not from or not to or from.z ~= to.z then
		return nil
	end
	local dx, dy = to.x - from.x, to.y - from.y
	local steps = math.max(math.abs(dx), math.abs(dy))
	if steps == 0 or steps > GATES.maxDistance then
		return nil
	end
	-- Zejscie z pilnowanej kratki jest zawsze dozwolone: gracz stoi na niej tylko przez chwile,
	-- w trakcie zdarzenia "stepin", ktore wlasnie odsyla go z powrotem.
	if GATES.tiles[tileKey(from.x, from.y, from.z)] then
		return nil
	end
	-- Kratki na odcinku, po jednej na kazdy krok wzdluz dluzszej osi. Linia pilnowanych kratek
	-- przez cala szerokosc przejscia jest przy tym zawsze trafiona.
	for i = 1, steps do
		local x = from.x + math.floor(dx * i / steps + 0.5)
		local y = from.y + math.floor(dy * i / steps + 0.5)
		local gate = GATES.tiles[tileKey(x, y, from.z)]
		if gate and not gate.mayPass(player) then
			return gate.message
		end
	end
	return nil
end

-- Sprawdzenie dla creature:teleportTo. Tylko gracze; wszystko inne przechodzi bez pytania.
function GATES.check(creature, position)
	if type(position) ~= "table" and type(position) ~= "userdata" then
		return nil
	end
	local player = creature.getPlayer and creature:getPlayer()
	if not player then
		return nil
	end
	return GATES.blocked(player, player:getPosition(), position)
end

GATES.rebuild()

-- Owiniecie creature:teleportTo. Blad w sprawdzeniu nigdy nie zatrzymuje teleportu (pcall):
-- w najgorszym razie blokada nie zadziala, ale wyjscie z dungeonu czy powrot do swiatyni tak.
if type(Creature) == "table" or type(Creature) == "userdata" then
	if not GATES.rawTeleportTo and Creature.teleportTo then
		GATES.rawTeleportTo = Creature.teleportTo
	end
	if GATES.rawTeleportTo then
		function Creature.teleportTo(self, position, ...)
			local ok, message = pcall(GATES.check, self, position)
			if ok and message then
				local player = self:getPlayer()
				if player then
					player:sendCancelMessage(message)
				end
				return false
			end
			return GATES.rawTeleportTo(self, position, ...)
		end
	end
end
