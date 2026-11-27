// Copyright 2023 The Forgotten Server Authors. All rights reserved.
// Use of this source code is governed by the GPL-2.0 License that can be found in the LICENSE file.

#include "otpch.h"

#include "passwordtasks.h"

#include <algorithm>
#include <cctype>
#include <ctime>
#include <unordered_map>

namespace {

class PasswordTasks {
	public:
		PasswordTasks() {
			for (auto& worker : workers) {
				worker = std::thread(&PasswordTasks::threadMain, this);
			}
		}

		~PasswordTasks() {
			{
				std::lock_guard<std::mutex> lock(taskLock);
				closing = true;
			}
			taskSignal.notify_all();

			for (auto& worker : workers) {
				if (worker.joinable()) {
					worker.join();
				}
			}
		}

		PasswordTasks(const PasswordTasks&) = delete;
		PasswordTasks& operator=(const PasswordTasks&) = delete;

		bool add(std::function<void()>&& task) {
			{
				std::lock_guard<std::mutex> lock(taskLock);
				if (closing || tasks.size() >= MAX_PENDING) {
					return false;
				}
				tasks.push_back(std::move(task));
			}
			taskSignal.notify_one();
			return true;
		}

	private:
		void threadMain() {
			std::unique_lock<std::mutex> lock(taskLock);
			while (true) {
				taskSignal.wait(lock, [this]() { return closing || !tasks.empty(); });
				if (closing) {
					// Niedokonczone logowania przepadaja razem z serwerem.
					return;
				}

				std::function<void()> task = std::move(tasks.front());
				tasks.pop_front();

				lock.unlock();
				try {
					task();
				} catch (const std::exception& e) {
					std::cout << "[Error - PasswordTasks] " << e.what() << std::endl;
				}
				lock.lock();
			}
		}

		// Dwa watki przy 100 tys. iteracji to ok. 25 sprawdzen hasla na sekunde.
		// Kolejka ponad limit oznacza zalew logowan - lepiej odmowic niz rosnac bez konca.
		static constexpr size_t MAX_PENDING = 256;

		std::array<std::thread, 2> workers;
		std::deque<std::function<void()>> tasks;
		std::mutex taskLock;
		std::condition_variable taskSignal;
		bool closing = false;
};

} // namespace

bool addPasswordTask(std::function<void()> task) {
	static PasswordTasks pool;
	return pool.add(std::move(task));
}

namespace {

struct AddressFailures {
	uint32_t count = 0;
	time_t windowStart = 0;
	time_t blockedUntil = 0;
};

struct AccountFailures {
	uint32_t count = 0;
	time_t last = 0;
};

std::unordered_map<std::string, AddressFailures> addressFailures;
std::unordered_map<std::string, AccountFailures> accountFailures;

// Nazwa konta jako klucz: bez rozrozniania wielkosci liter (tak porownuje baza) i z limitem
// dlugosci - klucze przychodza od niezalogowanego klienta.
std::string accountKey(const std::string& accountName) {
	std::string key = accountName.substr(0, 64);
	std::transform(key.begin(), key.end(), key.begin(), [](unsigned char c) { return static_cast<char>(std::tolower(c)); });
	return key;
}

uint32_t accountDelay(uint32_t failures) {
	if (failures < LOGIN_FAILURES_PER_ACCOUNT) {
		return 0;
	}
	const uint32_t steps = std::min<uint32_t>(failures - LOGIN_FAILURES_PER_ACCOUNT, 16);
	return std::min<uint32_t>(LOGIN_ACCOUNT_MAX_DELAY, 1u << steps);
}

// Wpisy, ktore juz nic nie znacza, znikaja przy okazji - mapy nie rosna bez konca.
void pruneLoginFailures(time_t now) {
	static time_t lastPrune = 0;
	if (now - lastPrune < 60 && addressFailures.size() < 4096 && accountFailures.size() < 4096) {
		return;
	}
	lastPrune = now;

	for (auto it = addressFailures.begin(); it != addressFailures.end();) {
		if (it->second.blockedUntil <= now && now - it->second.windowStart >= LOGIN_FAILURE_WINDOW) {
			it = addressFailures.erase(it);
		} else {
			++it;
		}
	}
	for (auto it = accountFailures.begin(); it != accountFailures.end();) {
		if (now - it->second.last >= LOGIN_FAILURE_WINDOW) {
			it = accountFailures.erase(it);
		} else {
			++it;
		}
	}
}

} // namespace

uint32_t loginAttemptBlockedFor(const std::string& address, const std::string& accountName) {
	const time_t now = time(nullptr);
	uint32_t wait = 0;

	if (auto it = addressFailures.find(address); it != addressFailures.end() && it->second.blockedUntil > now) {
		wait = static_cast<uint32_t>(it->second.blockedUntil - now);
	}

	if (auto it = accountFailures.find(accountKey(accountName)); it != accountFailures.end()) {
		if (now - it->second.last < LOGIN_FAILURE_WINDOW) {
			const time_t readyAt = it->second.last + accountDelay(it->second.count);
			if (readyAt > now) {
				wait = std::max<uint32_t>(wait, static_cast<uint32_t>(readyAt - now));
			}
		}
	}
	return wait;
}

void recordLoginAttempt(const std::string& address, const std::string& accountName, bool success) {
	const time_t now = time(nullptr);
	pruneLoginFailures(now);

	const std::string key = accountKey(accountName);
	if (success) {
		accountFailures.erase(key);
		return;
	}

	AddressFailures& byAddress = addressFailures[address];
	if (now - byAddress.windowStart >= LOGIN_FAILURE_WINDOW) {
		byAddress.windowStart = now;
		byAddress.count = 0;
	}
	if (++byAddress.count >= LOGIN_FAILURES_PER_ADDRESS) {
		byAddress.blockedUntil = now + LOGIN_ADDRESS_BLOCK;
		byAddress.windowStart = now;
		byAddress.count = 0;
		std::cout << "[Login] " << address << " blocked for " << LOGIN_ADDRESS_BLOCK << " s after " << LOGIN_FAILURES_PER_ADDRESS << " failed logins." << std::endl;
	}

	if (!key.empty()) {
		AccountFailures& byAccount = accountFailures[key];
		if (now - byAccount.last >= LOGIN_FAILURE_WINDOW) {
			byAccount.count = 0;
		}
		++byAccount.count;
		byAccount.last = now;
	}
}
