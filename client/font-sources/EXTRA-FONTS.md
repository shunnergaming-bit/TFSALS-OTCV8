# Dodatkowe kroje wskazane przez właściciela

Sprawdzone 17.09.2026. Pliki w tym katalogu są źródłami developerskimi,
nie należy kopiować całego katalogu do paczki klienta ani na stronę pobierania.
Każdy podkatalog zawiera `SOURCE.json` z adresami i sumami SHA-256.
Właściciel wyraźnie zlecił dodanie Bildad i Blade 2 do prywatnego klienta
serwera przed startem oraz pominięcie Exocet. Dostępne licencje osobiste
nie stanowią zgody na późniejsze komercyjne wydanie klienta.

| Krój | Wynik sprawdzenia |
| --- | --- |
| AvQest | Paczka z podanego przez właściciela 1001fonts zawiera EULA FFC. Dopuszcza zastosowania komercyjne, konwersję formatu bez innych zmian oraz osadzenie w aplikacji. Samodzielna publikacja plików czcionki wymaga zgody autora. |
| Blade 2 | DaFont oznacza ją jako „Free for personal use”. Paczka zawiera wyłącznie TTF, bez dodatkowego tekstu licencji. Brak potwierdzonej zgody na publicznie wydawany klient gry. |
| Bildad | Dołączony `LICENSE.md` dopuszcza użytek osobisty i przekazywanie z oznaczeniem FontGet.com. Nie zawiera zgody na komercyjne wykorzystanie w grze. |
| Exocet | Krój komercyjny Emigre. Plików z wfonts nie pobrano; ten mirror nie wykazuje praw do jego udostępniania. Oficjalny wydawca oferuje osobną licencję do gier. |

## AvQest

- Źródło: <https://www.1001fonts.com/avqest-font.html>
- Oryginalna paczka: <https://www.1001fonts.com/download/avqest.zip>
- Licencja z pobranego archiwum: `avqest/1001fonts-avqest-eula.txt`.
- Oryginalny plik do generatora: `avqest/AvQest.ttf`.
- Autor: Graham Meade, GemFonts 98 / Imitation Warehouse.

Przy konwersji zachować projekt glifów i nazwę rodziny AvQest; techniczne
identyfikatory zasobów klienta mogą wskazywać rozmiar/wariant mapowania.
Nie stosować sztucznego pogrubienia, pochylenia ani przeskalowania pojedynczych
glifów w sposób zmieniający ich proporcje. Rasteryzacja do ustalonego rozmiaru
jest konwersją formatu dopuszczoną przez §4 pobranego EULA.

Zastrzeżenie źródłowe: starsze mirrory zachowują plik `avqest.txt` opisujący
wersję „Testware” wyłącznie do zastosowań niekomercyjnych. W pobranej aktualnej
paczce 1001fonts takiego pliku nie ma; jest jawnie licencja FFC. Dokumentacja
nie utożsamia licencji różnych archiwów i nie uznaje oznaczeń „free” z innych
serwisów za wystarczającą zgodę. W razie wymagania bezspornego potwierdzenia
u źródła należy uzyskać zgodę autora.

## Pozostałe kroje

Blade 2: <https://www.dafont.com/blade-2.font>. Autor Jens R. Ziehn / Filmhimmel.
Zapisany ZIP i TTF służą do przygotowania bitmap prywatnego klienta właściciela.
Przed publicznym wydaniem trzeba ustalić odpowiednie warunki z autorem.

Bildad: <https://www.fontget.com/font/bildad/>. Autor FG Studios / FontGet.com.
Zapisano oryginalny ZIP, TTF, `README.md` i `LICENSE.md`. Bitmapy przygotowywane
są do osobistego użytku właściciela. Przy rozpowszechnianiu trzeba zachować
atrybucję FontGet.com, a przed użyciem komercyjnym uzyskać odpowiednią licencję.

Exocet: oficjalna strona <https://www.emigre.com/Fonts/Exocet> i licencja
<https://www.emigre.com/License/Game>. Aktualne warunki licencji do gier
wymagają zakupu, zabezpieczonego osadzenia i ograniczenia zestawu znaków.
Zabraniają też wpisywania przez użytkownika tekstu formatowanego tym krojem,
więc zastosowanie w czacie wymaga indywidualnego potwierdzenia warunków.
