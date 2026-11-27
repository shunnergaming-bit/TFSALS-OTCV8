-- Drzewka czarow w oknie Spells (klient: modules/game_spelltree, opcode 71).
--
-- Wokacja bazowa ma trzy pionowe drzewka, po jednym na podklase (wzor: okno umiejetnosci
-- z Diablo 2). Gracz wybiera JEDNO z trzech - pierwszy punkt albo klik w naglowek -
-- a pozostale dwa sa zablokowane do resetu. Czar ma 0..maxPoints punktow; punkt wymaga
-- poziomu rzedu i przynajmniej jednego punktu w kazdym czarze ze strzalka do niego.
--
-- Stan 28.10.2026 (decyzja wlasciciela): liczy sie uklad i punkty - czary nie maja jeszcze
-- efektow ani grafik, a wybor drzewka NIE zmienia wokacji (to dojdzie razem z efektami).
-- Wszystkie 9 wokacji ma drzewka; wzorem byl Marauder, nazwy czarow sa robocze.
--
-- Id czarow siedza w storage gracza (storageNodeBase + id), wiec po wypuszczeniu serwera
-- numerow nie wolno zmieniac. Nowe czary dostaja nowe id.
--
-- Zakres 74000..76999 (storages.lua). Do 26.11.2026 baza byla 47000 i nachodzila na storage wezlow
-- Fate (40000 + id, mastery 7000-7115): wybor drzewka czarow dawal darmowe mastery, a reset jednego
-- systemu kasowal dane drugiego (audyt, znalezisko 04-01). Stare wpisy przenosi przy logowaniu
-- lib/core/storage_migration.lua - kazde czytanie i pisanie ponizej najpierw o nia pyta.
SPELL_TREE = {
	opcode = 71,
	maxPoints = 10,          -- punktow w jednym czarze
	pointsPerLevel = 1,      -- punkty = (level - 1) * pointsPerLevel
	rowLevels = {1, 6, 12, 18, 24, 30, 36, 42},
	storageTree = 74000,     -- numer wybranego drzewka w obrebie wokacji (1..3); brak = -1
	storageNodeBase = 74000, -- + id czaru (101..2712) = punkty w czarze
}

-- Stare numery sprzed 26.11.2026 - czyta je juz tylko migracja.
SPELL_TREE.legacyStorageTree = 47000
SPELL_TREE.legacyStorageNodeBase = 47000

local function migrated(player)
	if STORAGE_MIGRATION then
		STORAGE_MIGRATION.ensure(player)
	end
end

-- Wspolny ksztalt drzewka: {klucz, rzad (0 = pierwszy), kolumna (0..2), wymagane klucze}.
-- Zygzak po trzech kolumnach, po cztery czary w kolumnie, wszystko schodzi do jednego
-- czaru na dole.
SPELL_TREE.layout = {
	{"a", 0, 0, {}},
	{"b", 0, 2, {}},
	{"c", 1, 1, {"a"}},
	{"d", 2, 0, {"a"}},
	{"e", 2, 2, {"b"}},
	{"f", 3, 1, {"c", "e"}},
	{"g", 4, 0, {"d"}},
	{"h", 4, 2, {"f"}},
	{"i", 5, 1, {"f"}},
	{"j", 6, 0, {"g", "i"}},
	{"k", 6, 2, {"h"}},
	{"l", 7, 1, {"j", "k"}},
}

