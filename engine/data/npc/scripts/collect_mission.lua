-- NPC z misja "przynies N sztuk": konfiguracja po nazwie NPC w COLLECT_MISSIONS.list
-- (lib/core/collect_missions.lua). Slowa: mission / slowo-klucz misji, yes, no.
local keywordHandler = KeywordHandler:new()
local npcHandler = NpcHandler:new(keywordHandler)
NpcSystem.parseParameters(npcHandler)

local TOPIC_OFFER = 1

function onCreatureAppear(cid)              npcHandler:onCreatureAppear(cid)            end
function onCreatureDisappear(cid)           npcHandler:onCreatureDisappear(cid)         end
function onCreatureSay(cid, type, msg)      npcHandler:onCreatureSay(cid, type, msg)    end
function onThink()                          npcHandler:onThink()                        end

local function creatureSayCallback(cid, type, msg)
	if not npcHandler:isFocused(cid) then
		return false
	end
	local player = Player(cid)
	-- pierwsza nieukonczona misja z listy tego NPC (kolejna otwiera sie po poprzedniej)
	local mission = player and COLLECT_MISSIONS.current(player, Npc():getName())
	if not player or not mission then
		return false
	end

	if msgcontains(msg, "mission") or msgcontains(msg, mission.keyword) then
		local state = COLLECT_MISSIONS.state(player, mission)
		if state == COLLECT_MISSIONS.STATE_DONE then
			selfSay(mission.done, cid)
		elseif state == COLLECT_MISSIONS.STATE_ACTIVE then
			local amount, total, finished = COLLECT_MISSIONS.handIn(player, mission)
			if finished then
				local nextMission = COLLECT_MISSIONS.current(player, Npc():getName())
				local text = string.format(mission.completed, mission.required)
				if nextMission ~= mission then
					text = text .. " I have another {mission} for you, if you are willing."
				end
				selfSay(text, cid)
			elseif amount > 0 then
				selfSay(string.format(mission.handedIn, amount, total, mission.required), cid)
			else
				selfSay(string.format(mission.progress, total, mission.required), cid)
			end
		else
			selfSay(string.format(mission.offer, mission.required), cid)
			npcHandler.topic[cid] = TOPIC_OFFER
			return true
		end
		npcHandler.topic[cid] = 0
	elseif msgcontains(msg, "yes") and npcHandler.topic[cid] == TOPIC_OFFER then
		COLLECT_MISSIONS.start(player, mission)
		selfSay(mission.accepted, cid)
		npcHandler.topic[cid] = 0
	elseif msgcontains(msg, "no") and npcHandler.topic[cid] == TOPIC_OFFER then
		selfSay(mission.declined, cid)
		npcHandler.topic[cid] = 0
	end
	return true
end

npcHandler:setCallback(CALLBACK_MESSAGE_DEFAULT, creatureSayCallback)
npcHandler:addModule(FocusModule:new())
