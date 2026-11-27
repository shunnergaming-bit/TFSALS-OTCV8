# Zrodla skina Flash

289 oryginalnych PNG z Image.7z przekazanego przez wlasciciela 17.09.2026.
Nazwy `Image/image N.png` zachowano, aby kolejne poprawki mozna bylo powiazac
z oryginalem. Plik Thumbs.db jest tylko metadanymi archiwum i nie jest uzywany.
Grafiki demonstracyjne z napisem DRAFT nie trafiaja do skina.

Wygenerowany layout: `client/otcv8-dev-master/layouts/mobile/`.
Flash zachowuje wewnetrzne ID mobile; Retro ma osobny katalog i nie jest zmieniany.

## Przebudowa

Z katalogu projektu:

    python3 client/flash-assets/build.py
    python3 client/flash-assets/validate.py

Wymagany Python 3 z Pillow. Nie potrzeba kompilacji klienta.

- `build-surfaces.py`: naglowki, tekstury, ramki, atlas miniokien i menu.
- `build-widgets.py`: atlasy stanow przyciskow, zakladek i osobna strzalka ComboBox.
- `build-scrollbars.py`: osobne gladkie tory, suwaki i strzalki obu orientacji.
- `build-icons.py`: ikony menu i klasyczne sloty z wariantami blessed.
- `build-inventory.py`: tlo ekwipunku dopasowane do panelu 205 x 188 px.
- `build-background.py`: osobne tlo logowania Flash, bez zmiany tla Retro.
- `build-rarity-frames.py`: piec ramek rarity i osiem ramek motywow map - zaokraglone rogi, podbarwione tlo.
- `generated/README.md`: pochodzenie i prompty dwoch nowych grafik imagegen.
- `surfaces-map.json`, `icons-manifest.json`: mapy do numerow oryginalnych grafik.
- `contact-*.png`: przeglad oryginalnych obrazow; nie sa publikowane w kliencie.
- `preview-widgets.py`: kontrola renderowania szerokich/waskich pol, rozwijanych
  list i dlugich/krotkich scrollbarow z aktualnych stylow, z powtarzaniem srodka
  obrazow tak jak w silniku OTC. Wynik nie jest zrzutem z dzialajacej gry.

ComboBox ma strzalke jako osobne dziecko; ramka listy nie moze zawierac wewnetrznej
krawedzi ani strzalki w obszarze powtarzanego tla. Scrollbary maja caly bevel
w ustalonym dwupikselowym obramowaniu. Ikony topbuttons sa jednoklatkowe 20x20;
tryby walki zachowuja dwie klatki 20x20 i przelaczaja je przez icon-clip.
Wszystkie przyciski ikonowe maja jawny icon-rect, poniewaz icon-size samo ustawia
prostokat od (0,0), zamiast centrowac symbol wewnatrz przycisku.

Dziewiecioczesciowe ramki OTC powtarzaja fragmenty zamiast rozciagac caly obraz.
MiniWindow zachowuje ornament w lewym fragmencie szerokosci 40 px i naglowek 23 px.
Atlas Button ma 22 x 69 px: stany normal/hover/pressed po 23 px. To zachowuje
kompatybilnosc z przyciskami Character i paskami akcji, ktore ustawiaja klipy.

Nie wszystkie grafiki maja odpowiednik w tym kliencie. Ikony bez pewnego
dopasowania oraz rozszerzone sloty korzystaja ze wspolnych aktualnych zasobow.
Szesc atlasow trybow walki jest identycznych z grafika paczki, wiec nie trzeba ich
powielac. Stan punktow zycia/many nadal rysuje UIProgressBar; dekoracja nie
zastepuje dynamicznego wypelnienia statycznym obrazkiem.

Publikacja: standardowy `client/publish-client.py`. Przy rownoleglych zmianach
innych modulow publikowac ten layout z kopii aktualnie opublikowanego klienta,
zeby nie udostepniac niedokonczonych zmian innych zadan.
