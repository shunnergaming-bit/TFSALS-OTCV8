-- Holy Aura - pierwszy czar przelaczany (data/lib/core/auras.lua).
--
-- "holy aura" wlacza zlote kolo pod nogami i co sekunde razi swietymi obrazeniami
-- wszystko wokol postaci (obszar jak exori, 3x3). Te same slowa gasza aure.
-- W strefie ochronnej aura tylko swieci: nie bije i nie zdejmuje many.

local AURA = "Holy Aura"

-- Ile many schodzi na kazdy przebieg. Aktywacja sama w sobie nic nie kosztuje
-- (mana="0" w spells.xml) - placi sie za czas trwania.
local MANA_PER_TICK = 12
local TICK = 1000

-- Aura bije w kolko, wiec bierze ulamek tego, co czar rzucany raz. Caly balans
-- aury siedzi w tej jednej liczbie.
local DAMAGE_FACTOR = 0.35

local combat = Combat()
combat:setParameter(COMBAT_PARAM_TYPE, COMBAT_HOLYDAMAGE)
combat:setArea(createCombatArea(AREA_SQUARE1X1))

-- COMBAT_PARAM_EFFECT nie, bo silnik puszcza go na KAZDEJ kratce obszaru - przy czarze
-- bijacym co sekunde caly kwadrat migotalby bez przerwy i przykrywal kolko aury.
-- Iskra leci tylko na tego, kto naprawde oberwal (Combat::doCombat wola ten callback
-- osobno dla kazdego trafionego stwora).
function onTargetCreature(creature, target)
	target:getPosition():sendMagicEffect(CONST_ME_HOLYDAMAGE)
	return true
end

combat:setCallback(CALLBACK_PARAM_TARGETCREATURE, "onTargetCreature")

function onGetFormulaValues(player)
	-- Wspolna formula ofensywna (data/lib/core/spell_damage.lua), przyciete o DAMAGE_FACTOR.
	local minimum, maximum = SPELL_DAMAGE.values(player, "intelligence", "holy")
	return math.floor(minimum * DAMAGE_FACTOR), math.floor(maximum * DAMAGE_FACTOR)
end

combat:setCallback(CALLBACK_PARAM_LEVELMAGICVALUE, "onGetFormulaValues")

AURAS.register({
	name = AURA,
	tick = TICK,
	mana = MANA_PER_TICK,
	particle = "holy_aura",
	messageOn = "You are surrounded by holy light.",
	messageOff = "The holy light fades away.",
	onTick = function(player)
		-- Obszar liczy sie od kratki, na ktorej gracz stoi w tej chwili, a nie od
		-- tej, z ktorej rzucil - aura chodzi razem z nim.
		combat:execute(player, Variant(player:getPosition()))
		return true
	end
})

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	return AURAS.toggle(player, AURA)
end
