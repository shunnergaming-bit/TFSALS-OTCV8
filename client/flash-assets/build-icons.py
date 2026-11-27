#!/usr/bin/env python3
"""Build Flash-only icon overrides from the supplied Image.7z artwork.

Run from any directory with Python 3 and Pillow. The output is confined to the
internal ``mobile`` layout (labelled Flash by the client). The supplied Flash
symbols and existing client symbols are fitted into consistent 20px rectangles.
"""

from __future__ import annotations

import hashlib
from io import BytesIO
import json
from pathlib import Path
import shutil

from PIL import Image, ImageDraw


ROOT = Path(__file__).resolve().parent
CLIENT = ROOT.parent / "otcv8-dev-master"
SOURCE = ROOT / "Image"
TARGET = CLIENT / "layouts/mobile/images"
BACKUP = CLIENT.parent / "backups-flash-fixes-20260917/icons"

# Original Flash symbols, fitted to the 20px icon rectangles of this layout.
# Missing semantic equivalents intentionally use the existing shared icon.
TOPBUTTONS = {
    "attributes": (110, "character window: connected character attributes"),
    "battle": (102, "sword and opponent list"),
    "buttons": (259, "general controls list"),
    "combatcontrols": (141, "combat sword"),
    "healthinfo": (205, "health information list"),
    "hotkeys": (214, "action grid"),
    "inventory": (268, "containers"),
    "minimap": (327, "folded map"),
    "questlog": (93, "written quest journal"),
    "skills": (328, "character statistics"),
    "viplist": (175, "social contacts"),
}

# These originals include their own square slot frame. The current client uses
# 34px slots, while the supplied originals are 38px. Keep the widget/item size.
SLOTS = {
    "ammo": 326,
    "back": 166,
    "body": 309,
    "feet": 276,
    "finger": 94,
    "head": 269,
    "left-hand": 294,
    "legs": 85,
    "neck": 187,
    "right-hand": 105,
}

# Existing 20x40 combat atlases already contain these exact supplied Flash
# images. Keep the normal/checked clips at y=0/y=20 through the shared fallback.
SHARED_COMBAT_FRAMES = {
    "chasemode": (284, 117),
    "fightbalanced": (316, 64),
    "fightdefensive": (95, 155),
    "fightoffensive": (274, 154),
    "mount": (306, 238),
    "safefight": (97, 287),
}