-- Drzewka wokacji bazowej (indeks = id wokacji z vocations.xml). Nazwy czarow sa robocze,
-- teksty dla gracza po angielsku. idBase + numer w layout = id czaru; idBase idzie po kolei
-- co 100: (wokacja - 1) * 300 + numer drzewka * 100, czyli Marauder 101-312 ... Priest 2501-2712.
-- Kolejnosc podklas jak w vocations.xml, poza Marauderem (uklad wybrany przez wlasciciela).
SPELL_TREE.trees = {
	[1] = { -- Marauder
		{key = "juggernaut", name = "Juggernaut", info = "Defence, armour", subclass = 10, idBase = 100,
			spells = {"Crushing Blow", "Iron Skin", "Shield Bash", "Ground Slam", "Stone Hide", "Immovable",
				"Earthquake", "Unbreakable", "Iron Will", "Unstoppable Charge", "Indomitable", "Colossus"}},
		{key = "chieftain", name = "Chieftain", info = "Fire, totems", subclass = 12, idBase = 200,
			spells = {"Flame Strike", "Ancestral Ward", "Molten Strike", "Searing Totem", "Ancestral Guard", "Infernal Cry",
				"Warchief Totem", "Ancestral Bond", "Blazing Fury", "Volcanic Fissure", "Pyre Keeper", "Living Volcano"}},
		{key = "berserker", name = "Berserker", info = "Rage, bleeding", subclass = 11, idBase = 300,
			spells = {"Rage Strike", "Blood Rage", "Frenzy", "Cleave", "Battle Cry", "Bloodlust",
				"Whirlwind", "Unbound Fury", "Blood Frenzy", "Rampage", "Red Mist", "Berserk"}},
	},
	[2] = { -- Warrior
		{key = "titan", name = "Titan", info = "Giant strength, slams", subclass = 13, idBase = 400,
			spells = {"Heavy Slam", "Titanic Hide", "Repelling Stomp", "Boulder Toss", "Bedrock", "Wrecking Blow",
				"Upheaval", "Mountain Stance", "Giant's Grip", "Avalanche", "Weight of the World", "Wrath of the Titan"}},
		{key = "warbringer", name = "Warbringer", info = "Warcries, totems", subclass = 14, idBase = 500,
			spells = {"War Cry", "Jade Totem", "Deafening Shout", "Bellow", "Totem Ward", "Defiant Roar",
				"Earthbound Totem", "Battle Hymn", "Shattering Cry", "Warbringer's Call", "Booming Voice", "Herald of War"}},
		{key = "warlord", name = "Warlord", info = "Banners, command", subclass = 15, idBase = 600,
			spells = {"Command Strike", "War Banner", "Shield Wall", "Flank Attack", "Iron Banner", "Battle Orders",
				"Phalanx", "Dread Banner", "Tactical Retreat", "Warlord's Charge", "Standard Bearer", "Supreme Commander"}},
	},
	[3] = { -- Duelist
		{key = "slayer", name = "Slayer", info = "Leech, executions", subclass = 16, idBase = 700,
			spells = {"Slash", "Blood Leech", "Culling Strike", "Sever", "Vital Drain", "Merciless",
				"Overkill", "Endless Hunger", "Headhunt", "Massacre", "Bloodbound", "Death Dealer"}},
		{key = "gladiator", name = "Gladiator", info = "Block, bleeding", subclass = 17, idBase = 800,
			spells = {"Riposte", "Parry", "Sand Toss", "Dragnet", "Arena Stance", "Counterattack",
				"Shield Toss", "Blade Wall", "Salute the Crowd", "Colosseum", "Perfect Guard", "Undefeated"}},
		{key = "champion", name = "Champion", info = "Fortify, taunts", subclass = 18, idBase = 900,
			spells = {"Valiant Strike", "Fortitude", "Taunt", "Impale", "Goading Presence", "Unyielding",
				"Heroic Leap", "Banner of Valor", "Conqueror", "Crowning Blow", "Renown", "Living Legend"}},
	},
	[4] = { -- Ranger
		{key = "deadeye", name = "Deadeye", info = "Arrows, precision", subclass = 19, idBase = 1000,
			spells = {"Power Shot", "Hunter's Mark", "Split Arrow", "Piercing Shot", "Eagle Eye", "Ricochet",
				"Barrage", "Far Shot", "Rocket Bomb", "Rain of Arrows", "Fletcher's Craft", "Perfect Aim"}},
		{key = "warden", name = "Warden", info = "Nature, beasts", subclass = 20, idBase = 1100,
			spells = {"Thorn Shot", "Call of the Wild", "Entangle", "Pounce", "Healing Grove", "Primal Growth",
				"Strangling Briars", "Nature's Ward", "Spirit Bear", "Wild Fury", "Deep Roots", "Heart of the Forest"}},
		{key = "pathfinder", name = "Pathfinder", info = "Poison, flasks", subclass = 21, idBase = 1200,
			spells = {"Toxic Arrow", "Herbal Draught", "Venom Coat", "Swift Stride", "Alchemist's Flask", "Caustic Cloud",
				"Poison Spray", "Trailblazer", "Plague Arrow", "Hail of Vials", "Virulence", "Rain of Toxic Arrows"}},
	},
	[5] = { -- Shadow
		{key = "assassin", name = "Assassin", info = "Critical strikes, stealth", subclass = 22, idBase = 1300,
			spells = {"Backstab", "Nightcloak", "Twin Fangs", "Ambush", "Vanish", "Contract",
				"Deadly Precision", "Smoke Bomb", "Cut Throat", "Death Blossom", "Opportunist", "Silent Death"}},
		{key = "saboteur", name = "Saboteur", info = "Traps, mines", subclass = 23, idBase = 1400,
			spells = {"Blade Trap", "Bear Trap", "Fire Trap", "Tripwire", "Remote Mine", "Detonation",
				"Shrapnel Charge", "Concussion Mine", "Chain Reaction", "Explosive Arsenal", "Field Workshop", "Demolition"}},
		{key = "trickster", name = "Trickster", info = "Evasion, illusions", subclass = 24, idBase = 1500,
			spells = {"Feint", "Mirror Image", "Blink", "Cheap Shot", "Blur", "Misdirection",
				"Shadow Clone", "Distortion", "Escape Artist", "Grand Illusion", "Untouchable", "Master of Tricks"}},
	},
	[6] = { -- Witch
		{key = "necromancer", name = "Necromancer", info = "Minions, corpses", subclass = 25, idBase = 1600,
			spells = {"Raise Skeleton", "Bone Armor", "Corpse Explosion", "Raise Zombie", "Bone Spear", "Restless Dead",
				"Skeletal Mage", "Bone Prison", "Army of the Dead", "Desecrate", "Charnel House", "Lord of the Dead"}},
		{key = "occultist", name = "Occultist", info = "Curses, chaos", subclass = 26, idBase = 1700,
			spells = {"Chaos Bolt", "Dark Shroud", "Hex", "Vulnerability", "Abyssal Mantle", "Dark Totem",
				"Void Sphere", "Profane Bloom", "Bond of Agony", "Malediction", "Black Grimoire", "Void Gaze"}},
		{key = "lich", name = "Lich", info = "Undeath, frost", subclass = 27, idBase = 1800,
			spells = {"Frost Bolt", "Soul Ward", "Chilling Touch", "Wailing Soul", "Phylactery", "Frozen Soul",
				"Death Coil", "Deathly Chill", "Soul Harvest", "Glacial Tomb", "Permafrost", "Eternal Lich"}},
	},
	[7] = { -- Sorcerer
		{key = "elementalist", name = "Elementalist", info = "Elements, golems", subclass = 28, idBase = 1900,
			spells = {"Prismatic Bolt", "Elemental Ward", "Flame Golem", "Earthen Wave", "Stone Golem", "Cascade",
				"Lightning Golem", "Prismatic Shield", "Confluence", "Golem Onslaught", "Golemsmith", "Elemental Avatar"}},
		{key = "stormweaver", name = "Stormweaver", info = "Lightning, storms", subclass = 29, idBase = 2000,
			spells = {"Spark", "Static Field", "Chain Lightning", "Thunderhead", "Storm Shield", "Ball Lightning",
				"Lightning Nova", "Eye of the Storm", "Thunderstorm", "Tempest", "Summon Lightning Golem", "Storm Incarnate"}},
		{key = "infernalist", name = "Infernalist", info = "Fire, demons", subclass = 30, idBase = 2100,
			spells = {"Fireball", "Ember Skin", "Flame Wall", "Summon Imp", "Infernal Shield", "Meteor",
				"Demonic Pact", "Pact of Embers", "Meteor Shower", "Summon Demon", "Hellblood", "Archfiend"}},
	},
	[8] = { -- Templar
		{key = "inquisitor", name = "Inquisitor", info = "Holy strikes, judgment", subclass = 31, idBase = 2200,
			spells = {"Smite", "Holy Armor", "Judgment", "Verdict", "Hallowed Ground", "Consecrate",
				"Condemn", "Absolution", "Scourge", "Inquisition", "Incorruptible", "Final Judgment"}},
		{key = "hierophant", name = "Hierophant", info = "Totems, arcane", subclass = 32, idBase = 2300,
			spells = {"Arcane Bolt", "Mana Shield", "Holy Totem", "Brand of Light", "Mana Tithe", "Spirit Totem",
				"Outpouring", "Sigil of Power", "Sacred Geometry", "Divine Conduit", "Reliquary", "Grand Hierophant"}},
		{key = "guardian", name = "Guardian", info = "Auras, protection", subclass = 33, idBase = 2400,
			spells = {"Shield Strike", "Guardian Aura", "Intervene", "Rebuke", "Aura of Purity", "Refuge",
				"Aura of Vigilance", "Aura of Resolve", "Divine Guardian", "Bastion", "Oathkeeper", "Unbreakable Faith"}},
	},
	[9] = { -- Priest
		{key = "seraph", name = "Seraph", info = "Holy light, healing", subclass = 34, idBase = 2500,
			spells = {"Holy Light", "Blessing", "Mercy", "Radiance", "Divine Shield", "Light Wings",
				"Sacred Nova", "Renewal", "Angelic Grace", "Resurrection", "Healing Totem", "Seraphic Ascension"}},
		{key = "oracle", name = "Oracle", info = "Foresight, time", subclass = 35, idBase = 2600,
			spells = {"Omen Bolt", "Time Ward", "Prophecy", "Slow Time", "Stasis", "Mind Blast",
				"Temporal Shift", "Clairvoyance", "Rewind", "Time Stop", "Prescience", "Eye of Eternity"}},
		{key = "zealot", name = "Zealot", info = "Faith, retribution", subclass = 36, idBase = 2700,
			spells = {"Zealous Strike", "Fervor", "Retribution", "Holy Fire", "Martyrdom", "Crusade",
				"Wrath", "Fanaticism", "Penance", "Holy War", "Conviction", "Burning Saint"}},
	},
}

