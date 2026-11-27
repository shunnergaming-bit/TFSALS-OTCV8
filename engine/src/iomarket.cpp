// Copyright 2023 The Forgotten Server Authors. All rights reserved.
// Use of this source code is governed by the GPL-2.0 License that can be found in the LICENSE file.

#include "otpch.h"
#include <openssl/rand.h>

#include "iomarket.h"

#include "configmanager.h"
#include "databasetasks.h"
#include "game.h"
#include "inbox.h"
#include "iologindata.h"
#include "scheduler.h"

extern Game g_game;

namespace {

std::map<uint16_t, MarketStatistics> purchaseStatistics;
std::map<uint16_t, MarketStatistics> saleStatistics;

} // namespace

namespace IOMarket {

 std::string ensureInstanceId(Item* item) {
  if (!item || item->getRarity() == 0) return {};
  if (auto* attribute = item->getCustomAttribute("instance_id")) {
   const auto* id = boost::get<std::string>(&attribute->value);
   if (id && !id->empty()) return *id;
  }
  unsigned char bytes[16];
  if (RAND_bytes(bytes, sizeof(bytes)) != 1) return {};
  std::string id = "R-";
  constexpr char hex[] = "0123456789abcdef";
  for (auto byte : bytes) { id += hex[byte >> 4]; id += hex[byte & 15]; }
  item->setCustomAttribute("instance_id", id);
  return id;
 }


	Item* restoreItem(uint16_t itemId, uint16_t amount, std::string_view attributes) {
		const ItemType& type = Item::items[itemId];
		Item* item = Item::CreateItem(itemId, type.stackable ? amount : (type.charges ? type.charges : -1));
		if (!item) return nullptr;
		if (!attributes.empty()) {
			PropStream stream;
			stream.init(attributes.data(), attributes.size());
			if (!item->unserializeAttr(stream)) { delete item; return nullptr; }
		}
		if (type.stackable) item->setItemCount(amount);
		return item;
	}


	// Limity odczytow marketu. Bez nich lista jednego typu rosla az do przepelnienia
	// pojedynczej wiadomosci (ok. 24 KB), a "browse all" odtwarzalo synchronicznie
	// kazda oferte na serwerze. Lista typu: 200 ofert na strone x ~45 B miesci sie
	// w pakiecie z zapasem; przy limicie zostaja NAJLEPSZE ceny.
	constexpr uint32_t MARKET_ITEM_OFFERS_LIMIT = 200;
	// "Browse all" pokazuje najnowsze oferty; idzie paczkami po 10, wiec limit
	// ogranicza prace watku gry, nie rozmiar pakietu.
	constexpr uint32_t MARKET_BROWSE_ALL_LIMIT = 500;
	// Tyle wpisow historii na strone miesci protokol (ProtocolGame::sendMarketBrowseOwnHistory).
	constexpr uint32_t MARKET_HISTORY_LIMIT = 810;

	MarketOfferList getActiveOffers(MarketAction_t action, uint16_t itemId) {
		MarketOfferList offerList;

		static constexpr std::string_view columns = "`id`, `itemtype`, `attributes`, `amount`, `price`, `created`, `anonymous`, (SELECT `name` FROM `players` WHERE `id` = `player_id`) AS `player_name`";
		std::string query;
		if (itemId == 0) {
			// najnowsze oferty, oddane w dotychczasowej kolejnosci (od najstarszej)
			query = fmt::format("SELECT * FROM (SELECT {:s} FROM `market_offers` WHERE `sale` = {:d} ORDER BY `id` DESC LIMIT {:d}) AS `recent` ORDER BY `id`", columns, std::to_underlying(action), MARKET_BROWSE_ALL_LIMIT);
		} else {
			query = fmt::format("SELECT {:s} FROM `market_offers` WHERE `sale` = {:d} AND `itemtype` = {:d} ORDER BY `price` {:s}, `id` LIMIT {:d}", columns, std::to_underlying(action), itemId, action == MARKETACTION_BUY ? "DESC" : "ASC", MARKET_ITEM_OFFERS_LIMIT);
		}

		DBResult_ptr result = Database::getInstance().storeQuery(query);
		if (!result) {
			return offerList;
		}

		const int32_t marketOfferDuration = getNumber(ConfigManager::MARKET_OFFER_DURATION);

		do {
			MarketOffer offer;
			offer.amount = result->getNumber<uint16_t>("amount");
			offer.price = result->getNumber<uint32_t>("price");
			offer.timestamp = result->getNumber<uint32_t>("created") + marketOfferDuration;
			offer.counter = result->getNumber<uint32_t>("id") & 0xFFFF;
			offer.itemId = result->getNumber<uint16_t>("itemtype");
			offer.attributes = result->getString("attributes");
			if (result->getNumber<uint16_t>("anonymous") == 0) {
				offer.playerName = result->getString("player_name");
			} else {
				offer.playerName = "Anonymous";
			}
			offerList.push_back(offer);
		} while (result->next());
		return offerList;
	}

