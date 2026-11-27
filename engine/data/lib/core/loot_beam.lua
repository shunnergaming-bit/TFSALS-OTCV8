-- Blysk rzadkosci na zwlokach (notes/23-efekty-honey.md, sekcja "Efekty w kolorach rzadkosci").
--
-- Gdy potwor zrzuci przedmiot o rzadkosci co najmniej LOOT_BEAM.minTier albo mape dungeonu,
-- na jego zwlokach przez LOOT_BEAM.duration pulsuje pierscien w kolorze tej rzadkosci albo
-- motywu mapy (efekty RARITY_EFFECTS, 3097-3111). Gdy wypadnie i przedmiot, i mapa, pulsy
-- ida na zmiane w obu kolorach. Dla przedmiotow liczy sie najwyzsza rzadkosc z calego zrzutu.
--
-- Efekt magiczny trwa 0,8 s i klient nie umie go zatrzymac na kratce, wiec serwer wysyla go
-- od nowa co LOOT_BEAM.interval. Nie ma zadnego stanu po stronie klienta: kto podejdzie
-- pozniej, zobaczy nastepny puls, a po czasie efekt po prostu przestaje byc wysylany.
--
-- Wolane z SCRAP.dropMonsterLoot (lib/core/scrap.lua), juz po wylosowaniu rzadkosci.
-- Test (GOD): /lootbeam <stopien 0-5 | corrupted | nazwa motywu mapy>.

LOOT_BEAM = {
	duration = 30000, -- ms
	interval = 800,   -- ms; dlugosc animacji efektu (8 klatek po 100 ms)
	-- Najnizsza rzadkosc przedmiotu, ktora daje blysk. 1 = RARITY.MAGIC: przy Common (0)
	-- swiecilyby prawie kazde zwloki. Mapy dungeonow daja blysk zawsze.
	minTier = 1,
}

-- addEvent dostaje same liczby (pulapka z notes/10-pulapki.md); 0 = brak efektu
local function pulse(x, y, z, itemEffect, mapEffect, endsAt, turn)
	if os.mtime() >= endsAt then
		return
	end
	local effect = itemEffect
	if mapEffect ~= 0 and (itemEffect == 0 or turn % 2 == 1) then
		effect = mapEffect
	end
	Position(x, y, z):sendMagicEffect(effect)
	addEvent(pulse, LOOT_BEAM.interval, x, y, z, itemEffect, mapEffect, endsAt, turn + 1)
end

-- Efekty dla zrzutu: (efekt najwyzszej rzadkosci przedmiotu albo 0, efekt mapy albo 0).
function LOOT_BEAM.effectsFor(items)
	if not RARITY_EFFECTS then
		return 0, 0
	end
	local best, mapEffect = -1, 0
	for _, item in ipairs(items) do
		if DUNGEON and DUNGEON.isMap(item) then
			mapEffect = RARITY_EFFECTS.map[item:getId()] or mapEffect
		else
			local tier = RARITY.of(item)
			if tier > best then
				best = tier
			end
		end
	end
	local itemEffect = best >= LOOT_BEAM.minTier and RARITY_EFFECTS.item[best] or 0
	return itemEffect, mapEffect
end

-- Uruchamia pulsowanie podanych efektow na kratce (0 = brak). false, gdy nie ma czego pokazac.
function LOOT_BEAM.startEffects(position, itemEffect, mapEffect)
	if itemEffect == 0 and mapEffect == 0 then
		return false
	end
	pulse(position.x, position.y, position.z, itemEffect, mapEffect, os.mtime() + LOOT_BEAM.duration, 0)
	return true
end

function LOOT_BEAM.start(position, items)
	local itemEffect, mapEffect = LOOT_BEAM.effectsFor(items)
	return LOOT_BEAM.startEffects(position, itemEffect, mapEffect)
end
