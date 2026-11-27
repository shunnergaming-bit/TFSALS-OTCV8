#!/usr/bin/env python3
"""Build Flash item frames without changing slot or item sprite dimensions.

The visible rim is two pixels and follows a rounded outline, so no slot shows
a gray notch and the corners are cut instead of square. The 30x30 sprite area
keeps the slot texture tinted toward the rarity color, lighter than a plain
slot. Four-pixel nine-slice corners hold the whole rounding, so the rim stays
intact when the client stretches a slot in a tooltip/preview. Rarity colors
come from the existing shared assets, matching the server.
"""
import re
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent
CLIENT = ROOT.parent / 'otcv8-dev-master'
SERVER = ROOT.parent.parent / 'server'
OUT = CLIENT / 'layouts/mobile/images/ui/rarity_frames'
OUT_MAPS = CLIENT / 'layouts/mobile/images/ui/map_frames'
SHARED = CLIENT / 'data/images/ui/rarity_frames'
# corrupted = ramka korupcji (kod 201, corrupted flame); kolor z data/images/ui/rarity_frames/corrupted.png
NAMES = ['magic', 'rare', 'legendary', 'unique', 'mythic', 'corrupted']
SIZE = 34
# Tlo pod sprite'em: kolor rozjasniony o BACKGROUND_LIGHT bieli, wmieszany
# w teksture slotu w ilosci BACKGROUND_MIX. 0 przywraca goly slot Flasha.
BACKGROUND_LIGHT = .15
BACKGROUND_MIX = .28
# Promien zaokraglenia rogow w pikselach. Wyciete piksele sa przezroczyste,
# wiec widac pod nimi panel okna. Musi zmiescic sie w czteropikselowym
# narozniku nine-slice, inaczej kafelkowane paski krawedzi powtorza luk.
CORNER_RADIUS = 5


def blend(a, b, amount):
    return tuple(round(a[i] * (1 - amount) + b[i] * amount) for i in range(3)) + (255,)


def distance(a, b):
    return sum(abs(a[i] - b[i]) for i in range(3))


def spread(color):
    return max(color[:3]) - min(color[:3])


def rounded(radius, size=SIZE):
    # Zbior pikselow nalezacych do zaokraglonego prostokata.
    keep = set()
    for y in range(size):
        for x in range(size):
            cx = radius - .5 if x < radius else (size - radius - .5 if x >= size - radius else x)
            cy = radius - .5 if y < radius else (size - radius - .5 if y >= size - radius else y)
            if (x - cx) ** 2 + (y - cy) ** 2 <= radius * radius:
                keep.add((x, y))
    return keep


def layers(keep):
    # Skrajne piksele ksztaltu to ciemny obrys, nastepne - szyna rzadkosci.
    sides = ((1, 0), (-1, 0), (0, 1), (0, -1))
    corners = sides + ((1, 1), (1, -1), (-1, 1), (-1, -1))
    edge = {p for p in keep if any((p[0]+dx, p[1]+dy) not in keep for dx, dy in sides)}
    rim = {p for p in keep - edge if any((p[0]+dx, p[1]+dy) in edge for dx, dy in corners)}
    return edge, rim


def build(color):
    rarity = color
    panel = Image.open(ROOT / 'Image/image 212.png').convert('RGBA')
    slot = panel.crop((32, 32, 32 + SIZE, 32 + SIZE))
    # Pelny kolor zostaje na gornej szynie, zeby piec stopni dalo sie rozpoznac
    # tak samo jak wczesniej; boki i dol sa sciemniane jak w skinie Flash.
    rails = {'top': rarity,
             'left': blend(rarity, (225, 235, 229), .08),
             'bottom': blend(rarity, (14, 24, 28), .38),
             'right': blend(rarity, (14, 24, 28), .24)}
    # Jednolity odcien tla - srodek i paski krawedzi sa kafelkowane przy
    # wiekszym slocie, wiec gradient dalby widoczne szwy.
    tint = blend(rarity, (255, 255, 255), BACKGROUND_LIGHT)

    def rail(x, y):
        near = {'top': y, 'bottom': SIZE - 1 - y, 'left': x, 'right': SIZE - 1 - x}
        first, second = sorted(near, key=lambda side: near[side])[:2]
        # Na rogu obie szyny sa tak samo blisko - biora srednia, inaczej kat
        # wygladalby na urwany w miejscu spotkania dwoch odcieni.
        if near[second] - near[first] <= 1:
            return blend(rails[first], rails[second], .5)
        return rails[first]

    keep = rounded(CORNER_RADIUS)
    edge, rim = layers(keep)
    image = Image.new('RGBA', (SIZE, SIZE), (0, 0, 0, 0))
    for point in keep:
        if point in edge:
            color = (17, 28, 32, 255)
        elif point in rim:
            color = rail(*point)
        else:
            color = blend(slot.getpixel(point), tint, BACKGROUND_MIX)
        image.putpixel(point, color)
    return image


def rarity_palette():
    # Kolory rzadkosci bierzemy ze wspoldzielonych assetow - te powstaja
    # z server/data/lib/core/rarity.lua przez client/make-map-frames.py.
    return [(name, Image.open(SHARED / (name + '.png')).convert('RGBA').getpixel((1, 1)))
            for name in NAMES]


