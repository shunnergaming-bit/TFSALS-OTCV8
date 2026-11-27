"""Buduje obrazy slotów z ramkami zgodnymi z paletą map i rarity serwera."""
from pathlib import Path
import re
import struct
import sys
import zlib

ROOT = Path(__file__).resolve().parent
IMAGES = ROOT / 'otcv8-dev-master/data/images/ui'
SIZE = 34


def chunk(kind, data):
    return (struct.pack('>I', len(data)) + kind + data
            + struct.pack('>I', zlib.crc32(kind + data) & 0xffffffff))


def read_rgba(path):
    # Własny format istniejących assetów: PNG RGBA8 bez przeplotu.
    data = path.read_bytes()
    assert data[:8] == b'\x89PNG\r\n\x1a\n'
    offset, compressed = 8, bytearray()
    while offset < len(data):
        length = struct.unpack('>I', data[offset:offset + 4])[0]
        kind = data[offset + 4:offset + 8]
        payload = data[offset + 8:offset + 8 + length]
        offset += length + 12
        if kind == b'IHDR':
            width, height, depth, mode, compression, filtering, interlace = struct.unpack('>IIBBBBB', payload)
            assert (depth, mode, compression, filtering, interlace) == (8, 6, 0, 0, 0)
        elif kind == b'IDAT':
            compressed.extend(payload)
    raw, stride, rows = zlib.decompress(compressed), width * 4, []
    for y in range(height):
        start = y * (stride + 1)
        method = raw[start]
        row = bytearray(raw[start + 1:start + 1 + stride])
        previous = rows[-1] if rows else bytearray(stride)
        for x in range(stride):
            left = row[x - 4] if x >= 4 else 0
            above = previous[x]
            corner = previous[x - 4] if x >= 4 else 0
            if method == 0:
                predictor = 0
            elif method == 1:
                predictor = left
            elif method == 2:
                predictor = above
            elif method == 3:
                predictor = (left + above) // 2
            elif method == 4:
                estimate = left + above - corner
                predictor = min((left, above, corner), key=lambda value: abs(estimate - value))
            else:
                raise ValueError(f'Unsupported PNG filter: {method}')
            row[x] = (row[x] + predictor) & 255
        rows.append(row)
    return width, height, rows


def build_frame(color, base):
    width, height, rows = base
    rgba = bytes.fromhex(color[1:]) + b'\xff'
    pixels = bytearray()
    for y in range(SIZE):
        pixels.append(0)
        for x in range(SIZE):
            # Neutralny zewnętrzny piksel oddziela kolory sąsiednich slotów.
            border = (1 <= x <= SIZE - 2 and 1 <= y <= SIZE - 2
                      and (x in (1, SIZE - 2) or y in (1, SIZE - 2)))
            src_x, src_y = x * width // SIZE, y * height // SIZE
            pixel = rgba if border else rows[src_y][src_x * 4:src_x * 4 + 4]
            pixels.extend(pixel)
            if x in (0, SIZE - 1) or y in (0, SIZE - 1):
                assert pixel[0] == pixel[1] == pixel[2], 'Colored outer pixel crosses the slot gutter'
    return (b'\x89PNG\r\n\x1a\n'
            + chunk(b'IHDR', struct.pack('>IIBBBBB', SIZE, SIZE, 8, 6, 0, 0, 0))
            + chunk(b'IDAT', zlib.compress(pixels)) + chunk(b'IEND', b''))


def main():
    source = (ROOT.parent / 'server/data/lib/core/dungeon.lua').read_text()
    maps = re.findall(r"name = '(\w+)', color = '(#[0-9a-fA-F]{6})'", source)
    assert len(maps) == 8
    rarity_source = (ROOT.parent / 'server/data/lib/core/rarity.lua').read_text()
    rarities = re.findall(r'key = "(magic|rare|legendary|unique|mythic)", name = "[^"]+", color = "(#[0-9a-fA-F]{6})"', rarity_source)
    assert len(rarities) == 5
    # Ramka korupcji (kod 201, corrupted flame) - kolor CORRUPTION.color, ten sam co
    # czerwone linie korupcji w podpowiedzi (server/data/lib/core/corruption.lua).
    corruption_source = (ROOT.parent / 'server/data/lib/core/corruption.lua').read_text()
    corruption = re.findall(r'^\tcolor = "(#[0-9a-fA-F]{6})"', corruption_source, re.M)
    assert len(corruption) == 1
    rarities.append(('corrupted', corruption[0]))
    base = read_rgba(IMAGES / 'item.png')
    check = '--check' in sys.argv
    for group, palette in (('map_frames', maps), ('rarity_frames', rarities)):
        folder = IMAGES / group
        if not check:
            folder.mkdir(parents=True, exist_ok=True)
        for name, color in palette:
            path = folder / (name.lower() + '.png')
            expected = build_frame(color, base)
            if check:
                assert path.read_bytes() == expected, f'Stale frame asset: {path}'
            else:
                path.write_bytes(expected)
    print(('Verified' if check else 'Generated') + ' 8 map frames and 6 rarity frames incl. corrupted (34x34, inset border, slot background).')


if __name__ == '__main__':
    main()
