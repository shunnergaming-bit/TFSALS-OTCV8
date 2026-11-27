// Copyright 2023 The Forgotten Server Authors. All rights reserved.
// Use of this source code is governed by the GPL-2.0 License that can be found in the LICENSE file.

#include "otpch.h"

#include "weapons.h"

#include "combat.h"
#include "configmanager.h"
#include "game.h"
#include "luavariant.h"
#include "pugicast.h"

extern Game g_game;
extern Vocations g_vocations;
extern Weapons* g_weapons;

Weapons::Weapons() {
	scriptInterface.initState();
}

Weapons::~Weapons() {
	clear(false);
}

const Weapon* Weapons::getWeapon(const Item* item) const {
	if (!item) {
		return nullptr;
	}

	auto it = weapons.find(item->getID());
	if (it == weapons.end()) {
		return nullptr;
	}
	return it->second;
}

void Weapons::clear(bool fromLua) {
	for (auto it = weapons.begin(); it != weapons.end();) {
		if (fromLua == it->second->fromLua) {
			it = weapons.erase(it);
		} else {
			++it;
		}
	}

	reInitState(fromLua);
}

LuaScriptInterface& Weapons::getScriptInterface() {
	return scriptInterface;
}

void Weapons::loadDefaults() {
	for (size_t i = 100, size = Item::items.size(); i < size; ++i) {
		const ItemType& it = Item::items.getItemType(i);
		if (it.id == 0 || weapons.find(i) != weapons.end()) {
			continue;
		}

		switch (it.weaponType) {
			case WEAPON_AXE:
			case WEAPON_SWORD:
			case WEAPON_CLUB: {
				WeaponMelee* weapon = new WeaponMelee(&scriptInterface);
				weapon->configureWeapon(it);
				weapons[i] = weapon;
				break;
			}

			case WEAPON_AMMO:
			case WEAPON_DISTANCE: {
				// Luki i kusze strzelaja bez amunicji, wiec sa bronia same w sobie.
				WeaponDistance* weapon = new WeaponDistance(&scriptInterface);
				weapon->configureWeapon(it);
				weapons[i] = weapon;
				break;
			}

			default:
				break;
		}
	}
}

Event_ptr Weapons::getEvent(const std::string& nodeName) {
	if (caseInsensitiveEqual(nodeName, "melee")) {
		return Event_ptr(new WeaponMelee(&scriptInterface));
	} else if (caseInsensitiveEqual(nodeName, "distance")) {
		return Event_ptr(new WeaponDistance(&scriptInterface));
	} else if (caseInsensitiveEqual(nodeName, "wand")) {
		return Event_ptr(new WeaponWand(&scriptInterface));
	}
	return nullptr;
}

bool Weapons::registerEvent(Event_ptr event, const pugi::xml_node&) {
	Weapon* weapon = static_cast<Weapon*>(event.release()); //event is guaranteed to be a Weapon

	auto result = weapons.emplace(weapon->getID(), weapon);
	if (!result.second) {
		std::cout << "[Warning - Weapons::registerEvent] Duplicate registered item with id: " << weapon->getID() << std::endl;
	}
	return result.second;
}

bool Weapons::registerLuaEvent(Weapon* weapon) {
	weapons[weapon->getID()] = weapon;
	return true;
}

//monsters
int32_t Weapons::getMaxMeleeDamage(int32_t attackSkill, int32_t attackValue) {
	return static_cast<int32_t>(std::ceil((attackSkill * (attackValue * 0.05)) + (attackValue * 0.5)));
}

//players
std::pair<int32_t, int32_t> Weapons::getPhysicalDamageRange(const Player* player, const Item* item) {
	if (!item) {
		return {UNARMED_DAMAGE_MIN, UNARMED_DAMAGE_MAX};
	}
	int32_t minimum = item->getAttackMin();
	int32_t maximum = item->getAttackMax();
	if (item->getWeaponType() == WEAPON_AMMO) {
		if (const Item* launcher = player->getWeapon(true)) {
			minimum += launcher->getAttackMin();
			maximum += launcher->getAttackMax();
		}
	}
	return {minimum, maximum};
}

