-- Whirlwind (Berserker, id 307) - wir przez 2 s: 4 trafienia co 0.5 s we wszystkich wrogow wokol
-- (3x3 wokol aktualnej pozycji - mozna isc), X% obrazen broni kazde, 15% szansy na krwawienie.
-- Na czas wiru postac nosi efekt runiczny MARAUDER.whirlwind.runeEffect (lib/core/rune_override.lua;
-- to nie aura, wiec czar zaklada i zdejmuje go sam), potem wraca wlasny efekt gracza.
local SPELL_ID = 307
local RUNE_KEY = "Whirlwind"

local function stopEffect(playerId)
	local player = Player(playerId)
	if player then
		RUNE_OVERRIDE.clear(player, RUNE_KEY)
	else
		RUNE_OVERRIDE.forget(playerId)
	end
end

local function spin(playerId, left)
	local player = Player(playerId)
	if not player then
		return
	end
	local config = MARAUDER.whirlwind
	local minimum, maximum = MARAUDER.damage(player, SPELL_ID, "physical")
	local hit = MARAUDER.hitTiles(player, MARAUDER.square(player:getPosition(), config.radius), COMBAT_PHYSICALDAMAGE,
		minimum, maximum, nil)
	player:getPosition():sendMagicEffect(CONST_ME_HITAREA)
	for _, enemy in ipairs(hit) do
		if math.random(100) <= config.bleedChance then
			MARAUDER.bleed(player, enemy, MARAUDER.averageHit(minimum, maximum))
		end
	end
	if left > 1 then
		addEvent(spin, config.intervalMs, playerId, left - 1)
	end
end

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	local config = MARAUDER.whirlwind
	RUNE_OVERRIDE.set(player, RUNE_KEY, config.runeEffect)
	addEvent(stopEffect, config.hits * config.intervalMs, player:getId())
	spin(player:getId(), config.hits)
	return true
end
