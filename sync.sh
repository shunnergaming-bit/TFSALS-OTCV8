#!/usr/bin/env bash
# Przenosi biezacy stan drzew z ~/tfs1098 do tego repozytorium.
#   ~/tfs1098/client         -> client/
#   ~/tfs1098/server         -> engine/
#   ~/tfs1098/myaac          -> page/           (strona MyAAC, juz z patchami hasel)
#   ~/tfs1098/myaac-patches  -> myaac-patches/  (patche hasel PBKDF2 do ponownego wpiecia po aktualizacji MyAAC)
#   ~/tfs1098/notes          -> notes/
# Do 27.10.2026 strona byla na ZnoteX (~/tfs1098/znotex) - ta wersja zostaje w historii repozytorium.
#
# Repozytorium jest do pokazywania ludziom, wiec domyslnie NIE trafiaja do niego:
#   - pliki z haslami i kluczami prywatnymi,
#   - notatki opisujace maszyne i jej zabezpieczenia oraz raporty audytow
#     (lista otwartych bledow i luk to instrukcja dla kogos, kto chce je wykorzystac),
#   - cache, kopie zapasowe, artefakty builda i pliki ponad limit GitHuba (100 MB).
# Prywatna kopia ze wszystkimi notatkami: WITH_PRIVATE_NOTES=1 ./sync.sh
# (tylko do repozytorium, ktore zostaje prywatne).
#
# Inny katalog zrodlowy albo docelowy: SRC=... DST=... ./sync.sh
#
# Ktore drzewa ida do repozytorium, mowi zmienna WANT. Od 27.11.2026 kopia publiczna to
# sam silnik i klient z launcherem (decyzja wlasciciela: "bez strony, silnik + client + launcher",
# bez bazy i danych wrazliwych) - strona, patche MyAAC i notatki zostaja na serwerze.
# Katalog drzewa, ktorego nie ma w WANT, jest z repozytorium USUWANY, zeby nie zostala w nim
# stara kopia. Wszystko jak dawniej: WANT="client engine page myaac-patches notes" ./sync.sh
set -euo pipefail

SRC="${SRC:-$HOME/tfs1098}"
DST="${DST:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}"
WITH_PRIVATE_NOTES="${WITH_PRIVATE_NOTES:-0}"
WANT="${WANT:-client engine}"
want() { case " $WANT " in *" $1 "*) return 0 ;; esac; return 1; }
drop() { # drzewo spoza WANT znika z kopii
  if [ -e "$DST/$1" ]; then
    rm -rf "${DST:?}/$1"
    echo "==> $1/ pominiete (nie ma go w WANT) - usuniete z kopii"
  fi
}

# Wykluczone z kazdego drzewa. Wzorce bez "./" pasuja do nazwy pliku na dowolnej glebokosci.
common=(
  --exclude=__pycache__
  --exclude='*.pyc'
  --exclude='*.log'
  --exclude='*.bak'
  --exclude='*.bak-*'
  --exclude='*.orig'
  --exclude='*.rej'
  --exclude='*.old'
  --exclude='*~'
  --exclude='*.swp'
  --exclude=.DS_Store
  --exclude=Thumbs.db
  # sekrety i klucze - niezaleznie od tego, w ktorym drzewie ktos je polozy
  --exclude=.env
  --exclude='.env.*'
  --exclude='*.pfx'
  --exclude='*.p12'
  --exclude='id_rsa*'
  --exclude='id_ed25519*'
  --exclude='key.pem.*'
  --exclude='config.local.php*'
  --exclude='ADMIN-CREDENTIALS*'
)

copy() { # copy <katalog-zrodlowy> <katalog-docelowy> [dodatkowe wykluczenia...]
  local from="$1" to="$2"; shift 2
  rm -rf "$to"; mkdir -p "$to"
  tar -C "$from" -cf - "${common[@]}" "$@" . | tar -C "$to" -xf -
}

if want client; then
echo "==> client/"
copy "$SRC/client" "$DST/client" \
  --exclude=Tibia.spr \
  --exclude=tests.7z \
  --exclude=android_libs.7z \
  --exclude='*.exe' \
  --exclude='*.dll' \
  --exclude='*.lib' \
  --exclude='*.exp' \
  --exclude=.manager-cache.json \
  --exclude='./backups-*' \
  --exclude='./launcher-flash-source.zip' \
  --exclude='./font-sources/*/*.zip' \
  --exclude='./flash-assets/*preview*'
else
  drop client
fi