std::pair<int32_t, int32_t> Weapons::shareOfRange(std::pair<int32_t, int32_t> range, int32_t percent) {
	percent = std::clamp<int32_t>(percent, 0, 100);
	return {range.first * percent / 100, range.second * percent / 100};
}

// Obrazenia zywiolem licza sie dzis tak samo, jak fizyczne: przedzial razy procenty
// "increased", bez poziomu i bez skilla. Skladaja sie z dwoch czesci, bo kazda ma inne
// procenty - plaski zywiol broni bierze tylko "increased <zywiol>", a obrazenia
// przekonwertowane z fizycznych zabieraja ze soba rowniez "increased Physical" (tak samo
// jak w PoE, gdzie konwersja zachowuje modyfikatory obu typow).
int32_t Weapons::rollElementDamage(const Player* player, const Item* item, CombatType_t itemElement,
                                   CombatType_t elementType, skills_t governingSkill,
                                   double multiplier, bool useMax) {
	if (elementType == COMBAT_NONE) {
		return 0;
	}

	int32_t total = 0;

	// Plaski zywiol z przedmiotu liczy sie tylko wtedy, gdy to jego wlasny zywiol.
	if (item && itemElement == elementType) {
		total += rollPhysicalDamage(item->getElementMin(), item->getElementMax(),
			player->getElementIncrease(elementType), multiplier, useMax);
	}

	// Cios ma w silniku tylko dwa skladniki (primary i secondary), a getPhysicalShare
	// odejmuje od fizycznych WSZYSTKIE konwersje. Kazda przekonwertowana czesc musi wiec
	// wrocic w drugim skladniku - inaczej 40% w lightning + 40% w cold oddawalo tylko
	// jedne 40%, a bron z wlasnym zywiolem gubila cala konwersje w inny. Czesc bierze
	// procenty "increased" SWOJEGO zywiolu, ale leci typem drugiego skladnika: odpornosc
	// celu liczy sie od niego. Pelne rozdzielenie wymaga wiecej niz dwoch skladnikow ciosu.
	const auto physicalRange = getPhysicalDamageRange(player, item);
	const int32_t physicalIncrease = player->getPhysicalDamageIncrease(governingSkill);
	for (int32_t index = 0; index < COMBAT_COUNT; ++index) {
		const CombatType_t convertedType = indexToCombatType(index);
		const int32_t conversion = player->getConversion(convertedType);
		if (conversion <= 0) {
			continue;
		}
		const auto converted = shareOfRange(physicalRange, conversion);
		total += rollPhysicalDamage(converted.first, converted.second,
			player->getElementIncrease(convertedType) + physicalIncrease, multiplier, useMax);
	}

	return total;
}

int32_t Weapons::rollPhysicalDamage(int32_t minDamage, int32_t maxDamage, int32_t increasePercent,
                                    double multiplier, bool useMax) {
	minDamage = std::max<int32_t>(0, minDamage);
	// zle ustawiony przedzial w items.xml nie ma prawa wywrocic losowania
	maxDamage = std::max<int32_t>(minDamage, maxDamage);

	const int32_t roll = useMax ? maxDamage : uniform_random(minDamage, maxDamage);
	const int32_t percent = std::max<int32_t>(DAMAGE_INCREASE_MIN_PERCENT, increasePercent);
	const double value = roll * (1.0 + percent / 100.0) * multiplier;
	return static_cast<int32_t>(std::max<double>(0.0, std::round(value)));
}

int32_t Weapons::getMaxWeaponDamage(uint32_t level, int32_t attackSkill, int32_t attackValue, float attackFactor) {
	return static_cast<int32_t>(std::round((level / 5) + (((((attackSkill / 4.) + 1) * (attackValue / 3.)) * 1.03) / attackFactor)));
}

