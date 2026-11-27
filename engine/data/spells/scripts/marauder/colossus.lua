-- Colossus (Juggernaut, id 112, ostateczny) - na X s: +Y% maksymalnego zycia, +Z% armoru, odpornosc
-- na spowolnienia i ogluszenie, czary wrecz trafiaja tez wrogow wokol celu; maksimum ladunkow Endurance.
local SPELL_ID = 112

function onCastSpell(creature, variant)
	local player = creature:getPlayer()
	if not player then
		return false
	end
	local ms = math.floor(MARAUDER.value(player, SPELL_ID, "duration") * 1000)
	MARAUDER.setBuff(player, "colossus", ms, {armour = MARAUDER.value(player, SPELL_ID, "armour")})
	MARAUDER.timedAttributes(player, MARAUDER.subIds.colossusLife, ms,
		{[CONDITION_PARAM_STAT_MAXHITPOINTSPERCENT] = 100 + math.floor(MARAUDER.value(player, SPELL_ID, "life"))})
	-- Wyglad kolosa na czas czaru. Warunek outfitu sam oddaje dawny wyglad po czasie (takze po relogu);
	-- efekt runiczny i aura outfitu zostaja takie, jakie postac ma w tej chwili.
	local current = player:getOutfit()
	local look = Condition(CONDITION_OUTFIT)
	look:setParameter(CONDITION_PARAM_SUBID, MARAUDER.subIds.colossusLook)
	look:setParameter(CONDITION_PARAM_TICKS, ms)
	look:setOutfit({lookType = MARAUDER.colossus.lookType, lookRuneEffect = current.lookRuneEffect or 0,
		lookAura = current.lookAura or 0})
	player:addCondition(look)
	player:removeCondition(CONDITION_PARALYZE)
	MARAUDER.addEndurance(player, MARAUDER.maxEndurance(player))
	player:getPosition():sendMagicEffect(CONST_ME_GROUNDSHAKER)
	player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "You become a colossus!")
	return true
end
