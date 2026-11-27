#!/usr/bin/env python3
"""Generuje wysoki wariant przycisku (46 px na stan) dla obu layoutow.

Zwykly przycisk ma teksture 22x69 (trzy stany po 23 px) i `image-border: 3`.
Rozciagniety do 46 px srodek pokazuje pasy - jasny highlight z gory i akcent z
dolu rozjezdzaja sie na kilka pikseli. Tutaj powstaje osobna tekstura, w ktorej
ramka i akcenty zostaja 1:1, a rozciaga sie tylko jednolita, szumiaca srodkowa
czesc - kafelkowana, wiec bez pasow.

    python3 client/make-button-large.py
"""
import os
import sys

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CLIENT = os.path.join(ROOT, 'client', 'otcv8-dev-master')

STATE_HEIGHT = 23      # wysokosc jednego stanu w oryginale
STATES = 3             # normal / hover / pressed
TARGET_HEIGHT = 46     # wysokosc jednego stanu w nowej teksturze

TOP_ROWS = 4           # ramka + gorny highlight
BOTTOM_ROWS = 5        # dolny akcent + ramka

SOURCES = [
    ('layouts/mobile/images/flash/widget-button.png',
     'layouts/mobile/images/flash/widget-button-large.png'),
    ('layouts/retro/images/ui/button.png',
     'layouts/retro/images/ui/button-large.png'),
    ('data/images/ui/button.png',
     'data/images/ui/button-large.png'),
]


def build_state(source, state_index):
    top = state_index * STATE_HEIGHT
    state = source.crop((0, top, source.width, top + STATE_HEIGHT))

    middle_start = TOP_ROWS
    middle_end = STATE_HEIGHT - BOTTOM_ROWS          # wylacznie
    middle_rows = middle_end - middle_start
    fill_rows = TARGET_HEIGHT - TOP_ROWS - BOTTOM_ROWS

    out = Image.new('RGBA', (source.width, TARGET_HEIGHT), (0, 0, 0, 0))
    out.paste(state.crop((0, 0, source.width, TOP_ROWS)), (0, 0))

    for i in range(fill_rows):
        row_y = middle_start + (i % middle_rows)
        row = state.crop((0, row_y, source.width, row_y + 1))
        out.paste(row, (0, TOP_ROWS + i))

    out.paste(state.crop((0, middle_end, source.width, STATE_HEIGHT)),
              (0, TARGET_HEIGHT - BOTTOM_ROWS))
    return out


def main():
    for relative_source, relative_target in SOURCES:
        source_path = os.path.join(CLIENT, relative_source)
        if not os.path.isfile(source_path):
            sys.exit('brak pliku: ' + source_path)

        source = Image.open(source_path).convert('RGBA')
        if source.height != STATE_HEIGHT * STATES:
            sys.exit('%s ma %d px wysokosci, oczekiwano %d'
                     % (relative_source, source.height, STATE_HEIGHT * STATES))

        out = Image.new('RGBA', (source.width, TARGET_HEIGHT * STATES), (0, 0, 0, 0))
        for state_index in range(STATES):
            out.paste(build_state(source, state_index), (0, state_index * TARGET_HEIGHT))

        target_path = os.path.join(CLIENT, relative_target)
        out.save(target_path)
        print('%s -> %s (%dx%d)' % (relative_source, relative_target, out.width, out.height))


if __name__ == '__main__':
    main()
