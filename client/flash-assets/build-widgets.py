#!/usr/bin/env python3
"""Assemble Flash widget atlases from the supplied Image.7z sprites.

This keeps OTC's existing state rectangles, including button's 22 x 23
states at y=0/23/46 used directly by a few game modules. No source artwork
is repainted; nine-slice assembly preserves the original border pixels.
"""
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent
OUT = ROOT.parent / "otcv8-dev-master/layouts/mobile/images/flash"
OUT.mkdir(parents=True, exist_ok=True)


def source(number):
    return Image.open(ROOT / "Image" / f"image {number}.png").convert("RGBA")


def frame(image, size, border=3):
    """Nine-slice a sprite, keeping its corners and edge thickness intact."""
    width, height = image.size
    target_width, target_height = size
    xs = [0, border, width - border, width]
    ys = [0, border, height - border, height]
    tx = [0, border, target_width - border, target_width]
    ty = [0, border, target_height - border, target_height]
    result = Image.new("RGBA", size)
    for row in range(3):
        for col in range(3):
            piece = image.crop((xs[col], ys[row], xs[col + 1], ys[row + 1]))
            piece = piece.resize((tx[col + 1] - tx[col], ty[row + 1] - ty[row]), Image.Resampling.NEAREST)
            result.paste(piece, (tx[col], ty[row]))
    return result


def save(image, name):
    image.save(OUT / f"widget-{name}.png")


def states(images, size):
    result = Image.new("RGBA", (size[0], size[1] * len(images)))
    for index, image in enumerate(images):
        result.paste(frame(image, size), (0, index * size[1]))
    return result


# Flash supplies the body and rounded end caps separately. Pack both caps
# inside OTC's fixed 3px sides so the tiled center never repeats an end cap.
def capped_button(body, cap):
    result = source(body).resize((22, 23), Image.Resampling.NEAREST)
    edge = source(cap).resize((3, 23), Image.Resampling.NEAREST)
    result.paste(edge, (0, 0))
    result.paste(edge.transpose(Image.Transpose.FLIP_LEFT_RIGHT), (19, 0))
    return result


buttons = [capped_button(137, 132), capped_button(153, 139), capped_button(263, 109)]
save(states(buttons, (22, 23)), "button")

# Standard tabs and rounded tabs have distinct legacy state rectangles.
tabs = [source(312), source(88), source(88)]
save(states(tabs, (20, 21)), "tab")
save(states(tabs, (22, 23)), "tab-rounded")

# Combo fields reuse the compatible Button frame. Their arrow is a separate
# anchored child, and the open list uses the full panel texture. A baked-in
# arrow/inner border would be repeated in OTC's tiled nine-slice center.
save(source(114), "combo-arrow")
legacy_combo = OUT / "widget-combobox.png"
if legacy_combo.exists():
    legacy_combo.unlink()

# Scrollbars now have dedicated smooth tracks/thumbs in build-scrollbars.py.
legacy_scrollbar = OUT / "widget-scrollbar.png"
if legacy_scrollbar.exists():
    legacy_scrollbar.unlink()

# Use the recessed rim with the full panel texture to avoid repeating a
# small inventory-square shading pattern through long chat input fields.
textedit = frame(source(60), (260, 260), 2)
textedit.paste(source(212), (2, 2))
save(textedit, "textedit")

# The bottom two source pixels form a fine, subdued brass separator.
save(source(144).crop((0, 7, 128, 9)), "separator-horizontal")
save(source(290).crop((0, 0, 2, 25)), "separator-vertical")

# Native Flash horizontal arrows: inactive and highlighted, left + right.
arrows = Image.new("RGBA", (24, 42))
for state, number in enumerate([221, 213]):
    right = source(number)
    arrows.paste(right.transpose(Image.Transpose.FLIP_LEFT_RIGHT), (0, state * 21))
    arrows.paste(right, (12, state * 21))
save(arrows, "arrows")

print(f"Built {len(list(OUT.glob('widget-*.png')))} Flash widget assets in {OUT}")
