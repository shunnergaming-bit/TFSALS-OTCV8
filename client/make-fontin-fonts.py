#!/usr/bin/env python3
"""Rasterize licensed font sources into OTCv8 CP1252 bitmap font resources.

Requires Python 3 and Pillow (Debian: python3-pil). Source fonts stay outside
client data; only PNG/otfont resources are bundled with the application.
See data/fonts/fontin-LICENSE.md for source pages and embedding terms.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

CLIENT = Path(__file__).resolve().parent / 'otcv8-dev-master'
BASE_NAMES = (
    'verdana-9px', 'verdana-9px-bold', 'verdana-9px-italic',
    'verdana-11px-antialised', 'terminus-14px-bold', 'sans-bold-16px',
)


def family_bases(family: str) -> tuple[str, ...]:
    if family == 'fontin-smallcaps':
        return ('verdana-9px', 'verdana-11px-antialised')
    if family in ('avqest', 'blade2', 'bildad'):
        return tuple(name for name in BASE_NAMES if name not in
                     ('verdana-9px-bold', 'verdana-9px-italic'))
    return BASE_NAMES
FAMILIES = {
    'fontin': {'regular': 'fontin/Fontin-Regular.otf', 'bold': 'fontin/Fontin-Bold.otf',
               'italic': 'fontin/Fontin-Italic.otf'},
    'fontin-smallcaps': {'regular': 'fontin/Fontin-SmallCaps.otf',
                         'bold': 'fontin/Fontin-Bold.otf', 'italic': 'fontin/Fontin-Italic.otf'},
    'fontin-sans': {'regular': 'fontin-sans/Fontin_Sans_R_45b.otf',
                    'bold': 'fontin-sans/Fontin_Sans_B_45b.otf', 'italic': 'fontin-sans/Fontin_Sans_I_45b.otf'},
}


def read_font(path: Path) -> dict[str, str]:
    return dict(line.strip().split(': ', 1) for line in path.read_text().splitlines()
                if ': ' in line and not line.lstrip().startswith('#'))


def codepoint(byte: int) -> str:
    if byte == 127:
        return ''  # NPC highlighting spacer, reserved by BitmapFont::load.
    return bytes([byte]).decode('cp1252', errors='replace')


def original_glyph(base_path: Path, byte: int) -> Image.Image:
    data = read_font(base_path)
    atlas = Image.open(base_path.parent / (data['texture'] + '.png')).convert('RGBA')
    cw, ch = map(int, data['glyph-size'].split())
    columns = atlas.width // cw
    index = byte - int(data.get('first-glyph', 32))
    x, y = index % columns * cw, index // columns * ch
    return atlas.crop((x, y, x + cw, y + int(data['height'])))


def glyph_mask(font: ImageFont.FreeTypeFont, char: str) -> tuple:
    mask = font.getmask(char)
    return mask.size, bytes(mask)


def generate_font(source: Path, family: str, base_path: Path, out: Path) -> dict:
    base = read_font(base_path)
    height = int(base['height'])
    # Preserve the original cap-height where possible. The original bitmap
    # font also provides fallback glyphs for decorative fonts with sparse cmaps.
    capital = original_glyph(base_path, ord('A')).getbbox()
    target_cap = capital[3] - capital[1] if capital else max(5, height - 4)
    fallback_y = capital[1] if capital else 1
    candidates = []
    chars = [codepoint(b) for b in range(33, 256) if b != 127]
    for size in range(6, 26):
        font = ImageFont.truetype(str(source), size, layout_engine=ImageFont.Layout.BASIC)
        missing = glyph_mask(font, '\ufffd')
        present = [c for c in chars if glyph_mask(font, c) != missing]
        boxes = [font.getbbox(c, anchor='ls') for c in present]
        top = min(box[1] for box in boxes)
        bottom = max(box[3] for box in boxes)
        cap = font.getbbox('A', anchor='ls')
        if bottom - top <= height:
            candidates.append((abs(cap[3] - cap[1] - target_cap), -size,
                               font, top, bottom, missing))
    if not candidates:
        raise ValueError(f'{source.name}: glyphs do not fit {height}px')
    _, negative_size, font, top, bottom, missing = min(candidates, key=lambda item: item[:2])
    # Keep the old baseline unless accents/descenders require moving it.
    cap_top = font.getbbox('A', anchor='ls')[1]
    baseline = max(-top, min(fallback_y - cap_top, height - bottom))
    # Natural advance widths are retained; a nearly transparent marker lets
    # the OTCv8 alpha scanner keep trailing bearings, and gives NBSP a width.
    space_width = max(2, round(font.getlength(' ')))
    cells = []
    fallbacks = []
    max_width = 1
    for byte in range(32, 256):
        char = codepoint(byte)
        if byte == 127:
            cells.append((Image.new('RGBA', (1, height)), 1))
            continue
        if byte in (32, 160):
            tile = Image.new('RGBA', (space_width, height))
            if byte == 160:
                tile.putpixel((space_width - 1, height - 1), (255, 255, 255, 1))
            cells.append((tile, space_width))
            max_width = max(max_width, space_width)
            continue
        # Bildad places its designer's wide logo at '~'. Keep the actual
        # tilde readable and avoid allocating a giant atlas for that logo.
        logo_glyph = family == 'bildad' and char == '~'
        # Blade 2's digits resemble ornaments. Numeric health/stat values must
        # stay unambiguous, so use the original client digits in this family.
        numeric_fallback = family == 'blade2' and char in '0123456789'
        if logo_glyph or numeric_fallback or char == '\ufffd' or glyph_mask(font, char) == missing:
            tile = original_glyph(base_path, byte)
            bounds = tile.getbbox()
            width = int(base['fixed-glyph-width']) if 'fixed-glyph-width' in base else (bounds[2] if bounds else space_width)
            tile = tile.crop((0, 0, width, height))
            if tile.getpixel((width - 1, height - 1))[3] == 0:
                tile.putpixel((width - 1, height - 1), (255, 255, 255, 1))
            if byte not in (129, 141, 143, 144, 157):
                fallbacks.append(byte)
        else:
            left, _, right, _ = font.getbbox(char, anchor='ls')
            x = max(0, -left)
            width = max(1, math.ceil(font.getlength(char)) + x, right + x)
            tile = Image.new('RGBA', (width, height))
            ImageDraw.Draw(tile).text((x, baseline), char, font=font,
                                     fill='white', anchor='ls', stroke_width=0)
            # Guard the source metrics and output against silent clipping.
            probe = Image.new('RGBA', (width + 8, height + 8))
            ImageDraw.Draw(probe).text((x + 4, baseline + 4), char, font=font,
                                      fill='white', anchor='ls', stroke_width=0)
            bounds = probe.getbbox()
            if bounds and not (4 <= bounds[0] <= bounds[2] <= width + 4
                               and 4 <= bounds[1] <= bounds[3] <= height + 4):
                raise ValueError(f'{family}/{base_path.stem}: clipped {char!r}')
            marker = tile.getpixel((width - 1, height - 1))
            if marker[3] == 0:
                tile.putpixel((width - 1, height - 1), (255, 255, 255, 1))
        cells.append((tile, width))
        max_width = max(max_width, width)
    # Choose the smallest square atlas bucket used by Atlas::cacheFont.
    # In particular 14px faces must fit 256x256, not waste a 512px slot.
    cw, ch = max_width, height
    for bucket in (128, 256, 512, 1024):
        columns = bucket // cw
        rows = math.ceil(len(cells) / columns)
        if rows * ch <= bucket:
            break
    atlas = Image.new('RGBA', (columns * cw, rows * ch))
    for index, (tile, _) in enumerate(cells):
        atlas.paste(tile, (index % columns * cw, index // columns * ch))
    name = f'{family}-{base_path.stem}'
    out.mkdir(parents=True, exist_ok=True)
    atlas.save(out / (name + '.png'), optimize=True)
    lines = ['Font', f'  name: {name}', f'  texture: {name}',
             f'  height: {height}', f'  glyph-size: {cw} {ch}',
             f'  space-width: {space_width}']
    for key in ('y-offset',):
        if key in base:
            lines.append(f'  {key}: {base[key]}')
    # The new atlas includes each glyph's full advance, so retain only vertical
    # line spacing. No fixed-width forcing (it would distort decorative faces).
    if 'spacing' in base:
        _, vertical = base['spacing'].split()
        lines.append(f'  spacing: 0 {vertical}')
    (out / (name + '.otfont')).write_text('\n'.join(lines) + '\n')
    return {'name': name, 'source': source.name,
            'source_sha256': hashlib.sha256(source.read_bytes()).hexdigest(),
            'size_px': -negative_size, 'height': height, 'cell_size': [cw, ch],
            'atlas_size': list(atlas.size), 'atlas_bucket': bucket,
            'baseline': baseline, 'fallback_bytes': fallbacks}


def make_preview(out: Path, families: list[str], preview: Path) -> None:
    rows = []
    for family in ['default'] + families:
        rows.append((family, None))
        for base in ('verdana-9px', 'verdana-11px-antialised', 'sans-bold-16px'):
            sample_family = 'fontin' if family == 'fontin-smallcaps' and 'bold' in base else family
            name = base if family == 'default' else f'{sample_family}-{base}'
            rows.append((base, render_sample_by_name(out, name,
                'Options  Inventory  Health 12345  Magic sword +15%  Àéñö £€')))
    canvas = Image.new('RGB', (1100, len(rows) * 32 + 30), '#20232a')
    draw = ImageDraw.Draw(canvas)
    label = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf', 12)
    y = 15
    for title, sample in rows:
        draw.text((12, y + 4), title, font=label, fill='#d5c395' if sample is None else '#9da4b2')
        if sample is not None:
            canvas.paste(sample, (220, y), sample)
        y += 32
    preview.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(preview)


def render_sample_by_name(out: Path, name: str, text: str) -> Image.Image:
    data = read_font(out / (name + '.otfont'))
    atlas = Image.open(out / (data['texture'] + '.png')).convert('RGBA')
    cw, ch = map(int, data['glyph-size'].split())
    height, cols = int(data['height']), atlas.width // cw
    glyphs = []
    spacing = int(data.get('spacing', '0 0').split()[0])
    for byte in text.encode('cp1252', errors='replace'):
        i = byte - int(data.get('first-glyph', 32))
        tile = atlas.crop((i % cols * cw, i // cols * ch,
                           (i % cols + 1) * cw, i // cols * ch + height))
        bounds = tile.getbbox()
        width = int(data['space-width']) if byte == 32 else int(data.get('fixed-glyph-width', bounds[2] if bounds else cw))
        glyphs.append(tile.crop((0, 0, width, height)))
    rendered = Image.new('RGBA', (sum(g.width + spacing for g in glyphs), height))
    offset = 0
    for glyph in glyphs:
        rendered.paste(glyph, (offset, 0))
        offset += glyph.width + spacing
    return rendered



def check_atlas_budget(out: Path) -> int:
    """Match the square buckets allocated once per .otfont by Atlas::cacheFont."""
    area = 0
    for path in sorted(out.glob('*.otfont')):
        data = read_font(path)
        with Image.open(out / (data['texture'] + '.png')) as atlas:
            width, height = atlas.size
        cw, ch = map(int, data['glyph-size'].split())
        required = 256 - int(data.get('first-glyph', 32))
        if cw < 1 or ch < int(data['height']) or (width // cw) * (height // ch) < required:
            raise ValueError(f'{path.name}: invalid glyph grid')
        bucket = next((size for size in (32, 64, 128, 256, 512, 1024, 2048)
                       if max(width, height) <= size), None)
        if bucket is None:
            raise ValueError(f'{path.name}: font texture exceeds 2048px')
        area += bucket * bucket
    if area > 2048 * 2048:
        raise ValueError(f'Font atlas overflow: {area}/{2048 * 2048} pixels')
    print(f'Font atlas budget: {area}/{2048 * 2048} pixels '
          f'({area / 65536:g}/64 slots of 256px)')
    return area


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source-dir', type=Path, help='Directory with original Fontin/FontinSans source files')
    parser.add_argument('--avqest', type=Path)
    parser.add_argument('--blade2', type=Path)
    parser.add_argument('--bildad', type=Path)
    parser.add_argument('--output-dir', type=Path, default=CLIENT / 'data/fonts')
    parser.add_argument('--preview', type=Path)
    parser.add_argument('--manifest', type=Path)
    parser.add_argument('--check-atlas-only', action='store_true')
    args = parser.parse_args()
    if args.check_atlas_only:
        check_atlas_budget(args.output_dir)
        return
    families = {}
    if args.source_dir:
        for family, styles in FAMILIES.items():
            paths = {}
            for style, filename in styles.items():
                path = args.source_dir / filename
                if not path.is_file():
                    alternate = path.with_suffix('.otf' if path.suffix == '.ttf' else '.ttf')
                    if alternate.is_file():
                        path = alternate
                paths[style] = path
            for path in paths.values():
                if not path.is_file():
                    parser.error(f'Missing font source: {path}')
            families[family] = paths
    for family in ('avqest', 'blade2', 'bildad'):
        path = getattr(args, family)
        if path:
            if not path.is_file():
                parser.error(f'Missing font source: {path}')
            families[family] = dict.fromkeys(('regular', 'bold', 'italic'), path)
    if not families:
        parser.error('Provide --source-dir or a decorative font source')
    results = []
    for family, styles in families.items():
        for base in family_bases(family):
            style = 'bold' if 'bold' in base else 'italic' if 'italic' in base else 'regular'
            result = generate_font(styles[style], family, CLIENT / 'data/fonts' / (base + '.otfont'), args.output_dir)
            results.append(result)
            print(f"{result['name']}: {result['size_px']}px, line {result['height']}px, "
                  f"{len(result['fallback_bytes'])} fallback glyphs")
    check_atlas_budget(args.output_dir)
    if args.manifest:
        args.manifest.parent.mkdir(parents=True, exist_ok=True)
        args.manifest.write_text(json.dumps(results, indent=2) + '\n')
    if args.preview:
        make_preview(args.output_dir, list(families), args.preview)


if __name__ == '__main__':
    main()