-- Rozwija drzewka do czarow z id, rzedem, kolumna i wymaganiami po id (raz, przy ladowaniu).
do
	for _, trees in pairs(SPELL_TREE.trees) do
		for treeIndex, tree in ipairs(trees) do
			tree.index = treeIndex
			tree.nodes = {}
			local byKey = {}
			for i, entry in ipairs(SPELL_TREE.layout) do
				local node = {id = tree.idBase + i, key = entry[1], row = entry[2], col = entry[3],
					name = tree.spells[i], tree = tree, requires = {}}
				tree.nodes[i] = node
				byKey[entry[1]] = node
			end
			for i, entry in ipairs(SPELL_TREE.layout) do
				for _, key in ipairs(entry[4]) do
					table.insert(tree.nodes[i].requires, byKey[key])
				end
			end
		end
	end
end

-- ------------------------------------------------------------------
-- Stan gracza
-- ------------------------------------------------------------------

function SPELL_TREE.treesFor(player)
	local vocation = player:getVocation()
	local base = vocation and (vocation:getDemotion() or vocation)
	return base and SPELL_TREE.trees[base:getId()] or nil
end

function SPELL_TREE.findNode(trees, id)
	for _, tree in ipairs(trees or {}) do
		for _, node in ipairs(tree.nodes) do
			if node.id == id then
				return node
			end
		end
	end
	return nil
