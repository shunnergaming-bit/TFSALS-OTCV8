-- Straznik przejscia (Guard Rurik): misja na WOLF_GUARD.required wilkow, po niej przepuszcza
-- przez kratki WOLF_GUARD.gate. Logika i stan: lib/core/wolf_guard.lua.
-- DO ZROBIENIA: druga droga - list od innego NPC (user kazal na razie pominac).
local keywordHandler = KeywordHandler:new()
local npcHandler = NpcHandler:new(keywordHandler)
NpcSystem.parseParameters(npcHandler)

local TOPIC_OFFER = 1

function onCreatureAppear(cid)              npcHandler:onCreatureAppear(cid)            end
function onCreatureDisappear(cid)           npcHandler:onCreatureDisappear(cid)         end
function onCreatureSay(cid, type, msg)      npcHandler:onCreatureSay(cid, type, msg)    end

-- Straznik pilnuje przejscia twarza na poludnie; po rozmowie wraca do tej postawy.
function onThink()
	npcHandler:onThink()
	local npc = Npc()
	if npc and next(npcHandler.focuses) == nil and npc:getDirection() ~= DIRECTION_SOUTH then
		npc:setDirection(DIRECTION_SOUTH)
	end
end

local function creatureSayCallback(cid, type, msg)
	if not npcHandler:isFocused(cid) then
		return false
	end
	local player = Player(cid)
	if not player then
		return false
	end

	if msgcontains(msg, "mission") or msgcontains(msg, "pass") or msgcontains(msg, "wolves") or msgcontains(msg, "report") then
		local state = WOLF_GUARD.state(player)
		if state == WOLF_GUARD.STATE_DONE then
			selfSay("You have done your part. The way is open to you.", cid)
		elseif state == WOLF_GUARD.STATE_ACTIVE then
			if WOLF_GUARD.complete(player) then
				selfSay(string.format("%d wolves. Good work - the road is safer for it. You may pass.", WOLF_GUARD.required), cid)
			else
				selfSay(string.format("You have slain %d of %d wolves. Come back when the job is done.",
					WOLF_GUARD.kills(player), WOLF_GUARD.required), cid)
			end
		else
			selfSay(string.format("Wolves keep attacking travellers on this road. Slay %d of them and I will let you through. Will you do it? {yes} or {no}",
				WOLF_GUARD.required), cid)
			npcHandler.topic[cid] = TOPIC_OFFER
			return true
		end
		npcHandler.topic[cid] = 0
	elseif msgcontains(msg, "yes") and npcHandler.topic[cid] == TOPIC_OFFER then
		WOLF_GUARD.start(player)
		selfSay(string.format("Then get to it. %d wolves - I will be counting. {report} to me when you are done.", WOLF_GUARD.required), cid)
		npcHandler.topic[cid] = 0
	elseif msgcontains(msg, "no") and npcHandler.topic[cid] == TOPIC_OFFER then
		selfSay("Then you stay on this side.", cid)
		npcHandler.topic[cid] = 0
	end
	return true
end

npcHandler:setCallback(CALLBACK_MESSAGE_DEFAULT, creatureSayCallback)
npcHandler:addModule(FocusModule:new())
