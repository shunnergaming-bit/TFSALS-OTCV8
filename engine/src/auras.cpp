// Copyright 2023 The Forgotten Server Authors. All rights reserved.
// Use of this source code is governed by the GPL-2.0 License that can be found in the LICENSE file.

#include "otpch.h"

#include "auras.h"

#include "const.h"
#include "pugicast.h"
#include "tools.h"

bool Auras::reload() {
	// loadFromXml podmienia rejestr dopiero po udanym wczytaniu - zepsuty XML przy reloadzie
	// zostawia stare aury zamiast zdjac je wszystkim graczom. Nikt nie trzyma wskaznikow
	// do elementow wektora (gracz pamieta id w storage, outfit niesie clientId).
	return loadFromXml();
}

bool Auras::loadFromXml() {
	pugi::xml_document doc;
	pugi::xml_parse_result result = doc.load_file("data/XML/auras.xml");
	if (!result) {
		printXMLError("Error - Auras::loadFromXml", "data/XML/auras.xml", result);
		return false;
	}

	std::vector<Aura> loaded;
	for (auto auraNode : doc.child("auras").children()) {
		uint32_t nodeId = pugi::cast<uint32_t>(auraNode.attribute("id").value());
		if (nodeId == 0 || nodeId > AURA_MAX_ID) {
			std::cout << "[Notice - Auras::loadFromXml] Aura id \"" << nodeId << "\" is not within 1 and " << AURA_MAX_ID << " range" << std::endl;
			continue;
		}

		// clientId 0 znaczy "brak aury" w protokole, a dwa wpisy z tym samym clientId
		// bylyby nie do odroznienia w pakiecie zmiany outfitu.
		uint32_t clientId = pugi::cast<uint32_t>(auraNode.attribute("clientid").value());
		if (clientId == 0 || clientId > std::numeric_limits<uint16_t>::max()) {
			std::cout << "[Notice - Auras::loadFromXml] Aura id " << nodeId << " has invalid clientid \"" << clientId << "\"" << std::endl;
			continue;
		}

		const auto auraId = static_cast<uint16_t>(nodeId);
		const auto lookType = static_cast<uint16_t>(clientId);

		bool duplicate = std::any_of(loaded.begin(), loaded.end(), [auraId, lookType](const Aura& aura) {
			return aura.id == auraId || aura.clientId == lookType;
		});
		if (duplicate) {
			std::cout << "[Notice - Auras::loadFromXml] Duplicate aura id or clientid (id " << nodeId << ", clientid " << clientId << ")" << std::endl;
			continue;
		}

		loaded.emplace_back(auraId, lookType, auraNode.attribute("name").as_string(), auraNode.attribute("premium").as_bool());
	}

	loaded.shrink_to_fit();
	auras = std::move(loaded);
	return true;
}

const Aura* Auras::getAuraByID(uint16_t id) const {
	auto it = std::find_if(auras.begin(), auras.end(), [id](const Aura& aura) {
		return aura.id == id;
	});

	return it != auras.end() ? &*it : nullptr;
}

const Aura* Auras::getAuraByName(const std::string& name) const {
	for (const auto& aura : auras) {
		if (caseInsensitiveEqual(name, aura.name)) {
			return &aura;
		}
	}

	return nullptr;
}

const Aura* Auras::getAuraByClientID(uint16_t clientId) const {
	auto it = std::find_if(auras.begin(), auras.end(), [clientId](const Aura& aura) {
		return aura.clientId == clientId;
	});

	return it != auras.end() ? &*it : nullptr;
}