	MarketOfferList getOwnOffers(MarketAction_t action, uint32_t playerId) {
		MarketOfferList offerList;

		const int32_t marketOfferDuration = getNumber(ConfigManager::MARKET_OFFER_DURATION);

		DBResult_ptr result = Database::getInstance().storeQuery(fmt::format("SELECT `id`, `amount`, `price`, `created`, `itemtype` FROM `market_offers` WHERE `player_id` = {:d} AND `sale` = {:d}", playerId, std::to_underlying(action)));
		if (!result) {
			return offerList;
		}

		do {
			MarketOffer offer;
			offer.amount = result->getNumber<uint16_t>("amount");
			offer.price = result->getNumber<uint32_t>("price");
			offer.timestamp = result->getNumber<uint32_t>("created") + marketOfferDuration;
			offer.counter = result->getNumber<uint32_t>("id") & 0xFFFF;
			offer.itemId = result->getNumber<uint16_t>("itemtype");
			offerList.push_back(offer);
		} while (result->next());
		return offerList;
	}

	HistoryMarketOfferList getOwnHistory(MarketAction_t action, uint32_t playerId) {
		HistoryMarketOfferList offerList;

		// Najnowsze wpisy; wczesniej szla cala historia, a protokol ucinal jej KONIEC.
		DBResult_ptr result = Database::getInstance().storeQuery(fmt::format("SELECT `itemtype`, `amount`, `price`, `expires_at`, `state` FROM `market_history` WHERE `player_id` = {:d} AND `sale` = {:d} ORDER BY `id` DESC LIMIT {:d}", playerId, std::to_underlying(action), MARKET_HISTORY_LIMIT));
		if (!result) {
			return offerList;
		}

		do {
			HistoryMarketOffer offer;
			offer.itemId = result->getNumber<uint16_t>("itemtype");
			offer.amount = result->getNumber<uint16_t>("amount");
			offer.price = result->getNumber<uint32_t>("price");
			offer.timestamp = result->getNumber<uint32_t>("expires_at");

			MarketOfferState_t offerState = static_cast<MarketOfferState_t>(result->getNumber<uint16_t>("state"));
			if (offerState == OFFERSTATE_ACCEPTEDEX) {
				offerState = OFFERSTATE_ACCEPTED;
			}

			offer.state = offerState;

			offerList.push_back(offer);
		} while (result->next());
		return offerList;
	}

