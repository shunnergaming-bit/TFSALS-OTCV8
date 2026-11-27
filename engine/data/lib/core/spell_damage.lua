-- Shared offensive spell base. Individual spell effectiveness can be tuned later.
SPELL_DAMAGE = {pointsPerPercent = 5, unarmedMin = 1, unarmedMax = 7}

local function matches(weaponType, stat)
	if stat == "intelligence" then
		return weaponType == WEAPON_WAND
	elseif stat == "dexterity" then
		return weaponType == WEAPON_DISTANCE
	end
	return weaponType == WEAPON_SWORD or weaponType == WEAPON_CLUB or weaponType == WEAPON_AXE
end

-- Zywiol czaru -> klucz modu z drzewka. Czar bez podanego zywiolu (albo z takim,
-- ktorego drzewko nie zna) korzysta wylacznie z ogolnego spellIncrease.
SPELL_DAMAGE.elementMods = {
	fire = "fireIncrease",
	cold = "coldIncrease",
	lightning = "lightningIncrease",
	poison = "poisonIncrease",
	holy = "holyIncrease",
	death = "deathIncrease",
	-- Czary fizyczne to u nas odpowiednik umiejetnosci ataku z PoE, wiec biora
	-- procenty obrazen fizycznych zamiast osobnego zywiolu.
	physical = "physicalIncrease",
}

function SPELL_DAMAGE.range(player, stat, element)
	assert(stat == "strength" or stat == "dexterity" or stat == "intelligence", "Unknown spell stat")
	local minimum, maximum = SPELL_DAMAGE.unarmedMin, SPELL_DAMAGE.unarmedMax
	for _, slot in ipairs({CONST_SLOT_LEFT, CONST_SLOT_RIGHT}) do
		local weapon = player:getSlotItem(slot)
		if weapon and matches(weapon:getType():getWeaponType(), stat) then
			minimum, maximum = weapon:getAttackMin(), weapon:getAttackMax()

			break
		end
	end

	local points
	if stat == "intelligence" then
		points = player:getMagicLevel()
	else
		points = player:getEffectiveSkillLevel(stat == "dexterity" and SKILL_DISTANCE or SKILL_MELEE)
	end
	-- Procenty ze statu i z drzewka sumuja sie addytywnie, jak "increased" w PoE.
	local increased = math.floor(math.max(0, points) / SPELL_DAMAGE.pointsPerPercent)
	if CREED and CREED.modsOf then
		local mods = CREED.modsOf(player)
		increased = increased + math.floor(mods.spellIncrease or 0)
		local elementMod = element and SPELL_DAMAGE.elementMods[element]
		if elementMod then
			increased = increased + math.floor(mods[elementMod] or 0)
		end
	end
	local multiplier = 1 + increased / 100
	minimum = math.max(0, minimum)
	maximum = math.max(minimum, maximum)
	return math.floor(minimum * multiplier + 0.5), math.floor(maximum * multiplier + 0.5)
end

function SPELL_DAMAGE.values(player, stat, element)
	local minimum, maximum = SPELL_DAMAGE.range(player, stat, element)
	return -minimum, -maximum
end