def map_palette():
    # Motywy map maja kolory w dungeon.lua, tak samo jak wspoldzielone ramki.
    source = (SERVER / 'data/lib/core/dungeon.lua').read_text()
    maps = re.findall(r"name = '(\w+)', color = '(#[0-9a-fA-F]{6})'", source)
    assert len(maps) == 8, maps
    return [(name.lower(), bytes.fromhex(color[1:]) + b'\xff') for name, color in maps]


def verify(image, color):
    assert image.size == (SIZE, SIZE)
    color = tuple(color)
    # A fully opaque item sprite may occupy the whole 30px interior.
    # Even then, the whole colored rim stays outside it.
    assert image.getpixel((16, 1)) == color
    # Proste odcinki sa jednolite, inaczej kafelkowany pasek krawedzi
    # powtorzylby luk w polowie dluzszego slotu.
    for i in range(CORNER_RADIUS, SIZE - CORNER_RADIUS):
        assert image.getpixel((i, 0)) == image.getpixel((0, i)) == (17, 28, 32, 255)
        assert image.getpixel((i, 1)) == color
        assert image.getpixel((1, i)) == blend(color, (225, 235, 229), .08)
    # Kazdy piksel obrysu, rogi wlacznie, jest barwny. Dawny metalowy
    # narozik (143, 156, 145) mial rozstep kanalow 13.
    for point in layers(rounded(CORNER_RADIUS))[1]:
        assert spread(image.getpixel(point)) >= spread(color) / 2
    # Wyciety rog jest przezroczysty i miesci sie w naroznikach nine-slice.
    cut = [p for p in [(x, y) for x in range(SIZE) for y in range(SIZE)]
           if image.getpixel(p)[3] == 0]
    assert cut
    for x, y in cut:
        assert min(x, SIZE - 1 - x) < 4 and min(y, SIZE - 1 - y) < 4
    # Tlo pod sprite'em jest przesuniete w strone koloru ramki.
    plain = Image.open(ROOT / 'Image/image 212.png').convert('RGBA').crop((32, 32, 32 + SIZE, 32 + SIZE))
    for point in [(4, 4), (16, 16), (29, 29)]:
        assert distance(image.getpixel(point), color) < distance(plain.getpixel(point), color)
    for size in [(34, 34), (40, 40), (64, 64), (48, 64)]:
        expanded = nine(image, size, 4)
        assert expanded.crop((0, 0, 4, 4)).tobytes() == image.crop((0, 0, 4, 4)).tobytes()
        assert expanded.getpixel((size[0]//2, 1)) == image.getpixel((16, 1))


def tiled(image, size):
    result = Image.new('RGBA', size)
    for y in range(0, size[1], image.height):
        for x in range(0, size[0], image.width):
            result.paste(image, (x, y))
    return result


def nine(image, size, border):
    # UIWidget::drawImage tiles the center and edge strips; it does not scale.
    xs = [0, border, image.width-border, image.width]
    ys = [0, border, image.height-border, image.height]
    dx = [0, border, size[0]-border, size[0]]
    dy = [0, border, size[1]-border, size[1]]
    result = Image.new('RGBA', size)
    for row in range(3):
        for col in range(3):
            crop = image.crop((xs[col], ys[row], xs[col+1], ys[row+1]))
            piece = tiled(crop, (dx[col+1]-dx[col], dy[row+1]-dy[row]))
            result.paste(piece, (dx[col], dy[row]))
    return result


def preview():
    maps = map_palette()
    canvas = Image.new('RGBA', (590, 560), '#243239')
    draw = ImageDraw.Draw(canvas)
    font = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf', 11)
    draw.text((15, 12), 'Flash item frames - component preview, not an in-game screenshot', font=font, fill='#dddcc6')
    draw.text((15, 35), 'Item dimensions and frame colors preserved; 2px rim, rounded corners.', font=font, fill='#aebbbb')
    for label, x in [('Shared 34px', 110), ('Flash 34px', 225), ('Flash 40px', 338), ('Flash 64px', 457)]:
        draw.text((x, 60), label, font=font, fill='#dfbb70')
    for row, name in enumerate(NAMES):
        y = 88 + row*74
        draw.text((15, y+10), name.title(), font=font, fill='#dddcc6')
        canvas.alpha_composite(Image.open(SHARED / (name + '.png')).convert('RGBA'), (128, y))
        new = Image.open(OUT / (name + '.png')).convert('RGBA')
        canvas.alpha_composite(new, (247, y))
        canvas.alpha_composite(nine(new, (40, 40), 4), (357, y-3))
        canvas.alpha_composite(nine(new, (64, 64), 4), (478, y-3))
    draw.text((15, 470), 'Dungeon themes 34px', font=font, fill='#dfbb70')
    for column, (name, _) in enumerate(maps):
        x = 15 + column*70
        canvas.alpha_composite(Image.open(OUT_MAPS / (name + '.png')).convert('RGBA'), (x, 492))
        draw.text((x, 530), name.title()[:8], font=font, fill='#aebbbb')
    canvas.resize((1180, 1120), Image.Resampling.NEAREST).convert('RGB').save(ROOT / 'rarity-frames-preview.png')


if __name__ == '__main__':
    groups = [(OUT, rarity_palette()), (OUT_MAPS, map_palette())]
    for folder, palette in groups:
        folder.mkdir(parents=True, exist_ok=True)
        for name, color in palette:
            image = build(tuple(color))
            image.save(folder / (name + '.png'), optimize=True)
            verify(image, color)
    preview()
    print('Built {} Flash frames (five rarities, eight dungeon themes); '
          '2px sprite padding and the original colors preserved.'
          .format(sum(len(palette) for _, palette in groups)))