def digest(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def save_image(image: Image.Image, relative: str) -> Path:
    target = TARGET / relative
    backup = BACKUP / relative
    encoded = BytesIO()
    image.save(encoded, format="PNG", optimize=True)
    content = encoded.getvalue()
    if target.exists() and target.read_bytes() == content:
        return target
    if target.exists() and not backup.exists():
        backup.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(target, backup)
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_bytes(content)
    return target


def make_icon(number: int, size: tuple[int, int]) -> tuple[Image.Image, Path]:
    source = SOURCE / f"image {number}.png"
    with Image.open(source) as original:
        image = original.convert("RGBA")
    if image.size != size:
        image = image.resize(size, Image.Resampling.LANCZOS)
    return image, source


def main() -> None:
    entries = []

    def record(relative: str, number: int, label: str, blessed: bool = False) -> None:
        size = (20, 20) if relative.startswith("topbuttons/") else (34, 34)
        image, source = make_icon(number, size)
        if blessed:
            # Retain the established gold indication, including its exact color
            # and 1px inset, instead of silently changing equipped/blessed state.
            reference = CLIENT / "data/images" / relative
            with Image.open(reference) as original:
                gold = original.convert("RGBA").getpixel((1, 1))
            ImageDraw.Draw(image).rectangle((1, 1, 32, 32), outline=gold, width=1)
        target = save_image(image, relative)
        entries.append({
            "target": str(target.relative_to(CLIENT)),
            "source": str(source.relative_to(ROOT)),
            "source_type": "supplied_archive",
            "source_sha256": digest(source),
            "output_sha256": digest(target),
            "size": list(size),
            "meaning": label,
            "blessed_outline": blessed,
        })

    for name, (number, label) in TOPBUTTONS.items():
        record(f"topbuttons/{name}.png", number, label)

    # TopButton clips a single 20x20 frame. Shared icons include 11px and 16px
    # pixel art; center these at their native size so neither transparent tiling
    # nor blurry upscaling changes the symbol. Settings uses its original wrench
    # and Spell List its book instead of assigning unrelated supplied artwork.
    for source in sorted((CLIENT / "data/images/topbuttons").glob("*.png")):
        if source.stem in TOPBUTTONS:
            continue
        with Image.open(source) as original:
            symbol = original.convert("RGBA")
        assert symbol.width == symbol.height, f"Unexpected icon atlas: {source}"
        source_size = list(symbol.size)
        if symbol.width > 20:
            symbol.thumbnail((20, 20), Image.Resampling.LANCZOS)
        image = Image.new("RGBA", (20, 20))
        image.alpha_composite(symbol, ((20 - symbol.width) // 2, (20 - symbol.height) // 2))
        target = save_image(image, f"topbuttons/{source.name}")
        entries.append({
            "target": str(target.relative_to(CLIENT)),
            "source": str(source.relative_to(CLIENT)),
            "source_type": "shared_client",
            "source_sha256": digest(source),
            "output_sha256": digest(target),
            "source_size": source_size,
            "size": [20, 20],
            "meaning": f"{source.stem} original client symbol",
            "normalization": "native-size centered on transparent 20x20; shrink only if necessary",
            "blessed_outline": False,
        })
    for name, number in SLOTS.items():
        record(f"game/slots/{name}.png", number, f"{name} equipment slot")
        record(f"game/slots/{name}-blessed.png", number,
               f"{name} equipment slot, blessed", blessed=True)
    # Occupied equipment slots are switched to InventoryItem at runtime. Its
    # generic Item image must match the Flash placeholders too; it also covers
    # inventory extensions that intentionally have no equipment silhouette.
    record("ui/item.png", 304, "generic occupied or untyped item slot")
    record("ui/item-blessed.png", 304, "generic item slot, blessed", blessed=True)

    shared_combat = []
    for name, numbers in SHARED_COMBAT_FRAMES.items():
        relative = f"game/combatmodes/{name}.png"
        with Image.open(CLIENT / "data/images" / relative) as original:
            atlas = original.convert("RGBA")
        assert atlas.size == (20, 40), relative
        for y, number in zip((0, 20), numbers):
            source, _ = make_icon(number, (20, 20))
            assert atlas.crop((0, y, 20, y + 20)).tobytes() == source.tobytes(), relative
        shared_combat.append({
            "shared_atlas": f"data/images/{relative}",
            "normal_source": f"Image/image {numbers[0]}.png",
            "checked_source": f"Image/image {numbers[1]}.png",
            "size": [20, 40],
            "pixel_identical": True,
        })

    fallback = {}
    for group in ("topbuttons", "game/slots", "game/combatmodes"):
        fallback[group] = sorted(
            path.name for path in (CLIENT / "data/images" / group).glob("*.png")
            if not (TARGET / group / path.name).exists()
        )
    manifest = {
        "description": "Flash icon mapping from the user-supplied Image.7z",
        "resize": "supplied art: Pillow LANCZOS; shared pixel art: native size, centered in RGBA 20x20",
        "entries": entries,
        "shared_fallback": fallback,
        "corrected_shared_topbuttons": {
            "options.png": "normalized shared settings wrench; supplied character artwork belongs to attributes.png",
            "spelllist.png": "normalized shared spell book; image 198.png is an ice effect, not a spell-list symbol",
        },
        "shared_combat_identical_to_supplied_art": shared_combat,
        "inventory_frame": "image 164.png deliberately unused: its 176x154 layout does not fit the extended equipment slots",
    }
    (ROOT / "icons-manifest.json").write_text(
        json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
    )
    print(f"Built {len(entries)} Flash icons in {TARGET}")


if __name__ == "__main__":
    main()
