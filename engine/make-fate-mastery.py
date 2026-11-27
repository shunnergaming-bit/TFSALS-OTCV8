"""Wyciagnij wezly mastery z drzewka Path of Building i przelicz ich efekty na nasze.

Mastery to wezel z wyborem: kupujesz jeden, ale wybierasz jeden z kilku efektow.
W geometrii Fate ich dotad nie bylo - `fate-pob-layout.json` swiadomie je pomijal.
Ten skrypt dokleja je **obok** istniejacego ukladu: pozycje i polaczenia sa oryginalne,
a dotychczasowe wezly, ich identyfikatory i zakupy zostaja nietkniete.

Kazdy mastery w Path of Exile stoi w srodku swojej grupy (orbita 0), wiec pozycja to
wprost srodek grupy - nie trzeba liczyc katow orbit.

Uruchamianie z katalogu repozytorium:
    python3 server/make-fate-mastery.py [sciezka/do/tree.lua] > server/fate-pob-mastery.json
"""
import hashlib
import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_TREE = Path('/tmp/lotus-pob-reference/src/TreeData/3_29/tree.lua')
LAYOUT = ROOT / 'server/fate-pob-layout.json'

# Ile najmniej efektow musi zostac po tlumaczeniu, zeby wezel mial sens. Wybor
# z jednej opcji nie jest wyborem.
MIN_EFFECTS = 2
# Ile najwyzej pokazujemy - dluzsza lista nie miesci sie w oknie wyboru.
MAX_EFFECTS = 5
# Mastery musi lezec blisko wezla, do ktorego jest podpiety. Wieksza odleglosc znaczy,
# ze grupa nalezy do innego drzewka (ascendancy, bloodline) i wezel nas nie dotyczy.
MAX_NEIGHBOUR_DISTANCE = 600.0

EXPORT_LUA = r'''
local tree = dofile(arg[1])
local function esc(s)
  return (s:gsub('[\\"]', '\\%0'):gsub('\n', '\\n'):gsub('\r', ''):gsub('\t', ' '))
end
local out = {}
for id, node in pairs(tree.nodes) do
  if type(id) == 'number' and node.isMastery and node.group and tree.groups[node.group] then
    local group = tree.groups[node.group]
    local links = {}
    for _, list in ipairs({node['in'] or {}, node.out or {}}) do
      for _, other in ipairs(list) do links[#links + 1] = tostring(other) end
    end
    local effects = {}
    for _, effect in ipairs(node.masteryEffects or {}) do
      local stats = {}
      for _, line in ipairs(effect.stats or {}) do stats[#stats + 1] = '"' .. esc(line) .. '"' end
      effects[#effects + 1] = string.format('{"id":%d,"stats":[%s]}',
        effect.effect or 0, table.concat(stats, ','))
    end
    out[#out + 1] = string.format(
      '{"id":%d,"name":"%s","x":%.6f,"y":%.6f,"links":[%s],"effects":[%s]}',
      id, esc(node.name or ''), group.x, group.y,
      table.concat(links, ','), table.concat(effects, ','))
  end
end
io.write('[', table.concat(out, ','), ']')
'''


def read_masteries(tree_path):
    script = Path(subprocess.run(['mktemp', '--suffix=.lua'], capture_output=True,
                                 text=True, check=True).stdout.strip())
    try:
        script.write_text(EXPORT_LUA)
        dump = subprocess.run(['lua', str(script), str(tree_path)],
                              capture_output=True, text=True, check=True)
    finally:
        script.unlink(missing_ok=True)
    return json.loads(dump.stdout)


def build(tree_path):
    helpers = __import__('runpy').run_path(str(ROOT / 'server/make-fate-identity.py'))
    translate, describe, icon_for = helpers['translate'], helpers['describe'], helpers['icon_for']
    name_for, weight = helpers['name_for'], helpers['weight']

    layout = json.loads(LAYOUT.read_text())
    positions = {node['id']: (node['x'], node['y']) for node in layout['nodes']}

    kept, skipped = [], {'far': 0, 'unlinked': 0, 'effects': 0}
    for mastery in sorted(read_masteries(tree_path), key=lambda entry: entry['id']):
        links = sorted({int(other) for other in mastery['links']} & positions.keys())
        if not links:
            skipped['unlinked'] += 1
            continue
        distance = min((mastery['x'] - positions[other][0]) ** 2
                       + (mastery['y'] - positions[other][1]) ** 2 for other in links) ** .5
        if distance > MAX_NEIGHBOUR_DISTANCE:
            skipped['far'] += 1
            continue

        effects = []
        for effect in mastery['effects']:
            bonus = {}
            for line in effect['stats']:
                translated, matched = translate(line)
                if matched:
                    for group, values in translated.items():
                        for key, value in values.items():
                            bonus.setdefault(group, {})
                            bonus[group][key] = bonus[group].get(key, 0) + value
            # Efekt slabszy od malego wezla nie jest wyborem, tylko wypelniaczem.
            if weight(bonus) >= 5:
                effects.append(dict(name=name_for(bonus), bonus=bonus,
                                    info=describe(bonus), icon=icon_for(bonus)))
        # Dwa efekty o tej samej nazwie czytaja sie jak pomylka - zostaje mocniejszy.
        best = {}
        for effect in effects:
            current = best.get(effect['name'])
            if not current or weight(effect['bonus']) > weight(current['bonus']):
                best[effect['name']] = effect
        effects = sorted(best.values(), key=lambda entry: -weight(entry['bonus']))[:MAX_EFFECTS]
        if len(effects) < MIN_EFFECTS:
            skipped['effects'] += 1
            continue

        kept.append(dict(pobId=mastery['id'], name=mastery['name'], x=mastery['x'],
                         y=mastery['y'], links=links, effects=effects))
    return kept, skipped


def main():
    tree_path = Path(sys.argv[1]) if len(sys.argv) > 1 else DEFAULT_TREE
    if not tree_path.exists():
        sys.exit(f'Brak {tree_path} - podaj sciezke do tree.lua z PathOfBuilding-dev.zip')

    kept, skipped = build(tree_path)
    print(f'mastery przyjetych: {len(kept)}', file=sys.stderr)
    print(f'  bez polaczenia z naszym grafem: {skipped["unlinked"]}', file=sys.stderr)
    print(f'  za daleko (inne drzewko): {skipped["far"]}', file=sys.stderr)
    print(f'  za malo przetlumaczonych efektow: {skipped["effects"]}', file=sys.stderr)
    print(f'  efektow razem: {sum(len(entry["effects"]) for entry in kept)}', file=sys.stderr)

    print(json.dumps(dict(source=dict(name='Path of Building Community', tree='3_29',
                                      file=tree_path.name,
                                      sha256=hashlib.sha256(tree_path.read_bytes()).hexdigest()),
                          nodes=kept), indent=1, sort_keys=True))


if __name__ == '__main__':
    main()
