-- Mroczny totem: wspolne dzialanie czaru Dark Totem Occultisty (id 1706, lib/core/spells_witch.lua)
-- i czaru testowego "dark totem test" (spells/scripts/attack/dark_totem.lua).
-- Prosby usera 24.11.2026 ("zrob totem, ktory stoi jakis czas i wyglada jak ten z efektu (koniec
-- 2551 - poczatek 2550), z efektami chowania i wstawania totemu"; potem: Despair -> Dark Totem),
-- opis: notes/08-czary.md.
--
-- Na wskazanej kratce totem wstaje (efekt 2551, 15 klatek po 100 ms), potem stoi DURATION ms jako
-- totem wspolnego systemu (lib/core/totems.lua) i co TICK ms bije najblizszego wroga w zasiegu,
-- a na koniec chowa sie (efekt 2550). Zniszczony przez potwory znika bez chowania.
--
-- Stojacy totem to przedmiot 60238 "dark totem" (client/custom-items.json): kafelki ostatniej
-- klatki efektu 2551, wiec przejscie efekt -> totem -> efekt jest plynne. Efekty 2550/2551 (4x4)
-- maja podstawe totemu kratke w lewo i w gore od swojej kratki - stad EFFECT_ANCHOR.

DARK_TOTEM = DARK_TOTEM or {}

local OUTFIT_ITEM = 60238
local RISE_EFFECT = 2551
local HIDE_EFFECT = 2550
local EFFECT_ANCHOR = {x = 1, y = 1}
local RISE_TIME = 1400          -- ms od startu efektu wstawania do pojawienia sie totemu (ostatnia klatka)
local DURATION = 15000          -- ms stania
local TICK = 1000               -- ms miedzy atakami
local RANGE = 5                 -- zasieg ataku totemu w kratkach
local LIFE_PERCENT = 30         -- zycie totemu w % maksymalnego zycia wlasciciela
local DAMAGE_TYPE = COMBAT_DEATHDAMAGE
local SHOT_EFFECT = CONST_ANI_DEATH
local HIT_EFFECT = CONST_ME_MORTAREA

DARK_TOTEM.durationMs = DURATION
DARK_TOTEM.range = RANGE
DARK_TOTEM.cannotPlace = "You cannot place a totem there."

-- Rodzaj totemu (raz na kind). damage(owner) zwraca przedzial obrazen death jednego ataku
-- (wartosci ujemne); kazdy rodzaj ma wlasny limit 1 na gracza.
function DARK_TOTEM.define(kind, damage)
	if TOTEMS.kinds[kind] then
		return
	end
	TOTEMS.define(kind, {
		name = "Dark Totem",
		outfit = {lookTypeEx = OUTFIT_ITEM},
		durationMs = DURATION,
		intervalMs = TICK,
		lifePercent = LIFE_PERCENT,
		group = kind,
		limit = function() return 1 end,
		effect = CONST_ME_NONE,             -- wstawanie gra wczesniej (RISE_EFFECT), przy postawieniu nic
		removeEffect = HIDE_EFFECT,
		removeEffectOffset = EFFECT_ANCHOR,
		onTick = function(totem, owner)
			local target = TOTEMS.nearestEnemy(totem, owner, RANGE)
			if not target then
				return
			end
			local minimum, maximum = damage(owner)
			minimum = math.min(-1, minimum)
			maximum = math.min(minimum, maximum)
			TOTEMS.strike(totem, owner, target, DAMAGE_TYPE, minimum, maximum, HIT_EFFECT, SHOT_EFFECT)
		end,
	})
end

local function place(playerId, kind, position)
	local player = Player(playerId)
	if not player then
		return
	end
	local totem, reason = TOTEMS.place(player, kind, position)
	if not totem then
		player:sendCancelMessage(reason or DARK_TOTEM.cannotPlace)
	end
end

-- Totem rodzaju kind wstaje na kratce position. false, gdy na tej kratce nie moze stanac.
function DARK_TOTEM.raise(caster, kind, position)
	local tile = Tile(position)
	if not tile or tile:hasFlag(TILESTATE_PROTECTIONZONE) then
		return false
	end
	Position(position.x + EFFECT_ANCHOR.x, position.y + EFFECT_ANCHOR.y, position.z):sendMagicEffect(RISE_EFFECT)
	addEvent(place, RISE_TIME, caster:getId(), kind, Position(position.x, position.y, position.z))
	return true
end
