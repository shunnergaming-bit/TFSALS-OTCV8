"""Extract the reference art from the user-supplied PoB source archive.

Usage: python3 client/make-fate-pob-assets.py /path/to/PathOfBuilding-dev.zip
No archive code is executed. Stat icons are extracted using the original sprite
coordinates, then baked to 64px so OTCv8 can batch drawIcon at every supported zoom
(upscaled DrawQueueItemTexturedRect bypasses cache). One icon per bonus category
that a Fate node can carry - the server sends the category in the node's "icon" field.
"""
import argparse
from io import BytesIO
from pathlib import Path
import re
from zipfile import ZipFile

from PIL import Image

# Ramki mastery leza w katalogu danej wersji drzewka, a nie obok reszty ramek.
VERSIONED_ASSETS = {'mastery-3': 'MasteryFrameUnallocated',
                    'mastery-connected-3': 'MasteryFrameCanAllocate',
                    'mastery-active-selected-3': 'MasteryFrameAllocated'}
ASSETS = ['Background2', 'PSSkillFrame', 'PSSkillFrameActive',
          'PSSkillFrameHighlighted', 'NotableFrameUnallocated',
          'NotableFrameAllocated', 'NotableFrameCanAllocate',
          'KeystoneFrameUnallocated', 'KeystoneFrameAllocated',
          'KeystoneFrameCanAllocate', 'PSStartNodeBackgroundInactive',
          'PSGroupBackground1', 'PSGroupBackground2', 'PSGroupBackground3']
# Ikona wezla w Fate. Klucz to kategoria, ktora wysyla serwer (pole "icon", liczone
# z bonusu wezla - patrz icon_for w server/make-fate-identity.py), wartosc to nazwa
# grafiki w zrodle Path of Building. Dzieki temu dowolny wezel ma ikone mowiaca, co daje.
ICONS = {
    'strength': 'plusstrength',
    'dexterity': 'plusdexterity',
    'intelligence': 'plusintelligence',
    'life': 'life1',
    'attackspeed': 'attackspeed',
    'critchance': 'criticalstrikechance',
    'critdamage': 'criticalstrikemultiplier',
    'mana': 'mana',
    'lifeleech': 'lifeleech',
    'manaleech': 'ManaLeechThemedNode',
    'physical': 'PhysicalDamageNode',
    'spell': 'IncreasedSpellDamageNode',
    'armour': 'ArmourNode',
    'energyshield': 'EnergyShieldNode',
    'fire': 'FireResistNode',
    'cold': 'ColdResistNode',
    'lightning': 'LightningResistNode',
    'chaos': 'ChaosResistNode',
    'movement': 'MovementSpeedandEvasionPassive',
    'liferegen': 'LifeRegenerationGainRegenNotable',
}


def build(archive):
    output = Path(__file__).resolve().parent / 'otcv8-dev-master/modules/game_fate/pob'
    output.mkdir(parents=True, exist_ok=True)
    with ZipFile(archive) as source:
        prefix = 'PathOfBuilding-dev/'
        for asset in ASSETS:
            (output / (asset + '.png')).write_bytes(source.read(prefix + 'src/TreeData/' + asset + '.png'))
        for name, asset in VERSIONED_ASSETS.items():
            # Oryginaly maja po ~900 px - tyle co cale drzewko na ekranie. Wezel mastery
            # rysujemy w rozmiarze notable'a (48 px), wiec zrodlo skalujemy do 96 px:
            # 1:1 przy najwiekszym przyblizeniu i w polowie przy zoomie 1.0.
            frame = Image.open(BytesIO(source.read(prefix + 'src/TreeData/3_29/' + name + '.png')))
            frame.resize((96, 96), Image.Resampling.LANCZOS).save(output / (asset + '.png'))
        (output / 'LICENSE-PathOfBuilding.txt').write_bytes(source.read(prefix + 'LICENSE.md'))
        sprites = source.read(prefix + 'src/TreeData/3_29/sprites.lua').decode()
        # Male i duze wezly maja osobne sekcje wspolrzednych, ale ten sam arkusz.
        sections = [sprites.split('["normalActive"]=', 1)[1].split('["notableActive"]=', 1)[0],
                    sprites.split('["notableActive"]=', 1)[1].split('["keystoneActive"]=', 1)[0]]
        sheet = Image.open(BytesIO(source.read(prefix + 'src/TreeData/3_29/skills-3.jpg')))
        for category, name in ICONS.items():
            pattern = r'\["Art/2DArt/SkillIcons/passives/' + name + r'\.png"\]\s*=\s*\{([^}]+)\}'
            match = next((found for found in (re.search(pattern, section) for section in sections) if found), None)
            if not match:
                raise ValueError('Missing source sprite: ' + name)
            rect = {key: int(value) for key, value in re.findall(r'\["(x|y|w|h)"\]\s*=\s*(\d+)', match[1])}
            x, y, width, height = (rect[key] for key in ('x', 'y', 'w', 'h'))
            sheet.crop((x, y, x + width, y + height)).resize((64, 64), Image.Resampling.LANCZOS).save(output / ('icon-' + category + '.png'))
    # Reproduce PoB DrawAsset(isHalf=true), without two rotated UI widgets.
    half = Image.open(output / 'PSGroupBackground3.png')
    full = Image.new('RGBA', (half.width, half.height * 2))
    full.paste(half, (0, 0))
    full.paste(half.transpose(Image.Transpose.FLIP_TOP_BOTTOM), (0, half.height))
    # A 2048px native atlas rejects 512px cells altogether. Keep this shared
    # decoration in a 256px cell; its world dimensions live in atlas metadata.
    full.thumbnail((256, 256), Image.Resampling.LANCZOS)
    full.save(output / 'PSGroupBackground3Full.png')
    print(f'PoB assets: {len(ASSETS) + len(VERSIONED_ASSETS)} source textures, {len(ICONS)} cacheable stat icons, '
          'mirrored group background and license')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('archive')
    build(parser.parse_args().archive)