bool Weapon::configureEvent(const pugi::xml_node& node) {
	pugi::xml_attribute attr;
	if (!(attr = node.attribute("id"))) {
		std::cout << "[Error - Weapon::configureEvent] Weapon without id." << std::endl;
		return false;
	}
	id = pugi::cast<uint16_t>(attr.value());

	if ((attr = node.attribute("level"))) {
		level = pugi::cast<uint32_t>(attr.value());
	}

	if ((attr = node.attribute("maglv")) || (attr = node.attribute("maglevel"))) {
		magLevel = pugi::cast<uint32_t>(attr.value());
	}

	if ((attr = node.attribute("mana"))) {
		mana = pugi::cast<uint32_t>(attr.value());
	}

	if ((attr = node.attribute("manapercent"))) {
		manaPercent = pugi::cast<uint32_t>(attr.value());
	}

	if ((attr = node.attribute("soul"))) {
		soul = pugi::cast<uint32_t>(attr.value());
	}

	if ((attr = node.attribute("prem"))) {
		premium = attr.as_bool();
	}

	if ((attr = node.attribute("breakchance"))) {
		breakChance = std::min<uint8_t>(100, pugi::cast<uint16_t>(attr.value()));
	}

	if ((attr = node.attribute("action"))) {
		action = getWeaponAction(boost::algorithm::to_lower_copy<std::string>(attr.as_string()));
		if (action == WEAPONACTION_NONE) {
			std::cout << "[Warning - Weapon::configureEvent] Unknown action " << attr.as_string() << std::endl;
		}
	}

	if ((attr = node.attribute("enabled"))) {
		enabled = attr.as_bool();
	}

	if ((attr = node.attribute("unproperly"))) {
		wieldUnproperly = attr.as_bool();
	}

	std::list<std::string> vocStringList;
	for (auto vocationNode : node.children()) {
		if (!(attr = vocationNode.attribute("name"))) {
			continue;
		}

		int32_t vocationId = g_vocations.getVocationId(attr.as_string());
		if (vocationId != -1) {
			vocationWeaponSet.insert(vocationId);
			int32_t promotedVocation = g_vocations.getPromotedVocation(vocationId);
			if (promotedVocation != VOCATION_NONE) {
				vocationWeaponSet.insert(promotedVocation);
			}

			if (vocationNode.attribute("showInDescription").as_bool(true)) {
				vocStringList.push_back(boost::algorithm::to_lower_copy<std::string>(attr.as_string()));
			}
		}
	}

	std::string vocationString;
	for (const std::string& str : vocStringList) {
		if (!vocationString.empty()) {
			if (str != vocStringList.back()) {
				vocationString.push_back(',');
				vocationString.push_back(' ');
			} else {
				vocationString += " and ";
			}
		}

		vocationString += str;
		vocationString.push_back('s');
	}

	uint32_t wieldInfo = 0;
	if (getReqLevel() > 0) {
		wieldInfo |= WIELDINFO_LEVEL;
	}

	if (getReqMagLv() > 0) {
		wieldInfo |= WIELDINFO_MAGLV;
	}

	if (!vocationString.empty()) {
		wieldInfo |= WIELDINFO_VOCREQ;
	}

	if (isPremium()) {
		wieldInfo |= WIELDINFO_PREMIUM;
	}

	if (wieldInfo != 0) {
		ItemType& it = Item::items.getItemType(id);
		it.wieldInfo = wieldInfo;
		it.vocationString = vocationString;
		it.minReqLevel = getReqLevel();
		it.minReqMagicLevel = getReqMagLv();
	}

	configureWeapon(Item::items[id]);
	return true;
}

void Weapon::configureWeapon(const ItemType& it) {
	id = it.id;
}

