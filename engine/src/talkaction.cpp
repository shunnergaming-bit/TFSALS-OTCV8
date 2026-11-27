// Copyright 2023 The Forgotten Server Authors. All rights reserved.
// Use of this source code is governed by the GPL-2.0 License that can be found in the LICENSE file.

#include "otpch.h"

#include "player.h"
#include "talkaction.h"

TalkActions::TalkActions()
	: scriptInterface("TalkAction Interface") {
	scriptInterface.initState();
}

TalkActions::~TalkActions() {
	clear(false);
}

void TalkActions::clear(bool fromLua) {
	for (auto it = talkActions.begin(); it != talkActions.end();) {
		if (fromLua == it->second.fromLua) {
			it = talkActions.erase(it);
		} else {
			++it;
		}
	}

	reInitState(fromLua);
}

LuaScriptInterface& TalkActions::getScriptInterface() {
	return scriptInterface;
}

Event_ptr TalkActions::getEvent(const std::string& nodeName) {
	if (!caseInsensitiveEqual(nodeName, "talkaction")) {
		return nullptr;
	}
	return Event_ptr(new TalkAction(&scriptInterface));
}

bool TalkActions::registerEvent(Event_ptr event, const pugi::xml_node&) {
	TalkAction_ptr talkAction{static_cast<TalkAction*>(event.release())}; // event is guaranteed to be a TalkAction
	std::vector<std::string> words = talkAction->getWordsMap();

	for (size_t i = 0; i < words.size(); i++) {
		if (i == words.size() - 1) {
			talkActions.emplace(words[i], std::move(*talkAction));
		} else {
			talkActions.emplace(words[i], *talkAction);
		}
	}

	return true;
}

bool TalkActions::registerLuaEvent(TalkAction* event) {
	TalkAction_ptr talkAction{ event };
	std::vector<std::string> words = talkAction->getWordsMap();

	for (size_t i = 0; i < words.size(); i++) {
		if (i == words.size() - 1) {
			talkActions.emplace(words[i], std::move(*talkAction));
		} else {
			talkActions.emplace(words[i], *talkAction);
		}
	}

	return true;
}

TalkActionResult_t TalkActions::playerSaySpell(Player* player, SpeakClasses type, const std::string& words) const {
	size_t wordsLength = words.length();
	for (auto it = talkActions.begin(); it != talkActions.end();) {
		const std::string& talkactionWords = it->first;
		if (!caseInsensitiveStartsWith(words, talkactionWords)) {
			++it;
			continue;
		}

		std::string param;
		if (wordsLength != talkactionWords.size()) {
			param = words.substr(talkactionWords.size());
			if (param.front() != ' ') {
				++it;
				continue;
			}
			boost::algorithm::trim_left(param);

			std::string separator = it->second.getSeparator();
			if (separator != " ") {
				if (!param.empty()) {
					if (param != separator) {
						++it;
						continue;
					} else {
						param.erase(param.begin());
					}
				}
			}
		}

		// Kontrola dotyczy KAZDEJ rejestracji. Wczesniej obejmowala tylko revscripty
		// (fromLua), a komendy z talkactions.xml nie mialy jak zadeklarowac uprawnien:
		// chronil je wylacznie poczatek handlera i /i, ktory go nie mial, tworzyl
		// przedmioty kazdemu graczowi. XML niesie teraz atrybuty access/accounttype.
		if (it->second.getNeedAccess() && !player->getGroup()->access) {
			return TALKACTION_CONTINUE;
		}

		if (player->getAccountType() < it->second.getRequiredAccountType()) {
			return TALKACTION_CONTINUE;
		}

		if (it->second.executeSay(player, talkactionWords, param, type)) {
			return TALKACTION_CONTINUE;
		} else {
			return TALKACTION_BREAK;
		}
	}
	return TALKACTION_CONTINUE;
}

bool TalkAction::configureEvent(const pugi::xml_node& node) {
	pugi::xml_attribute wordsAttribute = node.attribute("words");
	if (!wordsAttribute) {
		std::cout << "[Error - TalkAction::configureEvent] Missing words for talk action or spell" << std::endl;
		return false;
	}

	pugi::xml_attribute separatorAttribute = node.attribute("separator");
	if (separatorAttribute) {
		separator = separatorAttribute.as_string();
	}

	// access="1": komenda tylko dla grup z dostepem (staff);
	// accounttype="6": minimalny typ konta (wartosci AccountType_t, 6 = GOD).
	if (pugi::xml_attribute accessAttribute = node.attribute("access")) {
		needAccess = accessAttribute.as_bool();
	}

	if (pugi::xml_attribute accountTypeAttribute = node.attribute("accounttype")) {
		const uint32_t accountType = accountTypeAttribute.as_uint();
		if (accountType < ACCOUNT_TYPE_NORMAL || accountType > ACCOUNT_TYPE_GOD) {
			std::cout << "[Error - TalkAction::configureEvent] Invalid accounttype for talk action: " << wordsAttribute.as_string() << std::endl;
			return false;
		}
		requiredAccountType = static_cast<AccountType_t>(accountType);
	}

	for (auto word : explodeString(wordsAttribute.as_string(), ";")) {
		setWords(word);
	}
	return true;
}

bool TalkAction::executeSay(Player* player, const std::string& words, const std::string& param, SpeakClasses type) const {
	//onSay(player, words, param, type)
	if (!lua::reserveScriptEnv()) {
		std::cout << "[Error - TalkAction::executeSay] Call stack overflow" << std::endl;
		return false;
	}

	ScriptEnvironment* env = lua::getScriptEnv();
	env->setScriptId(scriptId, scriptInterface);

	lua_State* L = scriptInterface->getLuaState();

	scriptInterface->pushFunction(scriptId);

	lua::pushUserdata(L, player);
	lua::setMetatable(L, -1, "Player");

	lua::pushString(L, words);
	lua::pushString(L, param);
	lua_pushnumber(L, type);

	return scriptInterface->callFunction(4);
}