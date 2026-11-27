# Flash

Skin wybrany w Options -> Interface -> Layout -> Flash. Wewnetrzny identyfikator
i katalog `mobile` pozostaja dla zgodnosci z zapisanymi ustawieniami.

Grafiki pochodza z paczki Image.7z dostarczonej przez wlasciciela 17.09.2026.
Motyw korzysta z niebieskoszarych tekstur, ozdobnych naglowkow w kolorze morskim,
delikatnych zlotych ramek i ikon Flash. Style oraz obrazy sa lokalne dla tego
layoutu. Rozszerzone sloty, Character, Fate, Spells i pozostale funkcje klienta
korzystaja z aktualnych wspolnych modulow.

Zrodla i skrypty budujace atlasy sa na VPS w `client/flash-assets/`:

    python3 client/flash-assets/build.py
    python3 client/flash-assets/validate.py

Po zmianach trzeba opublikowac klienta przez `client/publish-client.py`.
Zmiana layoutu oraz pobranie nowych grafik wymagaja ponownego uruchomienia
klienta przez launcher.