int32_t Weapon::playerWeaponCheck(Player* player, Creature* target, uint8_t shootRange) const {
	const Position& playerPos = player->getPosition();
	const Position& targetPos = target->getPosition();
	if (playerPos.z != targetPos.z) {
		return 0;
	}

	if (std::max(playerPos.getDistanceX(targetPos), playerPos.getDistanceY(targetPos)) > shootRange) {
		return 0;
	}

		if (player->hasFlag(PlayerFlag_IgnoreWeaponCheck)) {
			return 100;
		}

		if (!enabled) {
			return 0;
		}

		if (player->getMana() < getManaCost(player)) {
			return 0;
		}

		if (player->getHealth() < getHealthCost(player)) {
			return 0;
		}

		if (player->getSoul() < soul) {
			return 0;
		}

		if (isPremium() && !player->isPremium()) {
			return 0;
		}

		if (!hasVocationWeaponSet(player->getVocationId())) {
			return 0;
		}

		int32_t damageModifier = 100;
		if (player->getLevel() < getReqLevel()) {
			damageModifier = (isWieldedUnproperly() ? damageModifier / 2 : 0);
		}

		if (player->getMagicLevel() < getReqMagLv()) {
			damageModifier = (isWieldedUnproperly() ? damageModifier / 2 : 0);
		}
		return damageModifier;

	return 100;
}

bool Weapon::useWeapon(Player* player, Item* item, Creature* target) const {
	int32_t damageModifier = playerWeaponCheck(player, target, item->getShootRange());
	if (damageModifier == 0) {
		return false;
	}

	internalUseWeapon(player, item, target, damageModifier);
	return true;
}

bool Weapon::useFist(Player* player, Creature* target) {
	if (!player->getPosition().isInRange(target->getPosition(), 1, 1)) {
		return false;
	}

	CombatParams params;
	params.combatType = COMBAT_PHYSICALDAMAGE;
	params.blockedByArmor = true;
	params.blockedByShield = true;

	// Gola reka liczy sie tym samym wzorem, co bron - inaczej okno statystyk pokazywaloby
	// przedzial, ktorego piesc nigdy nie trafia, a bicie bez broni dalej roslo by z poziomu.
	CombatDamage damage;
	damage.origin = ORIGIN_MELEE;
	damage.primary.type = params.combatType;
	damage.primary.value = -Weapons::rollPhysicalDamage(UNARMED_DAMAGE_MIN, UNARMED_DAMAGE_MAX,
		player->getPhysicalDamageIncrease(SKILL_MELEE),
		player->getPhysicalDamageMultiplier(false), false);

	// Skill 0 to attack speed - punkty rozdaje gracz, wiec bicie piescia nic nie trenuje.
	Combat::doTargetCombat(player, target, damage, params);
	return true;
}

void Weapon::internalUseWeapon(Player* player, Item* item, Creature* target, int32_t damageModifier) const {
	if (scripted) {
		LuaVariant var;
		var.setNumber(target->getID());
		executeUseWeapon(player, var);
	} else {
		CombatDamage damage;
		WeaponType_t weaponType = item->getWeaponType();
		if (weaponType == WEAPON_AMMO || weaponType == WEAPON_DISTANCE) {
			damage.origin = ORIGIN_RANGED;
		} else if (weaponType == WEAPON_WAND) {
			damage.origin = ORIGIN_WAND;
		} else {
			damage.origin = ORIGIN_MELEE;
		}
		damage.primary.type = params.combatType;
		damage.primary.value = (getWeaponDamage(player, target, item) * damageModifier) / 100;
		// Bron bez wlasnego zywiolu tez moze bic zywiolem - gdy gracz konwertuje
		// obrazenia fizyczne. Typ drugiego ciosu zna wiec gracz, nie sama bron.
		damage.secondary.type = player->getWeaponElementType(item, getElementType());
		// Ten sam mnoznik wymagan (np. 50% ponizej poziomu broni) na obu skladnikach -
		// inaczej zywiol i cala konwersja omijaly kare.
		damage.secondary.value = (getElementDamage(player, target, item) * damageModifier) / 100;
		Combat::doTargetCombat(player, target, damage, params);
	}

	onUsedWeapon(player, item, target->getTile());
}

void Weapon::internalUseWeapon(Player* player, Item* item, Tile* tile) const {
	if (scripted) {
		LuaVariant var;
		var.setTargetPosition(tile->getPosition());
		executeUseWeapon(player, var);
	} else {
		Combat::postCombatEffects(player, tile->getPosition(), params);
		g_game.addMagicEffect(tile->getPosition(), CONST_ME_POFF);
	}

	onUsedWeapon(player, item, tile);
}

