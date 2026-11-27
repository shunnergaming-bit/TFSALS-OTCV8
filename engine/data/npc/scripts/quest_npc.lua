local QUEST_DIALOG_OPCODE = 67

local keywordHandler = KeywordHandler:new()
local npcHandler = NpcHandler:new(keywordHandler)
NpcSystem.parseParameters(npcHandler)

function onCreatureAppear(cid)              npcHandler:onCreatureAppear(cid)            end
function onCreatureDisappear(cid)           npcHandler:onCreatureDisappear(cid)         end
function onCreatureSay(cid, type, msg)      npcHandler:onCreatureSay(cid, type, msg)    end
function onThink()                          npcHandler:onThink()                        end

local function greetCallback(cid)
	local player = Player(cid)
	if player then
		player:sendExtendedOpcode(QUEST_DIALOG_OPCODE, json.encode({action = "open"}))
	end
	return true
end

local function farewellCallback(cid)
	local player = Player(cid)
	if player then
		player:sendExtendedOpcode(QUEST_DIALOG_OPCODE, json.encode({action = "close", kind = "quest"}))
	end
	return true
end

npcHandler:setCallback(CALLBACK_GREET, greetCallback)
npcHandler:setCallback(CALLBACK_ONRELEASEFOCUS, farewellCallback)
npcHandler:addModule(FocusModule:new())
