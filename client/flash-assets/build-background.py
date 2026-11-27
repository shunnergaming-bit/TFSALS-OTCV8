#!/usr/bin/env python3
"""Install the generated Flash login artwork without changing the Retro asset."""
from pathlib import Path
import shutil

ROOT = Path(__file__).resolve().parent
SOURCE = ROOT / 'generated/login-background-master.png'
TARGET = ROOT.parent / 'otcv8-dev-master/layouts/mobile/images/background.png'
shutil.copy2(SOURCE, TARGET)
print('Flash login background: images/background.png')
