// Copyright 2023 The Forgotten Server Authors. All rights reserved.
// Use of this source code is governed by the GPL-2.0 License that can be found in the LICENSE file.

#include "otpch.h"

#include "protocollogin.h"

#include "ban.h"
#include "configmanager.h"
#include "game.h"
#include "iologindata.h"
#include "outputmessage.h"
#include "passwordtasks.h"
#include "tasks.h"

extern Game g_game;

namespace {

	std::string decodeSecret(std::string_view secret) {
		// simple base32 decoding
		std::string key;
		key.reserve(10);

		uint32_t buffer = 0, left = 0;
		for (const auto& ch : secret) {
			buffer <<= 5;
			if (ch >= 'A' && ch <= 'Z') {
				buffer |= (ch & 0x1F) - 1;
			} else if (ch >= '2' && ch <= '7') {
				buffer |= ch - 24;
			} else {
				// if a key is broken, return empty and the comparison will always be false since the token must not be
				// empty
				return {};
			}

			left += 5;
			if (left >= 8) {
				left -= 8;
				key.push_back(static_cast<char>(buffer >> left));
			}
		}

		return key;
	}

} // namespace

void ProtocolLogin::disconnectClient(const std::string& message, uint16_t version) {
	auto output = net::make_output_message();

	output->addByte(version >= 1076 ? 0x0B : 0x0A);
	output->addString(message);
	send(output);

	disconnect();
}

void ProtocolLogin::getCharacterList(const std::string& accountName, const std::string& password, const std::string& token, uint16_t version) {
	// Licznik nieudanych logowan (passwordtasks.h): zablokowany adres albo konto odpada, zanim
	// cokolwiek trafi do bazy i do kolejki sprawdzania hasel.
	const std::string address = getIP().to_string();
	if (const uint32_t wait = loginAttemptBlockedFor(address, accountName)) {
		disconnectClient(fmt::format("Too many failed login attempts. Please wait {:d} seconds and try again.", wait), version);
		return;
	}

	Database& db = Database::getInstance();

	// Nieznane konto dostaje atrape skrotu: sprawdzenie trwa tyle samo, wiec czas
	// odpowiedzi nie zdradza, czy konto istnieje.
	uint32_t accountId = 0;
	std::string storedPassword{dummyPasswordHash()};

	DBResult_ptr result = db.storeQuery(fmt::format("SELECT `id`, `password` FROM `accounts` WHERE `name` = {:s}", db.escapeString(accountName)));
	if (result) {
		accountId = result->getNumber<uint32_t>("id");
		storedPassword = result->getString("password");
	}

	// Skrot hasla liczy watek z puli, a nie watek gry; dalszy ciag wraca przez dispatcher.
	const bool queued = addPasswordTask([=, thisPtr = std::static_pointer_cast<ProtocolLogin>(shared_from_this())]() {
		bool needsRehash = false;
		const bool valid = verifyPassword(password, storedPassword, &needsRehash) && accountId != 0;
		// Konto ze starym SHA-1 (albo inna liczba iteracji) dostaje nowy skrot przy okazji.
		std::string upgradedPassword = (valid && needsRehash) ? hashPassword(password) : std::string{};

		g_dispatcher.addTask([=, upgradedPassword = std::move(upgradedPassword)]() {
			recordLoginAttempt(address, accountName, valid);
			if (!valid) {
				thisPtr->disconnectClient("Account name or password is not correct.", version);
				return;
			}

			thisPtr->sendCharacterList(accountId, storedPassword, upgradedPassword, accountName, password, token, version);
		});
	});

	if (!queued) {
		disconnectClient("Too many login attempts. Please try again in a moment.", version);
	}
}