if want engine; then
echo "==> engine/"
# Zrzuty pamieci po crashu (~310 MB) laduja w katalogu glownym serwera jako "core"
# albo "core.<pid>". Wzorce musza byc zakotwiczone w "./": gole 'core.*' lapalo tez
# data/lib/core/core.lua, czyli loader calej biblioteki.
# key.pem to PRYWATNY klucz RSA serwera (od 09.10.2026 wlasny, nie domyslny z TFS) -
# zostaje tylko na serwerze. data/reports to zgloszenia graczy, data/logs - log komend.
# tests/audit_*: testy pisane przy audytach - odtwarzaja krok po kroku bledy, ktore moga byc
# jeszcze nienaprawione (np. audit_w01_storage_collision.lua). Zostaja u wlasciciela projektu.
copy "$SRC/server" "$DST/engine" \
  --exclude=./config.lua \
  --exclude=./key.pem \
  --exclude=./core \
  --exclude='./core.[0-9]*' \
  --exclude='./data/reports/*/*' \
  --exclude='./data/logs/*' \
  --exclude='./tests/audit_*'
else
  drop engine
fi

if want page; then
echo "==> page/"
# system/cache, php_sessions i logs to dane z dzialajacej strony: cache ustawien (bywa w nim
# haslo SMTP z panelu admina), sesje graczy, logi. Wycinamy je w calosci, a w repozytorium
# zostaja same katalogi z index.html - MyAAC wymaga, zeby istnialy.
# install.lock/ip.txt naleza do tej jednej instalacji, launcher/*.zip to zbudowany launcher (exe).
copy "$SRC/myaac" "$DST/page" \
  --exclude='./client/files' \
  --exclude='./client/manifest.json' \
  --exclude='./client/manifest.json.sig' \
  --exclude='./client/.publish-cache.json' \
  --exclude='./system/cache' \
  --exclude='./system/php_sessions' \
  --exclude='./system/logs' \
  --exclude='./install/install.lock' \
  --exclude='./install/ip.txt' \
  --exclude='./launcher/*.zip' \
  --exclude='*.exe'
for d in system/cache system/cache/persistent system/cache/signatures system/cache/twig system/php_sessions system/logs; do
  mkdir -p "$DST/page/$d"
  if [ -f "$SRC/myaac/$d/index.html" ]; then
    cp "$SRC/myaac/$d/index.html" "$DST/page/$d/index.html"
  fi
done
else
  drop page
fi

if want myaac-patches; then
echo "==> myaac-patches/"
copy "$SRC/myaac-patches" "$DST/myaac-patches"
else
  drop myaac-patches
fi

if ! want notes; then
  drop notes
else
echo "==> notes/"
if [ "$WITH_PRIVATE_NOTES" = "1" ]; then
  echo "    (WITH_PRIVATE_NOTES=1: razem z opisem infrastruktury i raportami audytow)"
  copy "$SRC/notes" "$DST/notes"
else
  # 01-infrastruktura: porty, firewall, konta i klucze na maszynie.
  # security-*, audit-server-*, fix-notes: ustalenia audytow - w tym rzeczy jeszcze otwarte.
  # audit-*/differences i items-semantic.json: 12 MB diffow, ktore dubluja kod z repo.
  # 33-audyt-zakres: mapa wszystkich systemow z numerami storage i lista klas bledow do
  # szukania - zlecenie dla audytu, czyli przewodnik po slabych miejscach.
  copy "$SRC/notes" "$DST/notes" \
    --exclude='./01-infrastruktura.md' \
    --exclude='./fix-notes.md' \
    --exclude='./security-*' \
    --exclude='./audit-server-*' \
    --exclude='./33-audyt-zakres.md' \
    --exclude='./audit-*/differences' \
    --exclude='./audit-*/items-semantic.json'

  # Spis tresci streszcza w wierszach wycietych plikow ich zawartosc (np. otwarte znaleziska
  # audytu). Wiersze tabeli, ktorych pierwsza komorka wskazuje wyciety plik, znikaja z kopii.
  sed -i -E '/^\| *\[[^]]*\]\((audit-server-|security-|fix-notes\.md|01-infrastruktura\.md|33-audyt-zakres\.md)/d' \
    "$DST/notes/README.md"

  # W notatkach zostaja polecenia z adresem maszyny (scp/ssh do budowania klienta).
  # W publicznej kopii adres zastepuje znacznik.
  { grep -rlIF '164.132.243.133' "$DST/notes" 2>/dev/null || true; } \
    | while IFS= read -r file; do sed -i 's/164\.132\.243\.133/<VPS>/g' "$file"; done

  # Spis tresci notatek wskazuje tez pliki, ktorych w tej kopii nie ma.
  cat >> "$DST/notes/README.md" <<'NOTE'

---
**Kopia publiczna.** Opis infrastruktury (`01-infrastruktura.md`), `fix-notes.md`, zakres audytu
(`33-audyt-zakres.md`) oraz katalogi `security-*` i `audit-server-*` zostaja u wlasciciela
projektu - ich wiersze sa usuniete ze spisu, a pozostale odnosniki do nich prowadza donikad.
NOTE
fi
fi

