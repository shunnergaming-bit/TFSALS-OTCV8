# OTCv8 Launcher — aktualizacja klienta z VPS

Mały launcher dla graczy: przy każdym starcie porównuje pliki klienta z listą na VPS
i **pobiera tylko te, które się zmieniły** (kilka plików naraz). Ma własny pasek tytułu
(okno bez ramki systemowej), boczną nawigację **Update / News / Settings**, wybór klienta
DirectX / OpenGL i uruchamia wybrany `otclient_*.exe`.

Teksty w oknie są **po angielsku** (i wyłącznie ASCII) — tak jak reszta tego, co widzi gracz.

Dlaczego nie wbudowany updater OTCv8 (`modules/updater`)? On wymaga klienta spakowanego
do `data.zip` (`g_resources.isLoadedFromArchive()`) i endpointu PHP w formacie otclient.ovh.
Nasz klient działa na luźnych plikach, więc launcher jest prostszy i nie wymaga zmian w kliencie.

## Jak to działa

```
VPS                                                  gracz
~/tfs1098/client/otcv8-dev-master   (katalog roboczy, tu wrzucasz nowe pliki)
        │  publish-client.py
        ▼
~/tfs1098/znotex/client/            (serwowane przez Apache ZnoteX na :8080)
   ├── manifest.json                ── lista: ścieżka + rozmiar + SHA-256   ──►  launcher porównuje
   └── files/…                      ── pliki + wersje .gz                   ──►  pobiera różnice
```

- **Kilka plików naraz**: domyślnie 4 połączenia (`parallel` w ini, 1–8). Setki małych
  plików z `modules/` schodzą wielokrotnie szybciej niż jeden po drugim — przy pojedynczym
  połączeniu czas idzie na opóźnienie każdego zapytania, nie na przepustowość. Duże pliki
  idą pierwsze, małe dopełniają końcówkę. Pasek „plik" pokazuje największy z pobieranych
  (`(+3 inne)` = ile jeszcze leci równolegle), pasek „razem" i prędkość liczą wszystkie.
- **Wykrywanie zmian**: SHA-256 każdego pliku. Launcher trzyma sumy w ukrytym
  `.launcher-cache` (klucz: ścieżka + rozmiar + data modyfikacji), więc przy kolejnych
  startach nie liczy od nowa sumy z 500 MB `Tibia.spr` — sprawdzenie trwa ułamek sekundy.
- **Transfer**: pliki, które dobrze się pakują, serwer trzyma też jako `<plik>.gz`
  i launcher pobiera wersję skompresowaną (mniej ruchu, `Tibia.dat`/`.spr` schodzą wyraźnie).
- **Przerwane pobieranie** wznawia się od miejsca przerwania (HTTP Range), a po pobraniu
  każdy plik jest weryfikowany sumą — przy niezgodności 3 próby od nowa.
- **Porządek**: pliki, których nie ma w manifeście, są u gracza kasowane (tylko w katalogach
  `data/`, `modules/`, `mods/`, `layouts/` — reszta katalogu klienta jest nietykalna).
- **Samoaktualizacja**: jeśli w manifeście jest `OTCv8Launcher.exe`, launcher podmienia
  sam siebie i restartuje.
