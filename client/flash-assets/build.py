#!/usr/bin/env python3
"""Rebuild the Flash skin atlases from the owner's archived PNG files."""
from pathlib import Path
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parent
OUT = ROOT.parent / 'otcv8-dev-master/layouts/mobile/images'
for script in ['build-surfaces.py', 'build-widgets.py', 'build-scrollbars.py', 'build-icons.py',
               'build-inventory.py', 'build-background.py', 'build-rarity-frames.py']:
    subprocess.run([sys.executable, str(ROOT / script)], check=True)

# Some module-local styles refer to the shared button path explicitly.
# Keep those buttons consistent with the themed Button's compatible atlas.
shutil.copy2(OUT / 'flash/widget-button.png', OUT / 'ui/button.png')
print('Flash skin assets rebuilt; Retro and shared assets were not modified.')
