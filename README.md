# UROBOROUS - TFS 10.98 + OTClientV8 + launcher

Zrodla serwera gry **UROBOROUS**: silnik i klient z launcherem.

| Katalog   | Co to jest |
|-----------|------------|
| `client/` | OTClientV8 (`otcv8-dev-master/`), launcher z aktualizacjami (`otcv8-dev-master/launcher/`) i skrypty narzedziowe: `publish-client.py`, `make-*.py`, `sync-items.py` |
| `engine/` | silnik TFS 10.98 (fork alysonjacomin, release 2.0) - `src/`, `data/`, testy logiki Lua (`tests/`), CMake, Dockerfile |

Od 27.11.2026 repozytorium nie zawiera strony (MyAAC), patchy do niej ani notatek projektu -
ich wczesniejsze wersje zostaja w historii. Nie ma tu tez bazy danych: `engine/schema.sql` to
sam uklad tabel, bez kont i postaci.

## Launcher - kazdy serwer buduje wlasny

Pelne zrodla launchera sa w `client/otcv8-dev-master/launcher/`: `Launcher.cs` (wersja 1.3.2),
`FlashTheme.cs`, grafiki w `Theme/`, `app.manifest`, ikona i przykladowy `launcher.ini` w `bin/`,
skrypt budujacy `build-launcher.ps1` oraz `server/news.php` (panel aktualnosci po stronie WWW).
Gotowego exe tu nie ma - launcher jest zwiazany z jednym serwerem, wiec kazdy buduje swoj:

1. w `Launcher.cs` ustawic wlasne adresy (`ManifestUrl`, `NewsUrl`, `Website`, `Register`),
2. wygenerowac wlasny klucz podpisu aktualizacji i wpisac jego modul publiczny do `UpdateKeys`
   (launcher odrzuca manifest bez poprawnego podpisu; klucz prywatny zostaje u wlasciciela serwera),
3. zbudowac na Windowsie: `build-launcher.ps1`,
4. pliki klienta i podpisany manifest wystawia `client/publish-client.py`.

Szczegoly, konfiguracja `launcher.ini` i diagnostyka: `client/otcv8-dev-master/launcher/README.md`.

## Czego tu nie ma i jak to uzupelnic

Repozytorium nie zawiera zadnych hasel ani kluczy prywatnych. Zeby postawic z niego
wlasny serwer, trzeba je wytworzyc samemu:

| Brakujacy plik | Skad go wziac |
|---|---|
| `engine/config.lua` | skopiowac `engine/config.lua.dist` i wpisac dane MariaDB |
| `engine/key.pem` | wlasny klucz RSA serwera gry: `openssl genrsa -out engine/key.pem 1024` (protokol Tibii zaklada blok 128 bajtow). Modul klucza publicznego (`openssl rsa -in engine/key.pem -noout -modulus`, zamieniony z hex na liczbe dziesietna, np. `python3 -c "print(int('HEX', 16))"`) wpisac jako `OTSERV_RSA` w `client/otcv8-dev-master/modules/gamelib/const.lua` - klient z innym modulem sie nie zaloguje |
| klucz podpisu aktualizacji | `openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:3072 -out <plik>`; modul publiczny do `UpdateKeys` w `launcher/Launcher.cs`. Opis: `client/otcv8-dev-master/launcher/README.md`, sekcja "Klucz podpisu" |
| `client/otcv8-dev-master/data/things/1098/Tibia.spr` | ~500 MB, ponad limit GitHuba (100 MB na plik) - skopiowac recznie, inaczej klient nie wystartuje. `Tibia.dat`, `items.otb` i `items.xml` sa w repozytorium |

Pominiete jako odtwarzalne albo nalezace do jednej instalacji:

- `client/otcv8-dev-master/*.exe`, `*.dll`, `*.lib`, `*.exp` - klient i launcher buduje sie na Windowsie
- kopia klienta dla launchera (`manifest.json`, podpis, pliki) - tworzy ja `publish-client.py` po stronie serwera WWW
- cache: `__pycache__/`, `.manager-cache.json`, `.publish-cache.json`

Pominiete celowo: strona z kontami graczy, opis maszyny produkcyjnej, notatki projektu
i raporty audytow (zostaja u wlasciciela).

## Hasla kont

Konta sa zapisywane jako solony PBKDF2-SHA256 (`pbkdf2-sha256$iteracje$sol$skrot`) -
liczy go silnik (`engine/src/tools.cpp`). Strona z kontami musi uzywac tego samego formatu,
inaczej logowanie po jednej ze stron przestaje dzialac. Stare konta z golym SHA-1 sa przyjmowane
i przepisywane przy pierwszym logowaniu do gry.

## Aktualizacja repozytorium (dla wlasciciela)

    ./sync.sh
    git add -A && git commit -m "..." && git push

`sync.sh` przenosi biezacy stan `client/` i `engine/` z `~/tfs1098` (inne drzewa: zmienna `WANT`,
opis w naglowku skryptu), pomija wszystko, co opisano wyzej, i na koncu sprawdza, czy w skopiowanych drzewach nie ma klucza prywatnego, pliku z haslami,
sesji ani hasla bazy z serwera. Jezeli kontrola cos znajdzie, konczy sie bledem - wtedy nie commitowac.
