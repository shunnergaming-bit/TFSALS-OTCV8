#!/usr/bin/env python3
"""Pack supplied Flash textures into OTC's repeating nine-slice surfaces.

No shared/Retro assets are modified. Image numbers refer to the owner's Image.7z.
"""
from pathlib import Path
import json
from PIL import Image

ROOT = Path(__file__).resolve().parent
CLIENT = ROOT.parent / 'otcv8-dev-master'
OUT = CLIENT / 'layouts/mobile/images'
mapping = {}


def source(number):
    return Image.open(ROOT / 'Image' / f'image {number}.png').convert('RGBA')


def tile(image, size):
    result = Image.new('RGBA', size)
    for y in range(0, size[1], image.height):
        for x in range(0, size[0], image.width):
            result.paste(image, (x, y))
    return result


def save(name, image, sources):
    target = OUT / (name + '.png')
    target.parent.mkdir(parents=True, exist_ok=True)
    image.save(target)
    mapping[str(target.relative_to(CLIENT))] = sources


def frame(texture, size=(264, 264), border=4):
    result = tile(source(texture), size)
    edge = source(66)
    left = tile(edge, (border, size[1]))
    result.paste(left, (0, 0))
    result.paste(left.transpose(Image.Transpose.FLIP_LEFT_RIGHT), (size[0]-border, 0))
    top = tile(edge.transpose(Image.Transpose.ROTATE_270), (size[0], border))
    result.paste(top, (0, 0))
    result.paste(top.transpose(Image.Transpose.FLIP_TOP_BOTTOM), (0, size[1]-border))
    return result


save('flash/background', source(61), [61])
save('flash/panel', source(212), [212])
save('flash/teal', source(77), [77])
for name in ['panel_side']:
    save('ui/' + name, frame(61), [61, 66])
for name in ['panel_map', 'panel_bottom', 'window_headless']:
    save('ui/' + name, frame(212), [212, 66])
for name in ['panel_bottom2', 'dark_background', 'actionbar_background']:
    save('ui/' + name, source(212), [212])
save('ui/panel_top', tile(source(113).resize((128, 30), Image.Resampling.NEAREST), (256, 30)), [113])

# These styles use a one-pixel image-border rather than the four-pixel frame.
for name, number in [('panel_flat', 212), ('panel_lightflat', 230)]:
    image = source(number)
    rim = source(66)
    outer, inner = rim.getpixel((1, 10)), rim.getpixel((2, 10))
    image.paste(outer, (0, 0, 256, 1))
    image.paste(outer, (0, 0, 1, 256))
    image.paste(inner, (0, 255, 256, 256))
    image.paste(inner, (255, 0, 256, 256))
    save('ui/' + name, image, [number, 66])

# Keep the entire icon well and curled ornament inside the fixed left slice.
mini = frame(212, (184, 283))
mini.paste(source(146), (0, 0))
save('ui/miniwindow', mini, [146, 212, 66])

window = frame(212, (264, 289))
title = tile(source(113), (256, 25))
window.paste(title, (4, 2))
save('ui/window', window, [113, 212, 66])

# Preserve OTC's atlas coordinates, including its lock/unlock glyphs.
buttons = Image.open(CLIENT / 'data/images/ui/miniwindow_buttons.png').convert('RGBA')
for column, ids in [(0, [174, 196, 333]), (1, [82, 127, 170]), (2, [131, 179, 325])]:
    for row, number in enumerate(ids):
        buttons.paste(source(number), (column * 14, row * 14))
save('ui/miniwindow_buttons', buttons, [174, 196, 333, 82, 127, 170, 131, 179, 325,
                                      'base atlas: remaining functional icons'])

# TopMenu's existing states are laid out horizontally, each 26 by 26 pixels.
# The archive stores the body and its end caps separately. A scaled body alone
# only has horizontal lines and leaves the icon grid looking like loose glyphs.
top = Image.new('RGBA', (78, 26))
for i, (number, cap) in enumerate([(137, 132), (153, 139), (263, 109)]):
    cell = source(number).resize((26, 26), Image.Resampling.NEAREST)
    edge = source(cap).resize((3, 26), Image.Resampling.NEAREST)
    cell.paste(edge, (0, 0))
    cell.paste(edge.transpose(Image.Transpose.FLIP_LEFT_RIGHT), (23, 0))
    top.paste(cell, (26*i, 0))
save('ui/button_top', top, [137, 132, 153, 139, 263, 109])
save('ui/button_top_blink', top, [137, 132, 153, 139, 263, 109])

# Action bars use their own 32px cells; the archive includes the same frame.
save('game/actionbar/actionbarslot', source(60), [60])

(ROOT / 'surfaces-map.json').write_text(json.dumps(mapping, indent=2) + '\n')
print(f'Built {len(mapping)} Flash surfaces')