	void processExpiredOffers(DBResult_ptr result, bool) {
		if (!result) {
			return;
		}

		do {
			// The expiry query is asynchronous; an offer may have been partly bought since it ran.
			auto expired = Database::getInstance().storeQuery(fmt::format("SELECT `id`, `attributes`, `amount`, `price`, `itemtype`, `player_id`, `sale` FROM `market_offers` WHERE `id` = {:d}", result->getNumber<uint32_t>("id")));
			if (!expired) continue;
			std::string expiredAttributes(expired->getString("attributes"));
			if (expired->getNumber<uint16_t>("sale") == MARKETACTION_SELL) {
				std::unique_ptr<Item> check(restoreItem(expired->getNumber<uint16_t>("itemtype"), 1, expired->getString("attributes")));
				if (!check) continue;
    if (check->getRarity() && !check->getCustomAttribute("instance_id")) {
     PropWriteStream stream;
     check->serializeAttr(stream);
     expiredAttributes = stream.getStream();
     auto& db = Database::getInstance();
     if (!db.executeQuery(fmt::format("UPDATE market_offers SET attributes={} WHERE id={}", db.escapeString(expiredAttributes), expired->getNumber<uint32_t>("id")))) continue;
    }
			}
			const uint32_t offerId = expired->getNumber<uint32_t>("id");
			const uint32_t playerId = expired->getNumber<uint32_t>("player_id");
			const uint16_t amount = expired->getNumber<uint16_t>("amount");
			if (expired->getNumber<uint16_t>("sale") == 1) {
				const ItemType& itemType = Item::items[expired->getNumber<uint16_t>("itemtype")];
				if (itemType.id == 0) {
					continue;
				}

				// Wlasciciel musi dac sie wczytac ZANIM oferta zniknie z bazy. W odwrotnej
				// kolejnosci nieudane wczytanie gubilo przedmiot; teraz oferta czeka na
				// nastepny przebieg.
				Player* player = g_game.getPlayerByGUID(playerId);
				if (!player) {
					player = new Player(nullptr);
					if (!IOLoginData::loadPlayerById(player, playerId)) {
						delete player;
						continue;
					}
				}

				if (!moveOfferToHistory(offerId, OFFERSTATE_EXPIRED)) {
					if (player->isOffline()) {
						delete player;
					}
					continue;
				}

				if (itemType.stackable) {
					uint16_t tmpAmount = amount;
					while (tmpAmount > 0) {
						uint16_t stackCount = std::min<uint16_t>(ITEM_STACK_SIZE, tmpAmount);
						Item* item = restoreItem(itemType.id, stackCount, expiredAttributes);
						if (!item) break;
						if (g_game.internalAddItem(player->getInbox().get(), item, INDEX_WHEREEVER, FLAG_NOLIMIT) != RETURNVALUE_NOERROR) {
							delete item;
							break;
						}

						tmpAmount -= stackCount;
					}
					if (tmpAmount != 0) {
						std::cout << "[Error - IOMarket::processExpiredOffers] Offer " << offerId << ": " << tmpAmount << "x item " << itemType.id << " not returned to player " << playerId << '.' << std::endl;
					}
				} else {
					uint16_t returned = 0;
					for (; returned < amount; ++returned) {
						Item* item = restoreItem(itemType.id, 1, expiredAttributes);
						if (!item) break;
						if (g_game.internalAddItem(player->getInbox().get(), item, INDEX_WHEREEVER, FLAG_NOLIMIT) != RETURNVALUE_NOERROR) {
							delete item;
							break;
						}
					}
					if (returned != amount) {
						std::cout << "[Error - IOMarket::processExpiredOffers] Offer " << offerId << ": " << (amount - returned) << "x item " << itemType.id << " not returned to player " << playerId << '.' << std::endl;
					}
				}

				if (player->isOffline()) {
					if (!IOLoginData::savePlayer(player)) {
						std::cout << "[Error - IOMarket::processExpiredOffers] Offer " << offerId << ": failed to save player " << playerId << " after returning " << amount << "x item " << itemType.id << '.' << std::endl;
					}
					delete player;
				}
			} else {
				if (!moveOfferToHistory(offerId, OFFERSTATE_EXPIRED)) {
					continue;
				}

				uint64_t totalPrice = expired->getNumber<uint64_t>("price") * amount;

				Player* player = g_game.getPlayerByGUID(playerId);
				if (player) {
					player->setBankBalance(player->getBankBalance() + totalPrice);
				} else if (!IOLoginData::increaseBankBalance(playerId, totalPrice)) {
					std::cout << "[Error - IOMarket::processExpiredOffers] Offer " << offerId << ": failed to refund " << totalPrice << " gold to player " << playerId << '.' << std::endl;
				}
			}
		} while (result->next());
	}