end

function SPELL_TREE.points(player, node)
	migrated(player)
	return math.max(0, player:getStorageValue(SPELL_TREE.storageNodeBase + node.id))
end

local function setPoints(player, node, value)
	migrated(player)
	player:setStorageValue(SPELL_TREE.storageNodeBase + node.id, value > 0 and value or -1)
end

function SPELL_TREE.chosen(player, trees)
	migrated(player)
	local index = player:getStorageValue(SPELL_TREE.storageTree)
	return trees and trees[index] or nil
end

function SPELL_TREE.available(player)
	return math.max(0, (player:getLevel() - 1) * SPELL_TREE.pointsPerLevel)
end

function SPELL_TREE.spent(player, trees)
	local total = 0
	for _, tree in ipairs(trees or {}) do
		for _, node in ipairs(tree.nodes) do
			total = total + SPELL_TREE.points(player, node)
		end
	end
	return total
end

-- Powod odmowy (tekst dla gracza) albo nil, gdy punkt mozna dodac.
function SPELL_TREE.addBlocker(player, trees, node)
	local chosen = SPELL_TREE.chosen(player, trees)
	if chosen and chosen ~= node.tree then
		return "You have already chosen the " .. chosen.name .. " tree."
	end
	local requiredLevel = SPELL_TREE.rowLevels[node.row + 1]
	if player:getLevel() < requiredLevel then
		return node.name .. " requires level " .. requiredLevel .. "."
	end
	if SPELL_TREE.points(player, node) >= SPELL_TREE.maxPoints then
		return node.name .. " is already at maximum."
	end
	if SPELL_TREE.spent(player, trees) >= SPELL_TREE.available(player) then
		return "You have no spell points left."
	end
	for _, required in ipairs(node.requires) do
		if SPELL_TREE.points(player, required) < 1 then
			return node.name .. " requires " .. required.name .. "."
		end
	end
	return nil
