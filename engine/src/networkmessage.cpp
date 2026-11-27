// Copyright 2023 The Forgotten Server Authors. All rights reserved.
// Use of this source code is governed by the GPL-2.0 License that can be found in the LICENSE file.

#include "otpch.h"

#include "networkmessage.h"

#include "container.h"

#include <boost/locale.hpp>

std::string NetworkMessage::getString(uint16_t stringLen /* = 0*/) {
	if (stringLen == 0) {
		stringLen = get<uint16_t>();
	}

	if (!canRead(stringLen)) {
		return {};
	}

	auto it = buffer.data() + info.position;
	info.position += stringLen;
	std::string_view latin1Str{reinterpret_cast<char*>(it), stringLen};
	return boost::locale::conv::to_utf<char>(latin1Str.data(), latin1Str.data() + latin1Str.size(), "ISO-8859-1", boost::locale::conv::skip);
}

Position NetworkMessage::getPosition() {
	Position pos;
	pos.x = get<uint16_t>();
	pos.y = get<uint16_t>();
	pos.z = getByte();
	return pos;
}

void NetworkMessage::addString(std::string_view value) {
	std::string latin1Str = boost::locale::conv::from_utf<char>(value.data(), value.data() + value.size(), "ISO-8859-1", boost::locale::conv::skip);
	size_t stringLen = latin1Str.size();
	if (stringLen > 8192) {
		info.overflow = true;
		return;
	}
	if (!canAdd(stringLen + 2)) {
		return;
	}

	add<uint16_t>(stringLen);
	std::memcpy(buffer.data() + info.position, latin1Str.data(), stringLen);
	info.position += stringLen;
	info.length += stringLen;
}

void NetworkMessage::addDouble(double value, uint8_t precision/* = 2*/) {
	addByte(precision);
	add<uint32_t>(static_cast<uint32_t>((value * std::pow(static_cast<float>(10), precision)) + std::numeric_limits<int32_t>::max()));
}

void NetworkMessage::addBytes(const char* bytes, size_t size) {
	if (size > 8192) {
		info.overflow = true;
		return;
	}
	if (!canAdd(size)) {
		return;
	}

	std::memcpy(buffer.data() + info.position, bytes, size);
	info.position += size;
	info.length += size;
}

void NetworkMessage::addPaddingBytes(size_t n) {
	if (!canAdd(n)) {
		return;
	}

	std::fill_n(buffer.data() + info.position, n, 0x33);
	info.length += n;
}

void NetworkMessage::addPosition(const Position& pos) {
	add<uint16_t>(pos.x);
	add<uint16_t>(pos.y);
	addByte(pos.z);
}

void NetworkMessage::addItem(uint16_t id, uint8_t count, bool withFrame) {
	const ItemType& it = Item::items[id];

	add<uint16_t>(it.clientId);

	addByte(0xFF); // MARK_UNMARKED

	if (it.clientStackable) {
		addByte(count);
	} else if (it.isSplash() || it.isFluidContainer()) {
		addByte(fluidMap[count & 7]);
	}

	if (it.isAnimation) {
		addByte(0xFE); // random phase (0xFF for async)
	}
	if (withFrame) {
		addItemFrame(it.clientFrame != 0 ? it.clientFrame : it.rarity);
	}
}

void NetworkMessage::addItem(const Item* item, bool withFrame) {
	const ItemType& it = Item::items[item->getID()];

	add<uint16_t>(it.clientId);
	addByte(0xFF); // MARK_UNMARKED

	if (it.clientStackable) {
		addByte(std::min<uint16_t>(0xFF, item->getItemCount()));
	} else if (it.isSplash() || it.isFluidContainer()) {
		addByte(fluidMap[item->getFluidType() & 7]);
	}

	if (it.isAnimation) {
		addByte(0xFE); // random phase (0xFF for async)
	}
	if (withFrame) {
		addItemFrame(item->getClientFrame());
	}
}

void NetworkMessage::addItemFrame(uint16_t frame) {
	// Format juz obslugiwany przez OTCv8: liczba atrybutow, U16 klucz, U64 wartosc.
	add<uint16_t>(frame == 0 ? 0 : 1);
	if (frame != 0) {
		add<uint16_t>(ITEM_FRAME_ATTRIBUTE);
		add<uint64_t>(frame);
	}
}

void NetworkMessage::addItemId(uint16_t itemId) {
	add<uint16_t>(Item::items[itemId].clientId);
}
