// Copyright 2023 The Forgotten Server Authors. All rights reserved.
// Use of this source code is governed by the GPL-2.0 License that can be found in the LICENSE file.

#ifndef FS_PASSWORDTASKS_H
#define FS_PASSWORDTASKS_H

#include <cstdint>
#include <functional>
#include <string>

// Skrot hasla (PBKDF2, tools.h) liczy sie dziesiatki milisekund, wiec nie moze isc ani
// w watku gry, ani w watku sieci - kazde logowanie zatrzymywaloby wszystkich graczy.
// Zadanie trafia do malej puli watkow; wynik ma wrocic przez g_dispatcher.addTask.
// Zwraca false, gdy kolejka jest pelna: wtedy logowanie trzeba odrzucic.
bool addPasswordTask(std::function<void()> task);

// Licznik nieudanych logowan (audyt 26.11.2026, znalezisko 16-02). Wczesniej haslo mozna bylo
// zgadywac bez konca - limiter polaczen przepuszcza probe co 0,6 s, a nikt nie liczyl porazek.
// Dwa niezalezne liczniki, oba tylko w pamieci procesu:
//   * adres: LOGIN_FAILURES_PER_ADDRESS porazek w oknie LOGIN_FAILURE_WINDOW blokuje adres na
//     LOGIN_ADDRESS_BLOCK sekund. Udane logowanie go nie zeruje (wlasne konto nie moze zerowac
//     licznika miedzy probami na cudzym).
//   * konto: po LOGIN_FAILURES_PER_ACCOUNT porazkach z rzedu kolejna proba musi odczekac 1, 2, 4 ...
//     do LOGIN_ACCOUNT_MAX_DELAY sekund. Chroni przed zgadywaniem z wielu adresow; udane
//     logowanie zeruje licznik.
// Wolac WYLACZNIE z watku gry (dispatcher) - bez blokad.
static constexpr uint32_t LOGIN_FAILURES_PER_ADDRESS = 8;
static constexpr uint32_t LOGIN_FAILURE_WINDOW = 10 * 60;     // sekundy
static constexpr uint32_t LOGIN_ADDRESS_BLOCK = 5 * 60;       // sekundy
static constexpr uint32_t LOGIN_FAILURES_PER_ACCOUNT = 5;
static constexpr uint32_t LOGIN_ACCOUNT_MAX_DELAY = 60;       // sekundy

// Ile sekund trzeba jeszcze odczekac przed proba logowania (0 = mozna probowac).
uint32_t loginAttemptBlockedFor(const std::string& address, const std::string& accountName);
// Wynik sprawdzenia hasla.
void recordLoginAttempt(const std::string& address, const std::string& accountName, bool success);

#endif // FS_PASSWORDTASKS_H