end

-- Punktu nie da sie zdjac do zera, jesli trzyma na nim inny czar z punktami.
function SPELL_TREE.removeBlocker(player, node)
	local points = SPELL_TREE.points(player, node)
	if points < 1 then
		return node.name .. " has no points."
	end
	if points == 1 then
		for _, other in ipairs(node.tree.nodes) do
			for _, required in ipairs(other.requires) do
				if required == node and SPELL_TREE.points(player, other) > 0 then
					return other.name .. " needs " .. node.name .. "."
				end
			end
		end
	end
	return nil
end

-- ------------------------------------------------------------------
-- Akcje (zwracaja tekst bledu albo nil)
-- ------------------------------------------------------------------

function SPELL_TREE.choose(player, trees, tree)
	local chosen = SPELL_TREE.chosen(player, trees)
	if chosen and chosen ~= tree then
		return "You have already chosen the " .. chosen.name .. " tree."
	end
	migrated(player)
	player:setStorageValue(SPELL_TREE.storageTree, tree.index)
	return nil
end

function SPELL_TREE.add(player, trees, node)
	local blocker = SPELL_TREE.addBlocker(player, trees, node)
	if blocker then
		return blocker
	end
	SPELL_TREE.choose(player, trees, node.tree)
	setPoints(player, node, SPELL_TREE.points(player, node) + 1)
	return nil
end

function SPELL_TREE.remove(player, trees, node)
	local blocker = SPELL_TREE.removeBlocker(player, node)
	if blocker then
		return blocker
	end
	setPoints(player, node, SPELL_TREE.points(player, node) - 1)
	-- Wybor drzewka trzyma sie do resetu, nawet gdy zdejmiesz z niego wszystkie punkty.
	return nil
end

-- Na czas testow reset jest darmowy i zdejmuje tez wybor drzewka.
function SPELL_TREE.reset(player, trees)
	for _, tree in ipairs(trees or {}) do
		for _, node in ipairs(tree.nodes) do
			setPoints(player, node, 0)
		end
	end
	migrated(player)
	player:setStorageValue(SPELL_TREE.storageTree, -1)
	return nil
end

-- ------------------------------------------------------------------
-- Komunikacja z klientem
-- ------------------------------------------------------------------