	void checkExpiredOffers() {
		const time_t lastExpireDate = time(nullptr) - getNumber(ConfigManager::MARKET_OFFER_DURATION);

		g_databaseTasks.addTask(fmt::format("SELECT `id`, `attributes`, `amount`, `price`, `itemtype`, `player_id`, `sale` FROM `market_offers` WHERE `created` <= {:d}", lastExpireDate), processExpiredOffers, true);

		int32_t checkExpiredMarketOffersEachMinutes = getNumber(ConfigManager::CHECK_EXPIRED_MARKET_OFFERS_EACH_MINUTES);
		if (checkExpiredMarketOffersEachMinutes <= 0) {
			return;
		}

		g_scheduler.addEvent(createSchedulerTask(checkExpiredMarketOffersEachMinutes * 60 * 1000, &checkExpiredOffers));
	}

	uint32_t getPlayerOfferCount(uint32_t playerId) {
		DBResult_ptr result = Database::getInstance().storeQuery(fmt::format("SELECT COUNT(*) AS `count` FROM `market_offers` WHERE `player_id` = {:d}", playerId));
		if (!result) {
			return 0;
		}
		return result->getNumber<int32_t>("count");
	}

	MarketOfferEx getOfferByCounter(uint32_t timestamp, uint16_t counter) {
		MarketOfferEx offer;

		const int32_t created = timestamp - getNumber(ConfigManager::MARKET_OFFER_DURATION);

		DBResult_ptr result = Database::getInstance().storeQuery(fmt::format("SELECT `id`, `attributes`, `sale`, `itemtype`, `amount`, `created`, `price`, `player_id`, `anonymous`, (SELECT `name` FROM `players` WHERE `id` = `player_id`) AS `player_name` FROM `market_offers` WHERE `created` = {:d} AND (`id` & 65535) = {:d} LIMIT 1", created, counter));
		if (!result) {
			offer.id = 0;
			offer.playerId = 0;
			return offer;
		}

		offer.id = result->getNumber<uint32_t>("id");
		offer.attributes = result->getString("attributes");
  if (!offer.attributes.empty()) {
   std::unique_ptr<Item> instance(restoreItem(result->getNumber<uint16_t>("itemtype"), 1, offer.attributes));
   if (instance && instance->getRarity() && !instance->getCustomAttribute("instance_id")) {
    PropWriteStream stream;
    instance->serializeAttr(stream);
    offer.attributes = stream.getStream();
    auto& db = Database::getInstance();
    if (!db.executeQuery(fmt::format("UPDATE market_offers SET attributes={} WHERE id={}", db.escapeString(offer.attributes), offer.id))) {
     offer.id = 0;
     return offer;
    }
   }
  }

		offer.type = static_cast<MarketAction_t>(result->getNumber<uint16_t>("sale"));
		offer.amount = result->getNumber<uint16_t>("amount");
		offer.counter = result->getNumber<uint32_t>("id") & 0xFFFF;
		offer.timestamp = result->getNumber<uint32_t>("created");
		offer.price = result->getNumber<uint32_t>("price");
		offer.itemId = result->getNumber<uint16_t>("itemtype");
		offer.playerId = result->getNumber<uint32_t>("player_id");
		if (result->getNumber<uint16_t>("anonymous") == 0) {
			offer.playerName = result->getString("player_name");
		} else {
			offer.playerName = "Anonymous";
		}
		return offer;
	}

	bool createOffer(uint32_t playerId, MarketAction_t action, uint32_t itemId, uint16_t amount, uint32_t price, bool anonymous, const std::string& attributes) {
		auto& db = Database::getInstance();
		return db.executeQuery(fmt::format("INSERT INTO `market_offers` (`player_id`, `sale`, `itemtype`, `amount`, `price`, `created`, `anonymous`, `attributes`) VALUES ({:d}, {:d}, {:d}, {:d}, {:d}, {:d}, {:d}, {})", playerId, std::to_underlying(action), itemId, amount, price, time(nullptr), anonymous, db.escapeString(attributes)));
	}

