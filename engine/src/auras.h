// Copyright 2023 The Forgotten Server Authors. All rights reserved.
// Use of this source code is governed by the GPL-2.0 License that can be found in the LICENSE file.

#ifndef FS_AURAS_H
#define FS_AURAS_H

// Rejestr aur (data/XML/auras.xml), wzorowany na Mounts. Aura to looktype z Tibia.dat
// (kategoria creature) rysowany przez klienta razem z outfitem postaci - patrz
// notes/22-aury-i-sztandary.md.
struct Aura {
	Aura(uint16_t id, uint16_t clientId, std::string name, bool premium) :
		name(std::move(name)), clientId(clientId), id(id), premium(premium) {}

	std::string name;
	uint16_t clientId; // looktype w Tibia.dat - to idzie do klienta
	uint16_t id;       // stale id z XML-a - to siedzi w storage gracza
	bool premium;
};

class Auras {
	public:
		bool reload();
		bool loadFromXml();
		const Aura* getAuraByID(uint16_t id) const;
		const Aura* getAuraByName(const std::string& name) const;
		const Aura* getAuraByClientID(uint16_t clientId) const;

		const std::vector<Aura>& getAuras() const {
			return auras;
		}

	private:
		std::vector<Aura> auras;
};

#endif // FS_AURAS_H