function SPELL_TREE.buildState(player, message)
	local trees = SPELL_TREE.treesFor(player)
	local chosen = SPELL_TREE.chosen(player, trees)
	local state = {
		action = "state",
		level = player:getLevel(),
		available = SPELL_TREE.available(player),
		spent = SPELL_TREE.spent(player, trees),
		maxPoints = SPELL_TREE.maxPoints,
		rowLevels = SPELL_TREE.rowLevels,
		chosen = chosen and chosen.key or "",
		message = message or "",
		trees = {},
	}
	for _, tree in ipairs(trees or {}) do
		local entry = {key = tree.key, name = tree.name, info = tree.info, nodes = {}}
		for _, node in ipairs(tree.nodes) do
			local requires = {}
			for _, required in ipairs(node.requires) do
				requires[#requires + 1] = required.id
			end
			entry.nodes[#entry.nodes + 1] = {
				id = node.id, name = node.name, row = node.row, col = node.col,
				requires = requires,
				points = SPELL_TREE.points(player, node),
				canAdd = SPELL_TREE.addBlocker(player, trees, node) == nil,
				-- czar do rzucenia (slowa, mana, cooldown) - pasek akcji bierze z tego liste
				-- Assign Spell; brak pola = pasyw albo czar jeszcze bez skryptu
				cast = PROFESSION_SPELLS and PROFESSION_SPELLS.castInfo(node.id, node.name) or nil,
			}
		end
		state.trees[#state.trees + 1] = entry
	end
	return state
end

function SPELL_TREE.sendState(player, message)
	player:sendExtendedOpcode(SPELL_TREE.opcode, json.encode(SPELL_TREE.buildState(player, message)))
end

-- Zmiany w drzewku (wybor, punkty, reset) tylko w strefie ochronnej - tak samo jak reset Fate
-- i punktow statow. Okno Spells w kliencie otwiera sie tylko w PZ, ale pakiet mozna wyslac
-- skadkolwiek: bez tego sprawdzenia gracz przestawial czary w srodku walki, a darmowy reset
-- robil z drzewka zestaw na kazda okazje (audyt 26.11.2026, znaleziska 03-01 i 07-04).
SPELL_TREE.zoneMessage = "You can only change your spells inside a protection zone."
local CHANGING_ACTIONS = {reset = true, choose = true, add = true, remove = true}

function SPELL_TREE.inProtectionZone(player)
	local tile = player.getTile and player:getTile()
	return tile ~= nil and tile:hasFlag(TILESTATE_PROTECTIONZONE) == true
end

function SPELL_TREE.handleOpcode(player, buffer)
	local ok, request = pcall(json.decode, buffer)
	if not ok or type(request) ~= "table" then
		return
	end

	local trees = SPELL_TREE.treesFor(player)
	local action = request.action
	local message
	if CHANGING_ACTIONS[action] and not SPELL_TREE.inProtectionZone(player) then
		-- nic sie nie zmienilo: sam stan z komunikatem, bez przeliczania pasywow
		SPELL_TREE.sendState(player, SPELL_TREE.zoneMessage)
		return
	end
	if action == "get" then
		message = nil
	elseif not trees then
		message = "Your vocation has no spell trees yet."
	elseif action == "reset" then
		message = SPELL_TREE.reset(player, trees)
	elseif action == "choose" then
		local tree
		for _, candidate in ipairs(trees) do
			if candidate.key == request.tree then
				tree = candidate
			end
		end
		message = tree and SPELL_TREE.choose(player, trees, tree) or "Unknown spell tree."
	elseif action == "add" or action == "remove" then
		local node = SPELL_TREE.findNode(trees, tonumber(request.node))
		if not node then
			message = "Unknown spell."
		elseif action == "add" then
			message = SPELL_TREE.add(player, trees, node)
		else
			message = SPELL_TREE.remove(player, trees, node)
		end
	else
		return
	end
	-- Punkty sie zmienily: pasywy od nowa, aury czarow bez punktow gasna (profession_spells.lua).
	if action ~= "get" and PROFESSION_SPELLS then
		PROFESSION_SPELLS.refresh(player)
	end
	SPELL_TREE.sendState(player, message)
	-- Sekcja Spells w oknie Info (skillpoints.lua) pokazuje wybrane drzewko i punkty.
	if action ~= "get" and player.sendSkillPointsState then
		player:sendSkillPointsState()
	end
end
