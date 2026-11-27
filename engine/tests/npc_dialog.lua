-- Test wspolnego okna dialogu NPC (NPC_DIALOG w data/npc/lib/npc.lua): kazda wypowiedz NPC do gracza
-- idzie tez opcodem 67, NPC z parametrem dialog_window = custom jest pomijany.
--   cd ~/tfs1098/server && lua5.4 tests/npc_dialog.lua
local sent, spoken, params, events = {}, {}, {}, {}
json = {encode = function(value) return value end}
local player = {sendExtendedOpcode = function(_, opcode, payload) sent[#sent + 1] = {opcode = opcode, data = payload} end,
	isPlayer = function() return true end, getName = function() return "Tester" end}
function Player(id) return id == 7 and player or nil end
local npc = {getName = function() return "Borin" end, getId = function() return 99 end, getPosition = function() return {} end,
	say = function(_, text) spoken[#spoken + 1] = text end}
function Npc() return npc end
function Creature() return npc end
function selfSay(message, cid) spoken[#spoken + 1] = message end
function getNpcParameter(key) return params[key] end
function addEvent(callback, delay, ...) events[#events + 1] = {callback, {...}} return #events end
function stopEvent() end
TALKTYPE_PRIVATE_NP = 1
local realDofile = dofile
dofile = function(path) if not path:find("npcsystem") then return realDofile(path) end end -- sama glowa liba
realDofile("data/npc/lib/npc.lua")
dofile = realDofile

local failed = 0
local function check(name, ok) if not ok then failed = failed + 1; print("BLAD " .. name) end end

selfSay("Welcome. Ask me for a {trade}.", 7)
check("selfSay mowi i wysyla okno", #spoken == 1 and #sent == 1 and sent[1].opcode == 67
	and sent[1].data.action == "say" and sent[1].data.npc == "Borin" and sent[1].data.text == "Welcome. Ask me for a {trade}.")
selfSay("Fresh steel!")
check("okrzyk bez adresata nie otwiera okna", #spoken == 2 and #sent == 1)
selfSay("Hello stranger.", 8)
check("adresat spoza gry - bez pakietu", #sent == 1)
selfSay(string.rep("a", 3000), 7)
check("dlugi tekst jest ucinany", #sent == 2 and #sent[2].data.text == NPC_DIALOG.maxText)

params.dialog_window = "custom"
selfSay("Hello.", 7)
check("NPC z wlasnym oknem jest pomijany", #sent == 2 and spoken[#spoken] == "Hello.")
params.dialog_window = nil

NPC_DIALOG.close(7)
check("zamkniecie z opoznieniem", #sent == 3 and sent[3].data.action == "close" and sent[3].data.kind == "npc"
	and sent[3].data.delay == NPC_DIALOG.closeDelay)

-- opozniona wypowiedz (doCreatureSayWithDelay): okno dopiero razem z tekstem
local entry = {}
doCreatureSayWithDelay(99, "First part.", TALKTYPE_PRIVATE_NP, 700, entry, 7)
check("przed czasem nic nie idzie", #sent == 3)
events[#events][1](table.unpack(events[#events][2]))
check("po czasie tekst i okno", #sent == 4 and sent[4].data.text == "First part." and entry.done == true)

-- ponowne wczytanie liba (/reload npc) nie owija selfSay drugi raz
local raw = NPC_DIALOG.rawSelfSay
dofile = function(path) if not path:find("npcsystem") then return realDofile(path) end end
realDofile("data/npc/lib/npc.lua")
dofile = realDofile
local before = #sent
selfSay("Again.", 7)
check("po reloadzie jedna wiadomosc na wypowiedz", NPC_DIALOG.rawSelfSay == raw and #sent == before + 1)

print(string.format("npc_dialog: %d bledow", failed))
os.exit(failed == 0 and 0 or 1)