void Weapon::onUsedWeapon(Player* player, Item* item, Tile* destTile) const {
	if (!player->hasFlag(PlayerFlag_NotGainSkill)) {
		skills_t skillType;
		uint32_t skillPoint;
		if (getSkillType(player, item, skillType, skillPoint)) {
			player->addSkillAdvance(skillType, skillPoint);
		}
	}

	uint32_t manaCost = getManaCost(player);
	if (manaCost != 0) {
		player->addManaSpent(manaCost);
		player->changeMana(-static_cast<int32_t>(manaCost));
	}

	uint32_t healthCost = getHealthCost(player);
	if (healthCost != 0) {
		player->changeHealth(-static_cast<int32_t>(healthCost));
	}

	if (!player->hasFlag(PlayerFlag_HasInfiniteSoul) && soul > 0) {
		player->changeSoul(-static_cast<int32_t>(soul));
	}

	if (breakChance != 0 && uniform_random(1, 100) <= breakChance) {
		Weapon::decrementItemCount(item);
		return;
	}

	switch (action) {
		case WEAPONACTION_REMOVECOUNT:
			if (getBoolean(ConfigManager::REMOVE_WEAPON_AMMO)) {
				Weapon::decrementItemCount(item);
			}
			break;

		case WEAPONACTION_REMOVECHARGE: {
			uint16_t charges = item->getCharges();
			if (charges != 0 && getBoolean(ConfigManager::REMOVE_WEAPON_CHARGES)) {
				g_game.transformItem(item, item->getID(), charges - 1);
			}
			break;
		}

		case WEAPONACTION_MOVE:
			g_game.internalMoveItem(item->getParent(), destTile, INDEX_WHEREEVER, item, 1, nullptr, FLAG_NOLIMIT);
			break;

		default:
			break;
	}
}

uint32_t Weapon::getManaCost(const Player* player) const {
	if (mana != 0) {
		return mana;
	}

	if (manaPercent == 0) {
		return 0;
	}

	return (player->getMaxMana() * manaPercent) / 100;
}

int32_t Weapon::getHealthCost(const Player* player) const {
	if (health != 0) {
		return health;
	}

	if (healthPercent == 0) {
		return 0;
	}

	return (player->getMaxHealth() * healthPercent) / 100;
}

bool Weapon::executeUseWeapon(Player* player, const LuaVariant& var) const {
	//onUseWeapon(player, var)
	if (!lua::reserveScriptEnv()) {
		std::cout << "[Error - Weapon::executeUseWeapon] Call stack overflow" << std::endl;
		return false;
	}

	ScriptEnvironment* env = lua::getScriptEnv();
	env->setScriptId(scriptId, scriptInterface);

	lua_State* L = scriptInterface->getLuaState();

	scriptInterface->pushFunction(scriptId);
	lua::pushUserdata(L, player);
	lua::setMetatable(L, -1, "Player");
	lua::pushVariant(L, var);

	return scriptInterface->callFunction(2);
}

void Weapon::decrementItemCount(Item* item) {
	uint16_t count = item->getItemCount();
	if (count > 1) {
		g_game.transformItem(item, item->getID(), count - 1);
	} else {
		g_game.internalRemoveItem(item);
	}
}

WeaponMelee::WeaponMelee(LuaScriptInterface* interface) :
	Weapon(interface) {
	params.blockedByArmor = true;
	params.blockedByShield = true;
	params.combatType = COMBAT_PHYSICALDAMAGE;
}

void WeaponMelee::configureWeapon(const ItemType& it) {
	if (it.abilities) {
		elementType = it.abilities->elementType;
		elementDamage = it.abilities->elementDamage;
		params.aggressive = true;
		params.useCharges = true;
	} else {
		elementType = COMBAT_NONE;
		elementDamage = 0;
	}
	Weapon::configureWeapon(it);
}

