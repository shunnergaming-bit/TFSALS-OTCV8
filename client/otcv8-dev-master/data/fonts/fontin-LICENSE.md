# Fontin and Fontin Sans: attribution and source information

Fontin, Fontin Small Caps and Fontin Sans were designed by **Jos Buivenga
(exljbris Font Foundry)**. Fontin copyright (c) Jos Buivenga, 2004; Fontin Sans
copyright (c) Jos Buivenga, 2006. These fonts remain their author's intellectual
property. They are not covered by OTClient's MIT license.

Official pages:

- https://www.exljbris.com/fontin.html
- https://www.exljbris.com/fontinsans.html
- https://www.exljbris.com/eula.html (Free Font License Agreement)

The author's free-font agreement permits personal and commercial use, including
embedding in programs. It reserves standalone font distribution/sale and
restricts distribution of modified font software. The PNG atlases here are
fixed-size resources embedded in this client; do not distribute them as a
standalone font collection. The source OTF/TTF files are developer inputs and
are not part of the client update package. Consult the author's actual agreement
at the above URL; this file is attribution and a summary, not a replacement EULA.

The official download endpoint returned a browser verification page during
preparation on 2026-09-17. Original exljbris packages were retrieved from these
mirrors, with package SHA256 records in `client/font-sources/*/MIRROR-SOURCE.json`:

- Fontin: https://www.fontsupply.com/fonts/f/fontin.html
- Fontin Sans: https://www.ffonts.net/Fontin-Sans-Regular.font

Fontin source files: Fontin-Regular.otf, Fontin-Bold.otf, Fontin-Italic.otf,
Fontin-SmallCaps.otf. Fontin Sans source files: Fontin_Sans_R_45b.otf,
Fontin_Sans_B_45b.otf, Fontin_Sans_I_45b.otf.

Rebuild with Pillow and Python 3, from the project root:

```
python3 client/make-fontin-fonts.py --source-dir client/font-sources
```

The generator uses CP1252 byte positions 32–255, the same encoding as the stock
client fonts. Missing glyphs use the corresponding stock bitmap. It preserves
line heights and real bold/italic variants; Small Caps uses the Fontin bold and
italic resources where the interface requests those styles. Technical tiny fonts
remain stock for readability. The UI manager shares compatible sizes to stay
inside OTCv8's fixed 2048×2048 font atlas. `fontin-generation.json` records source
hashes, raster sizes and fallback byte positions.
