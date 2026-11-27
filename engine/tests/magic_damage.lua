-- Test wiersza Magic Damage w oknie Character (SKILL_POINTS.magicDamage + Player.getSkillPointsState)
-- na atrapach. Sprawdza, ze okno pokazuje dokladnie te liczby, ktore biora prawdziwe
-- skrypty czarow Intelligence (data/spells/scripts/attack/*.lua przez SPELL_DAMAGE).
-- Uruchamianie z katalogu serwera:  lua5.4 tests/magic_damage.lua
--
-- Wiersz Physical Damage przy rozdzce liczy silnik (Player::getAttackValue w src/player.cpp),
-- wiec tu jest tylko atrapa - to sprawdza sie w grze.

-- === atrapy silnika ===
WEAPON_NONE, WEAPON_SWORD, WEAPON_CLUB, WEAPON_AXE, WEAPON_SHIELD, WEAPON_DISTANCE, WEAPON_WAND, WEAPON_AMMO = 0, 1, 2, 3, 4, 5, 6, 7
CONST_SLOT_HEAD, CONST_SLOT_RIGHT, CONST_SLOT_LEFT, CONST_SLOT_AMMO, CONST_SLOT_BELT, CONST_SLOT_LAST = 1, 5, 6, 10, 15, 15
SKILL_ATTACKSPEED, SKILL_MELEE, SKILL_SWORD, SKILL_AXE, SKILL_DISTANCE, SKILL_SHIELD, SKILL_FISHING, SKILL_MAGLEVEL =
	0, 1, 2, 3, 4, 5, 6, 7
PlayerStorageKeys = {vitality = 30048, spirit = 30045, skillPoints = 1, skillPointsLevel = 2,
	skillPointsRefund = 3, skillPointsRebase = 4}
json = {encode = function() return "{}" end}

-- Combat() w skryptach czarow: kazda metoda nic nie robi, getTargets zwraca jeden cel.
Combat = function()
	return setmetatable({getTargets = function() return {{isPlayer = function() return false end}} end},
		{__index = function() return function() end end})
end

Player = {}

local function weapon(weaponType, minimum, maximum)
	return {
		getType = function() return {getWeaponType = function() return weaponType end} end,
		getAttackMin = function() return minimum end,
		getAttackMax = function() return maximum end,
	}
end

local ROD = weapon(WEAPON_WAND, 55, 75)          -- underworld rod z items.xml
local SWORD = weapon(WEAPON_SWORD, 20, 30)

local function zero() return 0 end
local engine = {
	getSlotItem = function(self, slot) return self.slots[slot] end,
	getMagicLevel = function(self) return self.int end,
	getBaseMagicLevel = function(self) return self.int end,
	getSkillLevel = function(self, skill) return self.skills[skill] or 0 end,
	getEffectiveSkillLevel = function(self, skill) return self.skills[skill] or 0 end,
	getStorageValue = function() return -1 end,
	getVocation = function() return {getName = function() return "Sorcerer" end} end,
	getCondition = function() return nil end,
	getResistances = function() return nil end,
	getArmorValue = function() return 0, 0 end,
	isPlayer = function() return true end,
	-- atrapa silnika: przedzial fizyczny podaje test
	getAttackValue = function(self) return self.physical[2] end,
	getAttackMinValue = function(self) return self.physical[1] end,
	addDamageCondition = function(self, _, _, _, damage) self.dots[#self.dots + 1] = damage end,
}

local function fakePlayer(options)
	local p = {slots = {}, skills = {}, int = options.int or 0, physical = options.physical or {1, 7}, dots = {}}
	p.slots[options.slot or CONST_SLOT_LEFT] = options.weapon
	return setmetatable(p, {__index = function(_, key) return Player[key] or engine[key] or zero end})
end

-- drzewko Fate: procenty czarow i zywiolow ustawia test
local fate = {}
CREED = {modsOf = function() return fate end}

dofile('data/lib/core/spell_damage.lua')
dofile('data/lib/core/skillpoints.lua')

local passed, failed = 0, 0
local function check(label, condition)
	if condition then
		passed = passed + 1
	else
		failed = failed + 1
		print('BLAD: ' .. label)
	end
end

local function window(player)
	local state = player:getSkillPointsState()
	return state.magicMin, state.magicMax, state
end

local function range(player, label, expectedMin, expectedMax)
	local minimum, maximum = window(player)
	check(string.format('%s: %s - %s (oczekiwane %d - %d)', label, tostring(minimum), tostring(maximum),
		expectedMin, expectedMax), minimum == expectedMin and maximum == expectedMax)
end

-- === przedzial rozdzki i skalowanie od Intelligence ===
range(fakePlayer({weapon = ROD}), 'rod, Int 0', 55, 75)
range(fakePlayer({weapon = ROD, int = 24}), 'rod, Int 24 (+4%)', 57, 78)
range(fakePlayer({weapon = ROD, int = 25}), 'rod, Int 25 (+5%)', 58, 79)
range(fakePlayer({weapon = ROD, int = 100}), 'rod, Int 100 (+20%)', 66, 90)
range(fakePlayer({weapon = ROD, slot = CONST_SLOT_RIGHT}), 'rod w prawej rece', 55, 75)

-- === bez rozdzki: baza 1-7, tak jak czary Intelligence ===
range(fakePlayer({}), 'bez broni, Int 0', 1, 7)
range(fakePlayer({int = 50}), 'bez broni, Int 50 (+10%)', 1, 8)
range(fakePlayer({weapon = SWORD}), 'miecz nie daje Magic Damage', 1, 7)

-- === Physical Damage idzie dalej z silnika, osobno od magii ===
do
	local minimum, maximum, state = window(fakePlayer({weapon = SWORD, physical = {22, 33}}))
	check('miecz: Physical z silnika', state.attackMin == 22 and state.attack == 33)
	check('miecz: Magic osobno', minimum == 1 and maximum == 7)
	local _, _, rodState = window(fakePlayer({weapon = ROD, physical = {1, 7}}))
	check('rod: Physical nie bierze przedzialu rozdzki', rodState.attackMin == 1 and rodState.attack == 7
		and rodState.magicMin == 55 and rodState.magicMax == 75)
end

-- === Fate: spellIncrease wchodzi, zywiol nie ===
fate = {spellIncrease = 10, fireIncrease = 20}
range(fakePlayer({weapon = ROD, int = 25}), 'rod, Int 25 + Fate 10% spell', 63, 86)
do
	local min, max = SPELL_DAMAGE.range(fakePlayer({weapon = ROD, int = 25}), "intelligence", "fire")
	check('czar ognia dodaje fireIncrease (74 - 101)', min == 74 and max == 101)
end
fate = {}

-- === te same liczby co prawdziwe czary ===
-- Strong Flame Strike: onGetFormulaValues -> SPELL_DAMAGE.values(player, "intelligence", "fire").
-- Bez procentow ognia z drzewka czar bije dokladnie przedzialem z okna.
dofile('data/spells/scripts/attack/strong_flame_strike.lua')
for _, wand in ipairs({ROD, weapon(WEAPON_WAND, 8, 18), weapon(WEAPON_WAND, 70, 100), false}) do
	for int = 0, 300, 7 do
		local player = fakePlayer({weapon = wand or nil, int = int})
		local minimum, maximum = window(player)
		local spellMin, spellMax = onGetFormulaValues(player)
		check(string.format('flame strike = okno (Int %d)', int), -spellMin == minimum and -spellMax == maximum)
	end
end

-- Envenom: obrazenia okresowe losowane wprost z SPELL_DAMAGE.range(creature, "intelligence").
dofile('data/spells/scripts/attack/envenom.lua')
do
	local player = fakePlayer({weapon = ROD, int = 40})
	local minimum, maximum = window(player)
	for _ = 1, 200 do
		onCastSpell(player, nil)
	end
	local inside = #player.dots == 200
	for _, damage in ipairs(player.dots) do
		inside = inside and damage >= minimum and damage <= maximum
	end
	check(string.format('envenom w przedziale okna (%d - %d)', minimum, maximum), inside)
end

-- === stary SPELL_DAMAGE (np. po czesciowym reloadzie) nie wywraca okna ===
do
	local saved = SPELL_DAMAGE
	SPELL_DAMAGE = nil
	local minimum, maximum = window(fakePlayer({weapon = ROD}))
	check('brak SPELL_DAMAGE = 0 - 0', minimum == 0 and maximum == 0)
	SPELL_DAMAGE = saved
end

print(string.format('magic_damage: %d ok, %d bledow', passed, failed))
os.exit(failed == 0 and 0 or 1)