bool WeaponMelee::useWeapon(Player* player, Item* item, Creature* target) const {
	int32_t damageModifier = playerWeaponCheck(player, target, item->getShootRange());
	if (damageModifier == 0) {
		return false;
	}

	internalUseWeapon(player, item, target, damageModifier);
	return true;
}

bool WeaponMelee::getSkillType(const Player* player, const Item* item,
                              skills_t& skill, uint32_t& skillpoint) const {
	if (player->getAddAttackSkill() && player->getLastAttackBlockType() != BLOCK_IMMUNITY) {
		skillpoint = 1;
	} else {
		skillpoint = 0;
	}

	WeaponType_t weaponType = item->getWeaponType();
	switch (weaponType) {
		case WEAPON_SWORD: {
			skill = SKILL_MELEE;
			return true;
		}

		case WEAPON_CLUB: {
			skill = SKILL_MELEE;
			return true;
		}

		case WEAPON_AXE: {
			skill = SKILL_MELEE;
			return true;
		}

		default:
			break;
	}
	return false;
}

int32_t WeaponMelee::getElementDamage(const Player* player, const Creature*, const Item* item) const {
	return -Weapons::rollElementDamage(player, item, elementType,
		player->getWeaponElementType(item, elementType), SKILL_MELEE,
		player->getPhysicalDamageMultiplier(false), false);
}

// Obrazenia fizyczne broni bialej. Przedzial bierze sie z broni, procenty ze Strength
// i z afiksow calego ekwipunku, mnoznik z wokacji - patrz const.h. Konwersja zabiera
// swoja czesc przedzialu, zanim cokolwiek zostanie wylosowane: to, co znika stad,
// wraca jako obrazenia zywiolem.
int32_t WeaponMelee::getWeaponDamage(const Player* player, const Creature*, const Item* item, bool maxDamage /*= false*/) const {
	const auto range = Weapons::shareOfRange({item->getAttackMin(), item->getAttackMax()},
		player->getPhysicalShare());
	return -Weapons::rollPhysicalDamage(range.first, range.second,
		player->getPhysicalDamageIncrease(SKILL_MELEE),
		player->getPhysicalDamageMultiplier(false), maxDamage);
}

WeaponDistance::WeaponDistance(LuaScriptInterface* interface) :
	Weapon(interface) {
	params.blockedByArmor = true;
	params.combatType = COMBAT_PHYSICALDAMAGE;
}

void WeaponDistance::configureWeapon(const ItemType& it) {
	params.distanceEffect = it.shootType;
	if (params.distanceEffect == CONST_ANI_NONE) {
		// Miotacze nie maja wlasnego shootType - pocisk bierzemy po typie amunicji.
		if (it.ammoType == AMMO_ARROW) {
			params.distanceEffect = CONST_ANI_ARROW;
		} else if (it.ammoType == AMMO_BOLT) {
			params.distanceEffect = CONST_ANI_BOLT;
		}
	}

	if (it.abilities) {
		elementType = it.abilities->elementType;
		elementDamage = it.abilities->elementDamage;
		params.aggressive = true;
		params.useCharges = true;
	} else {
		elementType = COMBAT_NONE;
		elementDamage = 0;
	}

	Weapon::configureWeapon(it);
}

bool WeaponDistance::useWeapon(Player* player, Item* item, Creature* target) const {
	int32_t damageModifier = 0;
	const ItemType& it = Item::items[id];
	if (it.weaponType == WEAPON_AMMO) {
		Item* mainWeaponItem = player->getWeapon(true);
		const Weapon* mainWeapon = g_weapons->getWeapon(mainWeaponItem);
		if (mainWeapon) {
			damageModifier = mainWeapon->playerWeaponCheck(player, target, mainWeaponItem->getShootRange());
		} else if (mainWeaponItem) {
			damageModifier = playerWeaponCheck(player, target, mainWeaponItem->getShootRange());
		}
	} else {
		damageModifier = playerWeaponCheck(player, target, item->getShootRange());
	}

	if (damageModifier == 0) {
		return false;
	}

	// O trafieniu decyduje JEDEN rzut: celnosc strzelca kontra unik celu w
	// Creature::blockHit. Tibiowa tabelka "skill x odleglosc" byla druga, wczesniejsza
	// bramka: po zjechaniu bazy Dexterity do zera dawala zwyklemu lukowi 0% z 2-4 kratek,
	// a luk z wlasnym hitChance (dawny bonus +5%) trafial w 5% strzalow, bo bonus byl
	// brany jako cala szansa. Bonus miotacza idzie teraz do celnosci jako procent
	// "increased" - patrz Player::getAccuracy.
	Weapon::internalUseWeapon(player, item, target, damageModifier);
	return true;
}

