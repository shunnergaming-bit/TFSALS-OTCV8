-- Straznik przejscia bez wlasnej misji: konfiguracja po nazwie NPC w GATE_GUARDS.list
-- (lib/core/gate_guards.lua). Stoi twarza na poludnie i mowi, czy gracz moze przejsc.
local keywordHandler = KeywordHandler:new()
local npcHandler = NpcHandler:new(keywordHandler)
NpcSystem.parseParameters(npcHandler)

function onCreatureAppear(cid)              npcHandler:onCreatureAppear(cid)            end
function onCreatureDisappear(cid)           npcHandler:onCreatureDisappear(cid)         end
function onCreatureSay(cid, type, msg)      npcHandler:onCreatureSay(cid, type, msg)    end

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
	local guard = GATE_GUARDS.list[Npc():getName()]
	if not player or not guard then
		return false
	end
	if msgcontains(msg, "pass") or msgcontains(msg, "mission") or msgcontains(msg, "way") then
		selfSay(GATE_GUARDS.mayPass(player, guard) and guard.openReply or guard.closedReply, cid)
	end
	return true
end

npcHandler:setCallback(CALLBACK_MESSAGE_DEFAULT, creatureSayCallback)
npcHandler:addModule(FocusModule:new())