- **Podpis aktualizacji (od 1.3.2)**: obok manifestu leży `manifest.json.sig` — podpis
  RSA-SHA256 dokładnych bajtów manifestu. Launcher ma wkompilowany klucz publiczny
  (`UpdateKeys` w `Launcher.cs`) i bez poprawnego podpisu **niczego nie pobiera**; odrzuca
  też podpisany manifest starszy niż ostatnio widziany (`.launcher-version`). Sumy SHA-256
  plików pochodzą z podpisanego manifestu, więc sama podmiana plików na serwerze nie
  wystarczy, żeby podsunąć graczom obcy kod. Szczegóły: [Klucz podpisu](#klucz-podpisu).
- **Adresy z sumą**: każdy plik pobierany jest jako `…/plik.gz?v=<12 znaków SHA>`, więc
  żadne proxy po drodze nie odda starej wersji (Apache ignoruje query string dla plików).
- **Wybór klienta**: lista `clients` z manifestu (generuje ją `publish-client.py` z tych
  `otclient_*.exe`, które są w katalogu roboczym); wybór zapisuje się jako `exe =` w ini.
- **Aktualności i linki**: `news.php` obok manifestu oddaje newsy ze strony ZnoteX
  (te same, co na stronie głównej, z tego samego cache) oraz `site_title`, `site_url`
  i `discord_url` z konfiguracji strony — launcher pokazuje listę wpisów, treść po
  zaznaczeniu, dwuklik otwiera wpis na stronie. Linki z serwera mają pierwszeństwo przed ini.
- **Ustawienia w oknie** (zakładka *Settings*): auto-start gry, zamykanie launchera po starcie
  klienta oraz liczba równoległych połączeń — wszystko zapisywane do `launcher.ini`
  (`autostart`, `autoclose`, `parallel`). Jest tam też ścieżka instalacji i przycisk
  otwierający ten katalog.
- **Przerwanie w trakcie**: przycisk w pasku na dole zmienia się na *Cancel*, gdy launcher
  pracuje; zatrzymanie nie jest błędem (znaczek *STOPPED*), a wznowić można *Check again*.

## Pierwsze uruchomienie u gracza

Gracz potrzebuje **tylko `OTCv8Launcher.exe`** — reszta (526 MB, ~150 MB transferu dzięki `.gz`)
pobiera się sama. Przy pierwszym starcie, gdy obok launchera nie ma jeszcze klienta,
pokazuje się okno „Gdzie zainstalować klienta?":

- launcher leży **sam w folderze** → proponuje ten folder (instalacja w miejscu),
- launcher leży **wśród innych plików** (typowo pulpit) → proponuje podkatalog `OTCv8`,
  żeby nie rozsypać tysiąca plików po pulpicie.

Wybrana ścieżka trafia do `launcher.ini` (`root = …`), więc kolejne uruchomienia idą
od razu do sprawdzania aktualizacji. Okno pokazuje też wolne miejsce na dysku i ostrzega,
gdy wskazany katalog jest zajęty przez cudze pliki.

Klient importuje `VCRUNTIME140.dll` (jest 32-bitowy), dlatego ten DLL jest publikowany
razem z klientem — gracz **nie musi** instalować „Visual C++ Redistributable".

## Pliki

| Plik | Do czego |
|---|---|
| `Launcher.cs` | źródło launchera (C#, WinForms, bez zewnętrznych bibliotek) |
| `FlashTheme.cs` | motyw: kolory, ikony, pasek tytułu, karty, własne listy i suwaki |
| `Theme/*.png` | kopie grafik skina Flash osadzane w pliku `.exe` |
| `build-launcher.ps1` | kompilacja `csc.exe` z .NET Framework 4.x — nic nie trzeba instalować |
| `app.manifest` | manifest aplikacji (DPI, bez proszenia o admina) |
| `launcher.ini` | konfiguracja obok exe (opcjonalna — te same wartości są wkompilowane) |
| `server/publish-client.py` | **skrypt na VPS** — generuje `manifest.json` i katalog `files/` (kopia; działający egzemplarz to `~/tfs1098/client/publish-client.py` — trzymać identyczne) |
| `server/news.php` | **endpoint na VPS** — aktualności i linki dla launchera; `publish-client.py` kopiuje go obok manifestu (`znotex/client/news.php`) |
| `bin/OTCv8Launcher.exe` | wynik kompilacji wraz z grafikami Flash |

## Wygląd (1.3)

Okno nie ma ramki systemowej — **pasek tytułu jest własny**: znak serwera, nazwa,
minimalizacja i zamknięcie. Przeciąganie idzie przez `WM_NCLBUTTONDOWN` (czyli z
przyciąganiem do krawędzi Windows), a gdy ten wywołanie zawiedzie (mono na VPS),
okno przesuwa się ręcznie za myszą. Pod oknem jest cień (`CS_DROPSHADOW`).

Układ: lewa kolumna z logo i nawigacją (Update / News / Settings) oraz linkami,
po prawej nagłówek strony ze znaczkiem stanu (CHECKING / DOWNLOADING / UP TO DATE /
STOPPED / ERROR), karta postępu z dużym procentem i trzema krokami
(Verify → Download → Ready), trzy kafelki (prędkość, czas do końca, pobrane dane),
karta *Activity* z nazwą pliku i logiem, a na dole pasek: wybór klienta, Cancel /
Check again, status i **PLAY**.

Wszystko jest rysowane wektorowo (kolory, zaokrąglenia, ikony z linii), więc skaluje się
przy 125% i 150% DPI. Tekstura `Theme/background.png` ze skina Flash leży pod oknem jako
delikatny szum — grafiki z `Theme/` nadal są osadzone w `OTCv8Launcher.exe` pod nazwami
`OtcLauncher.Flash.<nazwa>.png` i gracz potrzebuje tylko jednego pliku `.exe`.

Żadna lista w oknie nie jest natywna: log, lista aktualności i treść wpisu mają własne
rysowanie i własny cienki suwak — natywny `ListBox`/`RichTextBox` wystawiłby w ciemnym
panelu jasny pasek Windows, którego nie da się pomalować. Kółko myszy obsługuje filtr
komunikatów okna, żeby lista klientów (natywny `ComboBox`) nie zmieniała wyboru, gdy
kursor stoi nad czymś innym.

Opcjonalny `launcher-banner.png` (720 × 110) obok exe pokazuje się jako pasek nad kartą
postępu — okno rośnie wtedy o jego wysokość.

## Budowanie

```powershell
cd "D:\OTS PROJECT\TFS and OTCv8\otcv8-dev-master\launcher"
.\build-launcher.ps1            # -> bin\OTCv8Launcher.exe
.\build-launcher.ps1 -Deploy    # + kopiuje exe i ini do katalogu klienta
```

Przed budowaniem pobierz z VPS cały aktualny katalog `launcher`, łącznie z
`FlashTheme.cs` oraz `Theme/`. Zbudowanie starej lokalnej kopii `Launcher.cs`
nie wprowadzi nowego wyglądu.

```powershell
scp -r debian@<VPS>:/home/debian/tfs1098/client/otcv8-dev-master/launcher "D:\OTS PROJECT\TFS and OTCv8\otcv8-dev-master"
powershell -ExecutionPolicy Bypass -File "D:\OTS PROJECT\TFS and OTCv8\otcv8-dev-master\launcher\build-launcher.ps1" -Deploy
scp "D:\OTS PROJECT\TFS and OTCv8\otcv8-dev-master\OTCv8Launcher.exe" debian@<VPS>:/home/debian/tfs1098/client/otcv8-dev-master/OTCv8Launcher.exe
```

Po odesłaniu EXE trzeba opublikować nowy plik w manifeście na VPS i skopiować go
również do `launcher/bin/`. Dopiero wtedy uruchom nowy launcher: do czasu tej
publikacji manifest wciąż wskazuje poprzednią wersję i updater pobrałby ją z powrotem.

Można również rozpakować samodzielną paczkę źródeł do dowolnego folderu i uruchomić
znajdujący się w niej `build-launcher.ps1` bez `-Deploy`. Wynik będzie w `bin/`.
Przełącznika `-Deploy` używaj, gdy katalog `launcher` znajduje się w katalogu klienta.

Ikona jest robiona automatycznie z `data/images/clienticon.png`. W samodzielnej
paczce źródeł skrypt używa dołączonej kopii `Theme/launcher-icon.png`.
Własna: `.\build-launcher.ps1 -Icon sciezka\do\pliku.ico` (albo `.png`).

Gracz potrzebuje tylko .NET Framework 4.x — jest w każdym Windows 8/10/11.

Na VPS jest `mono-mcs` — nie zbuduje gotowego exe (brak manifestu Win32/ikony), ale
sprawdzi składnię pod tym samym poziomem języka co `csc.exe` (C# 5), zanim plik trafi na
Windows:

```bash
cd ~/tfs1098/client/otcv8-dev-master/launcher
resources=()
for asset in Theme/*.png; do
    resources+=("-resource:$asset,OtcLauncher.Flash.${asset##*/}")
done
mcs -nologo -target:winexe -langversion:5 -r:System.dll -r:System.Core.dll -r:System.Drawing.dll -r:System.Windows.Forms.dll -out:/tmp/launcher-check.exe "${resources[@]}" Launcher.cs FlashTheme.cs
```

Plik `/tmp/launcher-check.exe` służy wyłącznie do testów na VPS i **nie może być
publikowany**. Wersja dla graczy musi pochodzić z `build-launcher.ps1` na Windows,
który dołącza manifest Win32 i ikonę.

Po zbudowaniu na Windows: exe do `otcv8-dev-master/`, potem `publish-client.py` —
launcher jest w manifeście, więc gracze dostaną nową wersję sami (self-update).

## Konfiguracja (`launcher.ini` obok exe)

```ini
manifest = https://uroborous.net/client/manifest.json
news     = https://uroborous.net/client/news.php   ; pusty = bez panelu aktualności
exe      = otclient_dx.exe                               ; launcher nadpisuje przy zmianie w liście
clients  = DirectX=otclient_dx.exe|OpenGL=otclient_gl.exe ; zapas, gdy manifest nie ma "clients"
args     =
root     =        ; pusty = katalog launchera
parallel = 4      ; ile plików pobierać naraz (1–8)
autostart = 0     ; 1 = uruchom klienta od razu po aktualizacji (checkbox w oknie)
autoclose = 1     ; zamknij launcher po starcie klienta (checkbox w oknie)
title    = OTCv8 Launcher
website  = https://uroborous.net/              ; przyciski w nagłówku;
register = https://uroborous.net/register.php  ; news.php może je nadpisać,
discord  =                                           ; pusty = przycisk ukryty
```

Bez `launcher.ini` launcher użyje tych samych wartości (są wkompilowane). Launcher sam
dopisuje do ini `root`, `exe`, `autostart`, `autoclose` — reszta pliku (komentarze, kolejność)
zostaje. Do testów można nadpisać z linii poleceń:

```
OTCv8Launcher.exe --manifest=http://... --news= --root=C:\test --exe=otclient_gl.exe --parallel=2 --autostart
```

Opcjonalnie: `launcher-banner.png` (ok. 600×110) obok exe zastąpi napis tytułowy grafiką.

## Strona serwera (VPS)

Skrypt leży na VPS w `~/tfs1098/client/publish-client.py`. **Po każdej zmianie plików klienta:**

```bash
ssh debian@<VPS>
python3 ~/tfs1098/client/publish-client.py
```

Domyślnie bierze `~/tfs1098/client/otcv8-dev-master`, publikuje do `~/tfs1098/znotex/client`
(czyli pod `https://uroborous.net/client/`). Wypisuje, co nowe / zaktualizowane / usunięte.
Przydatne przełączniki:

```bash
python3 publish-client.py --dry-run      # tylko pokaż, co by zrobił
python3 publish-client.py --no-gzip      # bez plików .gz
python3 publish-client.py --keep-extra   # nie każ klientom kasować plików spoza manifestu
python3 publish-client.py --src ... --dst ... --base-url ... --exe otclient_gl.exe
```

**Co trafia do graczy** (lista na górze `publish-client.py`):

- katalogi: `data/`, `modules/`, `mods/`, `layouts/`
- pliki: `init.lua`, `otclient_dx.exe`, `otclient_gl.exe`, `d3dcompiler_47.dll`,
  `libEGL.dll`, `libGLESv2.dll`, `VCRUNTIME140.dll`, `OTCv8Launcher.exe`

Reszta katalogu roboczego (`src/`, `vc16/`, `android_libs.7z`, `*.pdb`, `*.lib`, `*.exp`,
`otclientv8.log`, skróty `.lnk`) **nie jest publikowana** — nie ma sensu wrzucać jej na VPS.

Skrypt zapisuje też `~/tfs1098/znotex/client/.htaccess`, który wyłącza w tym katalogu
przepisywanie adresów ZnoteX (`RewriteEngine Off`), listowanie katalogów oraz
`Content-Encoding` dla `.gz` (launcher sam je rozpakowuje).

Do manifestu trafia lista `clients` (z `CLIENTS` na górze skryptu — tylko te exe, które są
w katalogu roboczym), a `launcher/server/news.php` jest kopiowany do `znotex/client/news.php`.
Nowy wariant klienta = dopisać do `CLIENTS` i opublikować; gracze zobaczą go na liście
bez zmiany ini.

### Klucz podpisu

`publish-client.py` podpisuje manifest kluczem prywatnym z `~/.config/tfs1098/update-signing-key.pem`
(przełącznik `--sign-key`). Klucz leży **poza** katalogiem projektu i poza katalogiem strony:
proces WWW go nie czyta, a `sync.sh` nie ma jak zabrać go do repozytorium.

- **Zrób kopię tego pliku poza serwerem.** Utrata klucza oznacza, że żaden wydany launcher
  nie przyjmie już aktualizacji — gracze muszą wtedy ręcznie pobrać nowy launcher.
- Własny serwer z tego repozytorium: wygeneruj klucz
  (`openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:3072 -out <plik>`), wpisz jego
  moduł (base64) do `UpdateKeys.Moduli` w `Launcher.cs` i zbuduj launcher.
  Moduł: `openssl rsa -in <plik> -noout -modulus` (hex → bajty → base64).
- Wymiana klucza: najpierw wydaj launcher znający **oba** klucze (tablica `Moduli`),
  dopiero potem zacznij podpisywać nowym.
- `--no-sign` publikuje bez podpisu — launcher 1.3.2 i nowsze takiej publikacji nie przyjmą.

### `news.php` — aktualności dla launchera

```
GET https://uroborous.net/client/news.php
{ "title": "UROBOROUS", "website": "http://…/", "register": "http://…/register.php",
  "discord": "", "news": [ { "id", "title", "date", "author", "text" } ] }
```

Bierze newsy z `znote_news` (admin panel → News) przez ten sam cache co strona główna,
`title`/`website` z `site_title`/`site_url`, `discord` z `$config['discord_url']`
(zaślepka `https://discord.gg/` = brak przycisku). `text` to czysty tekst — BBCode i HTML
są zdejmowane, `[url=…]x[/url]` zostaje jako „x (adres)". Test: `curl` na powyższy adres.

## Typowy cykl pracy

1. Zmieniasz coś lokalnie (np. `modules/game_skills/…` albo `data/things/1098/Tibia.dat`).
2. Wrzucasz zmienione pliki do `~/tfs1098/client/otcv8-dev-master` na VPS.
3. `python3 ~/tfs1098/client/publish-client.py`
4. Gracze przy następnym uruchomieniu launchera dostają tylko te pliki.

## Antywirus i SmartScreen

Windows Defender **potrafi zgłosić fałszywy alarm** na świeżo zbudowanym launcherze
(u nas: `Trojan:Win32/Wacatac.B!ml` — końcówka `!ml` to heurystyka uczenia maszynowego).
Powód jest typowy dla launcherów: mały, niepodpisany plik `.exe`, który pobiera pliki
z internetu i podmienia sam siebie. Co z tym można zrobić, od najlepszego:

1. **Podpis cyfrowy** (certyfikat OV/EV do podpisywania kodu) — jedyne rozwiązanie, które
   likwiduje też ostrzeżenie SmartScreen „Windows chronił Twój komputer".
2. **Zgłoszenie fałszywego alarmu** do Microsoftu (bezpłatne, WDSI „Submit a file for analysis")
   — zwykle 1–3 dni, po czym rodzina detekcji przestaje reagować.
3. Instrukcja dla graczy: pobrać, kliknąć „Więcej informacji" → „Uruchom mimo to",
   ewentualnie dodać wyjątek. Działa, ale odstrasza część ludzi.

Exe ma już wypełnione metadane (`OTCv8`, `OTCv8 Launcher`, wersja 1.2.1.0) — samo w sobie
zmniejsza to podejrzliwość heurystyk, ale nie zastępuje podpisu. Po każdej przebudowie
zmienia się skrót pliku, więc detekcja może wrócić — warto sprawdzić exe na VirusTotal
przed rozesłaniem graczom.

## Diagnostyka

| Objaw | Przyczyna |
|---|---|
| „Nie mozna pobrac listy plikow" | strona nie odpowiada albo `manifest` w ini wskazuje zły adres — sprawdź `curl -I https://uroborous.net/client/manifest.json` |
| Apache oddaje HTML zamiast pliku | brak `.htaccess` w `znotex/client` — uruchom publish jeszcze raz |
| 403 na plikach | prawa dostępu; publish ustawia 644/755, ale `chmod -R` puszczony ręcznie potrafi to zepsuć |
| Launcher ciągle pobiera te same pliki | zegar/atrybuty psują cache albo antywirus podmienia plik po zapisie — sprawdź log w oknie launchera |
| Pobieranie działa, klient nie startuje | `exe` w `launcher.ini` wskazuje nieistniejący plik — wybierz inny wariant na liście obok GRAJ |
| „Nie udalo sie pobrac aktualnosci" | `news.php` nie odpowiada — `curl https://uroborous.net/client/news.php`; w JSON `error` jest treść wyjątku PHP. Reszta launchera działa normalnie |
| Jeden plik pada, reszta „Przerwano po bledzie" | to celowe: pierwszy nieudany plik (po 3 próbach) zatrzymuje pozostałe połączenia, żeby nie mielić łącza; „Sprawdź ponownie" wznawia z `.part` |

Test bez ruszania produkcji (osobny katalog na VPS + osobny katalog u siebie):

```bash
python3 ~/tfs1098/client/publish-client.py --src /tmp/testclient --dst ~/tfs1098/znotex/client-test
```
```powershell
.\bin\OTCv8Launcher.exe --manifest=https://uroborous.net/client-test/manifest.json --root=C:\temp\test
```

## Sprawdzanie zmian na VPS

Na VPS nie da się zbudować produkcyjnego exe (brak csc/MSVC), ale da się sprawdzić i obejrzeć:

```bash
mcs -langversion:5 -target:winexe -r:System.dll -r:System.Core.dll \
    -r:System.Drawing.dll -r:System.Windows.Forms.dll Launcher.cs FlashTheme.cs   # składnia

Xvfb :97 -screen 0 1600x1200x24 &                    # potrzebne tylko do podglądów
python3 ~/tfs1098/tests/audit_launcher_flash.py --display :97 --output /tmp/preview
python3 ~/tfs1098/tests/audit_launcher_update.py     # silnik: pobieranie z lokalnego serwera
```

`audit_launcher_flash.py` renderuje okno pod mono przy 100%, 125% i 150% i pilnuje, żeby
żadna kontrolka nie wyszła poza rodzica ani nie nachodziła na sąsiada; `audit_launcher_update.py`
pobiera sztuczny manifest z `127.0.0.1`, porównuje sumy plików i sprawdza, że drugi przebieg
mówi „client is up to date". Podglądy w repo: `client/flash-assets/launcher-preview-*.png`.
**Exe zbudowane mono jest tylko do oglądania — nigdy go nie publikować.**
