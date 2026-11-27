#!/usr/bin/env python3
"""Size the generated equipment background for Flash's default inventory panel."""
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent
SOURCE = ROOT / 'generated/inventory-background-master.png'
TARGET = ROOT.parent / 'otcv8-dev-master/layouts/mobile/images/flash/inventory-background.png'

# Sidebar 198 + default extra width 20, container padding 6, content margins 7.
# Height 216 minus header 23, bottom 3 and inventoryPanel top margin 2.
with Image.open(SOURCE) as image:
    image.convert('RGB').resize((205, 188), Image.Resampling.LANCZOS).save(TARGET, optimize=True)
print(f'Flash inventory background: {TARGET.name}, 205 x 188')