void ProtocolLogin::sendCharacterList(uint32_t accountId, const std::string& storedPassword, const std::string& upgradedPassword, const std::string& accountName, const std::string& password, const std::string& token, uint16_t version) {
	Database& db = Database::getInstance();

	DBResult_ptr result = db.storeQuery(fmt::format("SELECT `id`, `secret`, `premium_ends_at` FROM `accounts` WHERE `id` = {:d}", accountId));
	if (!result) {
		disconnectClient("Account name or password is not correct.", version);
		return;
	}

	if (!upgradedPassword.empty()) {
		// Warunek na stary skrot: jezeli haslo zmienilo sie w miedzyczasie, zostaje nowe.
		db.executeQuery(fmt::format("UPDATE `accounts` SET `password` = {:s} WHERE `id` = {:d} AND `password` = {:s}", db.escapeString(upgradedPassword), accountId, db.escapeString(storedPassword)));
	}

	auto id = result->getNumber<uint32_t>("id");
	const std::string storedSecret{result->getString("secret")};
	auto key = decodeSecret(storedSecret);
	if (key.empty() && !storedSecret.empty()) {
		// Niepusty, ale nieczytelny sekret nie moze oznaczac "2FA wylaczone".
		std::cout << "[Error - ProtocolLogin::getCharacterList] Account " << id << " has a malformed 2FA secret - login refused." << std::endl;
		disconnectClient("Two-factor authentication is misconfigured for this account. Please contact the administrator.", version);
		return;
	}
	auto premiumEndsAt = result->getNumber<time_t>("premium_ends_at");

	std::vector<std::string> characters = {};
	result = db.storeQuery(fmt::format("SELECT `name` FROM `players` WHERE `account_id` = {:d} AND `deletion` = 0 ORDER BY `name` ASC", id));
	if (result) {
		do {
			characters.emplace_back(result->getString("name"));
		} while (result->next());
	}

	uint32_t ticks = time(nullptr) / AUTHENTICATOR_PERIOD;

	auto output = net::make_output_message();
	if (!key.empty()) {
		if (token.empty() || !(token == generateToken(key, ticks) || token == generateToken(key, ticks - 1) || token == generateToken(key, ticks + 1))) {
			output->addByte(0x0D);
			output->addByte(0);
			send(output);
			disconnect();
			return;
		}
		output->addByte(0x0C);
		output->addByte(0);
	}

	const std::string& motd = getString(ConfigManager::MOTD);
	if (!motd.empty()) {
		//Add MOTD
		output->addByte(0x14);
		output->addString(fmt::format("{:d}\n{:s}", g_game.getMotdNum(), motd));
	}

	//Add session key
	output->addByte(0x28);
	output->addString(accountName + "\n" + password + "\n" + token + "\n" + std::to_string(ticks));

	//Add char list
	output->addByte(0x64);

	uint8_t size = std::min<size_t>(std::numeric_limits<uint8_t>::max(), characters.size());

	if (getBoolean(ConfigManager::ONLINE_OFFLINE_CHARLIST)) {
		output->addByte(2); // number of worlds

		for (uint8_t i = 0; i < 2; i++) {
			output->addByte(i); // world id
			output->addString(i == 0 ? "Offline" : "Online");
			output->addString(getString(ConfigManager::IP));
			output->add<uint16_t>(getNumber(ConfigManager::GAME_PORT));
			output->addByte(0);
		}
	} else {
		output->addByte(1); // number of worlds
		output->addByte(0); // world id
		output->addString(getString(ConfigManager::SERVER_NAME));
		output->addString(getString(ConfigManager::IP));
		output->add<uint16_t>(getNumber(ConfigManager::GAME_PORT));
		output->addByte(0);
	}

	output->addByte(size);
	for (uint8_t i = 0; i < size; i++) {
		const auto& character = characters[i];
		if (getBoolean(ConfigManager::ONLINE_OFFLINE_CHARLIST)) {
			output->addByte(g_game.getPlayerByName(character) ? 1 : 0);
		} else {
			output->addByte(0);
		}
		output->addString(character);
	}

	//Add premium days
	output->addByte(0);
	if (getBoolean(ConfigManager::FREE_PREMIUM)) {
		output->addByte(1);
		output->add<uint32_t>(0);
	} else {
		output->addByte(premiumEndsAt > time(nullptr) ? 1 : 0);
		output->add<uint32_t>(premiumEndsAt);
	}

	send(output);

	disconnect();
}

void ProtocolLogin::onRecvFirstMessage(NetworkMessage& msg) {
	if (g_game.getGameState() == GAME_STATE_SHUTDOWN) {
		disconnect();
		return;
	}

	msg.skipBytes(2); // client OS

	uint16_t version = msg.get<uint16_t>();
	if (version >= 971) {
		msg.skipBytes(17);
	} else {
		msg.skipBytes(12);
	}
	/*
	 * Skipped bytes:
	 * 4 bytes: protocolVersion
	 * 12 bytes: dat, spr, pic signatures (4 bytes each)
	 * 1 byte: 0
	 */

	if (version <= 760) {
		disconnectClient(fmt::format("Only clients with protocol {:s} allowed!", CLIENT_VERSION_STR), version);
		return;
	}

	if (!Protocol::RSA_decrypt(msg)) {
		disconnect();
		return;
	}

	xtea::key key;
	key[0] = msg.get<uint32_t>();
	key[1] = msg.get<uint32_t>();
	key[2] = msg.get<uint32_t>();
	key[3] = msg.get<uint32_t>();
	enableXTEAEncryption();
	setXTEAKey(std::move(key));

	if (version < CLIENT_VERSION_MIN || version > CLIENT_VERSION_MAX) {
		disconnectClient(fmt::format("Only clients with protocol {:s} allowed!", CLIENT_VERSION_STR), version);
		return;
	}

	if (g_game.getGameState() == GAME_STATE_STARTUP) {
		disconnectClient("Gameworld is starting up. Please wait.", version);
		return;
	}

	if (g_game.getGameState() == GAME_STATE_MAINTAIN) {
		disconnectClient("Gameworld is under maintenance.\nPlease re-connect in a while.", version);
		return;
	}

	auto connection = getConnection();
	if (!connection) {
		return;
	}

	if (const auto& banInfo = IOBan::getIpBanInfo(connection->getIP())) {
		disconnectClient(fmt::format("Your IP has been banned until {:s} by {:s}.\n\nReason specified:\n{:s}", formatDateShort(banInfo->expiresAt), banInfo->bannedBy, banInfo->reason), version);
		return;
	}

	auto accountName = msg.getString();
	if (accountName.empty()) {
		disconnectClient("Invalid account name.", version);
		return;
	}

	auto password = msg.getString();
	if (password.empty()) {
		disconnectClient("Invalid password.", version);
		return;
	}

	// read authenticator token and stay logged in flag from last bytes
	msg.skipBytes(msg.getRemainingBufferLength() - Protocol::RSA_BUFFER_LENGTH);
	if (!Protocol::RSA_decrypt(msg)) {
		disconnectClient("Invalid authentication token.", version);
		return;
	}

	auto authToken = msg.getString();

	g_dispatcher.addTask([=, thisPtr = std::static_pointer_cast<ProtocolLogin>(shared_from_this()), accountName = std::string{accountName}, password = std::string{password}, authToken = std::string{authToken}]() {
		thisPtr->getCharacterList(accountName, password, authToken, version);
	});
}