#!/usr/bin/env python3
"""Build Flash scrollbars from the owner's Image.7z artwork.

The two-pixel rims are entirely outside the repeating center. The center
and side edges are constant along the scrolling axis, so extending a thumb
or track cannot introduce rows of button borders. All sizes remain usable
with OTC's existing UIScrollBar child IDs and dynamic thumb geometry.
"""
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent
OUT = ROOT.parent / "otcv8-dev-master/layouts/mobile/images/flash"


def source(number):
    with Image.open(ROOT / "Image" / f"image {number}.png") as image:
        return image.convert("RGBA")


def sample(number, box):
    """Take a flat, representative color from one original texture crop."""
    return source(number).crop(box).resize((1, 1), Image.Resampling.BOX).getpixel((0, 0))


def rimmed(size, fill, highlight, shadow):
    width, height = size
    image = Image.new("RGBA", size, fill)
    # Two fixed pixels contain the full bevel; no rim enters the center.
    image.paste(shadow, (0, 0, width, 1))
    image.paste(shadow, (0, 0, 1, height))
    image.paste(shadow, (width - 1, 0, width, height))
    image.paste(shadow, (0, height - 1, width, height))
    image.paste(highlight, (1, 1, width - 1, 2))
    image.paste(highlight, (1, 1, 2, height - 1))
    return image


def save(name, image):
    image.save(OUT / f"scroll-{name}.png")


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    # A smooth inset track, using the supplied panel texture and frame.
    track_color = sample(212, (112, 112, 120, 120))
    shadow = source(66).getpixel((3, 10))
    highlight = source(66).getpixel((2, 10))
    track = rimmed((13, 17), track_color, shadow, highlight)
    save("track-vertical", track)
    save("track-horizontal", track.transpose(Image.Transpose.TRANSPOSE))

    # Match Flash's blue-gray surface. Each state has a smooth center;
    # hover uses a lighter source crop, pressed uses the dark panel crop.
    fills = [sample(230, (96, 96, 104, 104)),
             sample(230, (152, 200, 160, 208)), track_color]
    vertical = Image.new("RGBA", (39, 17))
    horizontal = Image.new("RGBA", (17, 39))
    for state, fill in enumerate(fills):
        thumb = rimmed((13, 17), fill, highlight, shadow)
        if state == 2:
            thumb = thumb.transpose(Image.Transpose.ROTATE_180)
        vertical.paste(thumb, (state * 13, 0))
        horizontal.paste(thumb.transpose(Image.Transpose.TRANSPOSE), (0, state * 13))
    save("thumb-vertical", vertical)
    save("thumb-horizontal", horizontal)

    # Keep the original arrows and their three interaction states. Rows:
    # up, down, left, right; columns: normal, hover, pressed.
    arrows = Image.new("RGBA", (39, 52))
    # Image 198 is a magic/compass symbol, not an up-arrow hover state.
    for state, (up, down) in enumerate(zip([143, 143, 229], [114, 122, 266])):
        up = source(up).resize((13, 13), Image.Resampling.NEAREST)
        down = source(down).resize((13, 13), Image.Resampling.NEAREST)
        for row, arrow in enumerate((up, down,
                                     up.transpose(Image.Transpose.ROTATE_90),
                                     down.transpose(Image.Transpose.ROTATE_90))):
            arrows.paste(arrow, (state * 13, row * 13))
    save("arrows", arrows)
    print(f"Built 5 Flash scrollbar assets in {OUT}")


if __name__ == "__main__":
    main()