if want client; then
# Opis launchera podaje polecenia z adresem maszyny. Kod klienta (init.lua) zostaje bez zmian -
# tam adres serwera gry jest po prostu konfiguracja.
if [ "$WITH_PRIVATE_NOTES" != "1" ] && [ -f "$DST/client/otcv8-dev-master/launcher/README.md" ]; then
  sed -i 's/164\.132\.243\.133/<VPS>/g' "$DST/client/otcv8-dev-master/launcher/README.md"
fi

# Klient niesie .gitignore z upstreamu OTCv8, ktory wycina rzeczy potrzebne w tym
# repozytorium (data/things, launcher/bin). Dopisujemy wyjatki po kazdej synchronizacji.
cat >> "$DST/client/otcv8-dev-master/.gitignore" <<'GI'

########################################################
## tfs1098: wyjatki dla tego repozytorium (nadpisuja reguly powyzej)
########################################################
!data/things/
!data/things/1098/items.xml
!data/things/1098/items.otb
!data/things/1098/Tibia.dat
# Tibia.spr (500 MB) zostaje wyciety - GitHub nie przyjmuje plikow > 100 MB
data/things/1098/Tibia.spr
!launcher/bin/
launcher/bin/*.exe
GI

# Ten sam problem z .gitattributes: regula "*.ot* eol=lf" z upstreamu lapie tez
# binarne .otb/.otbm i normalizowalaby w nich konce linii, czyli je psula.
cat >> "$DST/client/otcv8-dev-master/.gitattributes" <<'GA'

# tfs1098: binaria, ktorych nie wolno normalizowac (nadpisuja "*.ot* eol=lf" wyzej)
*.otb  binary
*.otbm binary
*.dat  binary
*.spr  binary
GA
fi

# Ostatnia kontrola: w skopiowanych drzewach nie moze byc klucza prywatnego ani pliku
# z haslami. Jesli cos sie znajdzie, synchronizacja konczy sie bledem - NIE commituj.
echo "==> kontrola sekretow"
TREES=()
for tree in client engine page myaac-patches notes; do
  if want "$tree"; then TREES+=("$DST/$tree"); fi
done
[ ${#TREES[@]} -gt 0 ] || { echo "WANT nie wskazuje zadnego drzewa." >&2; exit 1; }
problems=0
while IFS= read -r file; do
  echo "  KLUCZ PRYWATNY: $file"; problems=1
done < <(grep -rIlE -- '-----BEGIN [A-Z ]*PRIVATE KEY-----' "${TREES[@]}" 2>/dev/null || true)
while IFS= read -r file; do
  echo "  PLIK Z HASLAMI: $file"; problems=1
done < <(find "${TREES[@]}" \
  \( -name '.env' -o -name 'config.local.php' -o -name 'ADMIN-CREDENTIALS*' -o -name '*.pfx' -o -name 'key.pem' \
     -o -name 'update-signing-key*' -o -name 'sess_*' -o -name 'install.lock' \) -print 2>/dev/null
  [ -e "$DST/engine/config.lua" ] && echo "$DST/engine/config.lua")
# Ustalenia audytow nie moga wyjsc w kopii publicznej (przy WITH_PRIVATE_NOTES=1 ida celowo).
if [ "$WITH_PRIVATE_NOTES" != "1" ]; then
  while IFS= read -r file; do
    echo "  USTALENIA AUDYTU: $file"; problems=1
  done < <(find "${TREES[@]}" \
    \( -name 'audit_*' -o -name '33-audyt-zakres.md' -o -name 'fix-notes.md' -o -name '01-infrastruktura.md' \
       -o -path '*/notes/audit-server-*' -o -path '*/notes/security-*' \) -print 2>/dev/null)
  while IFS= read -r file; do
    echo "  WIERSZ O AUDYCIE W SPISIE: $file"; problems=1
  done < <(want notes && grep -lE '^\| *\[[^]]*\]\((audit-server-|security-|33-audyt-zakres\.md)' "$DST/notes/README.md" 2>/dev/null || true)
fi
# Haslo bazy z serwera nie moze wystapic w zadnym pliku (np. wklejone do configu albo notatki).
DB_ENV="$HOME/.uroborous-db.env"
if [ -f "$DB_ENV" ]; then
  db_pass=$(sed -n 's/^DB_PASS=//p' "$DB_ENV")
  if [ -n "$db_pass" ]; then
    while IFS= read -r file; do
      echo "  HASLO BAZY W PLIKU: $file"; problems=1
    done < <(grep -rlF -- "$db_pass" "${TREES[@]}" 2>/dev/null || true)
  fi
fi
if [ "$problems" -ne 0 ]; then
  echo "!!! Znaleziono pliki, ktore nie moga trafic do repozytorium. Przerwano." >&2
  exit 1
fi
echo "    czysto"

echo
echo "Gotowe. Rozmiar:"
du -sh "${TREES[@]}"