	// Obie zwracaja wynik zapytania: wolajacy przenosi pieniadze i przedmioty dopiero
	// PO udanej zmianie oferty. Inaczej nieudany zapis zostawial oferte do ponownego uzycia.
	bool acceptOffer(uint32_t offerId, uint16_t amount) {
		return Database::getInstance().executeQuery(fmt::format("UPDATE `market_offers` SET `amount` = `amount` - {:d} WHERE `id` = {:d} AND `amount` >= {:d}", amount, offerId, amount));
	}

	bool deleteOffer(uint32_t offerId) {
		return Database::getInstance().executeQuery(fmt::format("DELETE FROM `market_offers` WHERE `id` = {:d}", offerId));
	}

	void appendHistory(uint32_t playerId, MarketAction_t action, uint16_t itemId, uint16_t amount, uint32_t price, time_t timestamp, MarketOfferState_t state, const std::string& attributes) {
		g_databaseTasks.addTask(fmt::format("INSERT INTO `market_history` (`player_id`, `sale`, `itemtype`, `amount`, `price`, `expires_at`, `inserted`, `state`, `attributes`) VALUES ({:d}, {:d}, {:d}, {:d}, {:d}, {:d}, {:d}, {:d}, {})", playerId, std::to_underlying(action), itemId, amount, price, timestamp, time(nullptr), std::to_underlying(state), Database::getInstance().escapeString(attributes)));
	}

	bool moveOfferToHistory(uint32_t offerId, MarketOfferState_t state) {
		const int32_t marketOfferDuration = getNumber(ConfigManager::MARKET_OFFER_DURATION);

		Database& db = Database::getInstance();

		DBResult_ptr result = db.storeQuery(fmt::format("SELECT `attributes`, `player_id`, `sale`, `itemtype`, `amount`, `price`, `created` FROM `market_offers` WHERE `id` = {:d}", offerId));
		if (!result) {
			return false;
		}

		if (!db.executeQuery(fmt::format("DELETE FROM `market_offers` WHERE `id` = {:d}", offerId))) {
			return false;
		}

		appendHistory(result->getNumber<uint32_t>("player_id"), static_cast<MarketAction_t>(result->getNumber<uint16_t>("sale")), result->getNumber<uint16_t>("itemtype"), result->getNumber<uint16_t>("amount"), result->getNumber<uint32_t>("price"), result->getNumber<uint32_t>("created") + marketOfferDuration, state, std::string(result->getString("attributes")));
		return true;
	}

	void updateStatistics() {
		DBResult_ptr result = Database::getInstance().storeQuery(fmt::format("SELECT `sale` AS `sale`, `itemtype` AS `itemtype`, COUNT(`price`) AS `num`, MIN(`price`) AS `min`, MAX(`price`) AS `max`, SUM(`price`) AS `sum` FROM `market_history` WHERE `state` = {:d} GROUP BY `itemtype`, `sale`", std::to_underlying(OFFERSTATE_ACCEPTED)));
		if (!result) {
			return;
		}

		do {
			MarketStatistics* statistics;
			if (result->getNumber<uint16_t>("sale") == MARKETACTION_BUY) {
				statistics = &purchaseStatistics[result->getNumber<uint16_t>("itemtype")];
			} else {
				statistics = &saleStatistics[result->getNumber<uint16_t>("itemtype")];
			}

			statistics->numTransactions = result->getNumber<uint32_t>("num");
			statistics->lowestPrice = result->getNumber<uint32_t>("min");
			statistics->totalPrice = result->getNumber<uint64_t>("sum");
			statistics->highestPrice = result->getNumber<uint32_t>("max");
		} while (result->next());
	}

	MarketStatistics* getPurchaseStatistics(uint16_t itemId) {
		auto it = purchaseStatistics.find(itemId);
		if (it == purchaseStatistics.end()) {
			return nullptr;
		}
		return &it->second;
	}

	MarketStatistics* getSaleStatistics(uint16_t itemId) {
		auto it = saleStatistics.find(itemId);
		if (it == saleStatistics.end()) {
			return nullptr;
		}
		return &it->second;
	}

} // namespace IOMarket