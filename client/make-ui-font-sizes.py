#!/usr/bin/env python3
"""Build the few extra UI sizes; reuse existing faces to fit the native atlas."""
import importlib.util
import math
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location('font_assets', ROOT / 'make-fontin-fonts.py')
assets = importlib.util.module_from_spec(spec)
spec.loader.exec_module(assets)
OUT = ROOT / 'otcv8-dev-master/data/fonts'


def main():
    # The stock Verdana is a bitmap, not a redistributable TTF. Resample its
    # individual glyphs, preserving the original encoding and complete shapes.
    base = OUT / 'verdana-11px-antialised.otfont'
    ratio = 16 / 14
    cells = []
    for byte in range(32, 256):
        tile = assets.original_glyph(base, byte)
        bounds = tile.getbbox()
        width = bounds[2] if bounds else 4
        tile = tile.crop((0, 0, width, 14))
        tile = tile.resize((math.ceil(width * ratio), 16), Image.Resampling.LANCZOS)
        cells.append(tile)
    cw = max(tile.width for tile in cells)
    columns = 256 // cw
    rows = math.ceil(len(cells) / columns)
    assert rows * 16 <= 256, 'Verdana large must fit one 256px atlas slot'
    atlas = Image.new('RGBA', (columns * cw, rows * 16))
    for index, tile in enumerate(cells):
        atlas.paste(tile, (index % columns * cw, index // columns * 16))
    name = 'ui-large-verdana'
    atlas.save(OUT / (name + '.png'))
    (OUT / (name + '.otfont')).write_text(
        f'Font\n  name: {name}\n  texture: {name}\n  height: 16\n'
        f'  glyph-size: {cw} 16\n  space-width: 5\n')
    sources = {
        'fontin': 'fontin/Fontin-Regular.otf',
        'fontin-smallcaps': 'fontin/Fontin-SmallCaps.otf',
        'fontin-sans': 'fontin-sans/Fontin_Sans_R_45b.otf',
    }
    for family, source in sources.items():
        result = assets.generate_font(ROOT / 'font-sources' / source,
                                      'ui-large-' + family,
                                      OUT / 'terminus-14px-bold.otfont', OUT)
        old = result['name']
        new = 'ui-large-' + family
        (OUT / (old + '.png')).replace(OUT / (new + '.png'))
        definition = OUT / (old + '.otfont')
        (OUT / (new + '.otfont')).write_text(
            definition.read_text().replace(old, new).replace('  y-offset: 2\n', ''))
        definition.unlink()
        print(new, result['atlas_size'], 'raster size', result['size_px'])


if __name__ == '__main__':
    main()