int32_t WeaponDistance::getElementDamage(const Player* player, const Creature*, const Item* item) const {
	return -Weapons::rollElementDamage(player, item, elementType,
		player->getWeaponElementType(item, elementType), SKILL_DISTANCE,
		player->getPhysicalDamageMultiplier(true), false);
}

// Jak przy broni bialej, tylko procenty ida z Dexterity. Amunicja doklada swoj przedzial
// do przedzialu luku - odpowiednik sumowania "Adds X to Y Physical Damage" z PoE.
int32_t WeaponDistance::getWeaponDamage(const Player* player, const Creature*, const Item* item, bool maxDamage /*= false*/) const {
	const auto [minDamage, maxValue] = Weapons::shareOfRange(
		Weapons::getPhysicalDamageRange(player, item), player->getPhysicalShare());

	return -Weapons::rollPhysicalDamage(minDamage, maxValue,
		player->getPhysicalDamageIncrease(SKILL_DISTANCE),
		player->getPhysicalDamageMultiplier(true), maxDamage);
}

bool WeaponDistance::getSkillType(const Player* player, const Item*, skills_t& skill, uint32_t& skillpoint) const {
	skill = SKILL_DISTANCE;

	if (player->getAddAttackSkill()) {
		switch (player->getLastAttackBlockType()) {
			case BLOCK_NONE: {
				skillpoint = 2;
				break;
			}

			case BLOCK_DEFENSE:
			case BLOCK_ARMOR: {
				skillpoint = 1;
				break;
			}

			default:
				skillpoint = 0;
				break;
		}
	} else {
		skillpoint = 0;
	}
	return true;
}

bool WeaponWand::configureEvent(const pugi::xml_node& node) {
	if (!Weapon::configureEvent(node)) {
		return false;
	}

	pugi::xml_attribute attr;
	if ((attr = node.attribute("min"))) {
		minChange = pugi::cast<int32_t>(attr.value());
	}

	if ((attr = node.attribute("max"))) {
		maxChange = pugi::cast<int32_t>(attr.value());
	}

	attr = node.attribute("type");
	if (!attr) {
		return true;
	}

	std::string tmpStrValue = boost::algorithm::to_lower_copy<std::string>(attr.as_string());
	if (tmpStrValue == "earth") {
		params.combatType = COMBAT_EARTHDAMAGE;
	} else if (tmpStrValue == "ice") {
		params.combatType = COMBAT_ICEDAMAGE;
	} else if (tmpStrValue == "energy") {
		params.combatType = COMBAT_ENERGYDAMAGE;
	} else if (tmpStrValue == "fire") {
		params.combatType = COMBAT_FIREDAMAGE;
	} else if (tmpStrValue == "death") {
		params.combatType = COMBAT_DEATHDAMAGE;
	} else if (tmpStrValue == "holy") {
		params.combatType = COMBAT_HOLYDAMAGE;
	} else {
		std::cout << "[Warning - WeaponWand::configureEvent] Type \"" << attr.as_string() << "\" does not exist." << std::endl;
	}
	return true;
}

void WeaponWand::configureWeapon(const ItemType& it) {
	params.distanceEffect = it.shootType;

	Weapon::configureWeapon(it);
}

int32_t WeaponWand::getWeaponDamage(const Player*, const Creature*, const Item*, bool maxDamage /*= false*/) const {
	if (maxDamage) {
		return -maxChange;
	}
	return -normal_random(minChange, maxChange);
}
