"""Place every existing Fate passive on Path of Building's grouped tree geometry.

Identyfikatory wezlow (czyli to, co gracz ma kupione) pochodza z make-fate.py i nigdy sie
nie zmieniaja. Geometria pochodzi z fate-pob-layout.json, a nazwy i bonusy - z
fate-pob-identity.json (patrz make-fate-identity.py). Zadna liczba z Path of Exile nie
trafia do gry wprost: kazdy wezel opisany jest bonusem, ktory nasz silnik naprawde liczy.

1031 wezlow stoi na podzielonych odcinkach oryginalu - te dziedzicza temat najblizszego
wezla z Path of Building, w polowie jego sily.

Run from the repository root: python3 server/make-fate-pob.py > server/data/lib/core/fate.lua
"""
from collections import defaultdict, deque
from functools import lru_cache
import copy
import heapq
import json
import math
import sys
from pathlib import Path
import runpy

ROOT = Path(__file__).resolve().parents[1]
REFERENCE = ROOT / 'server/fate-pob-layout.json'
IDENTITY = ROOT / 'server/fate-pob-identity.json'
MASTERY = ROOT / 'server/fate-pob-mastery.json'
# Wezly mastery dostaja wlasny zakres identyfikatorow, powyzej wszystkiego, co juz
# siedzi w storage graczy (ostatni zajety to 6739).
MASTERY_ID_BASE = 7000
WORLD_SCALE = 0.667
MIN_REFERENCE_SPACING = 90.0


class SpatialIndex:
    def __init__(self):
        self.cells = defaultdict(list)

    def add(self, x, y):
        self.cells[(math.floor(x / MIN_REFERENCE_SPACING),
                    math.floor(y / MIN_REFERENCE_SPACING))].append((x, y))

    def clear(self, x, y):
        cx, cy = math.floor(x / MIN_REFERENCE_SPACING), math.floor(y / MIN_REFERENCE_SPACING)
        return all((x-a)**2 + (y-b)**2 >= MIN_REFERENCE_SPACING**2
                   for dx in (-1, 0, 1) for dy in (-1, 0, 1)
                   for a, b in self.cells[(cx+dx, cy+dy)])


def _edge_length(edge, positions):
    if 'arc' in edge:
        return abs(edge['arc']['sweep']) * edge['arc']['r']
    a, b = positions[edge['a']], positions[edge['b']]
    return math.hypot(a[0]-b[0], a[1]-b[1])


@lru_cache(maxsize=1)
def _layout():
    reference = json.loads(REFERENCE.read_text())
    positions = {n['id']: (n['x'], n['y']) for n in reference['nodes']}
    edges = copy.deepcopy(reference['edges'])
    spatial = SpatialIndex()
    for x, y in positions.values():
        spatial.add(x, y)
    heap, settled = [], []
    serial = 0
    for edge in edges:
        heapq.heappush(heap, (-_edge_length(edge, positions), serial, edge))
        serial += 1
    extra = []
    while len(positions) < 3037:
        if not heap:
            raise ValueError('Reference geometry has no remaining safe subdivision')
        _, _, edge = heapq.heappop(heap)
        a, b = positions[edge['a']], positions[edge['b']]
        # Some original PoB connections pass close to unrelated nodes. Move the
        # subdivision a little along the same exact line/orbit in that case.
        candidate = None
        fractions = [0.5] + [0.5 + sign*step/40 for step in range(1, 17) for sign in (-1, 1)]
        for fraction in fractions:
            if 'arc' in edge:
                arc = edge['arc']
                angle = arc['start'] + arc['sweep'] * fraction
                x, y = arc['x'] + math.sin(angle)*arc['r'], arc['y'] - math.cos(angle)*arc['r']
            else:
                x, y = a[0]+(b[0]-a[0])*fraction, a[1]+(b[1]-a[1])*fraction
            if spatial.clear(x, y):
                candidate = (x, y, fraction)
                break
        if candidate is None:
            settled.append(edge)
            continue
        x, y, fraction = candidate
        nid = -(len(extra) + 1)
        positions[nid] = (x, y)
        extra.append(nid)
        spatial.add(x, y)
        left, right = {'a': edge['a'], 'b': nid}, {'a': nid, 'b': edge['b']}
        if 'arc' in edge:
            left['arc'] = dict(arc, sweep=arc['sweep']*fraction)
            right['arc'] = dict(arc, start=angle, sweep=arc['sweep']*(1-fraction))
        for child in (left, right):
            heapq.heappush(heap, (-_edge_length(child, positions), serial, child))
            serial += 1
    edges = settled + [entry[2] for entry in heap]
    assert len(positions) == 3037 and len(edges) == 3366
    return reference, positions, edges, extra


def decorations():
    reference, positions, _, _ = _layout()
    ox, oy = positions[reference['root']]
    dimensions = {1: (138, 138), 2: (178, 178), 3: (283, 286)}
    return [dict(x=round((g['x']-ox)*WORLD_SCALE, 6),
                 y=round((g['y']-oy)*WORLD_SCALE, 6), kind=g['kind'],
                 size=round(dimensions[g['kind']][0]*2.66*WORLD_SCALE, 6),
                 height=round(dimensions[g['kind']][1]*2.66*WORLD_SCALE, 6))
            for g in reference['groups']]


# Nazwa malego wezla, ktory dziedziczy temat po sasiedzie z Path of Building.
# Pierwszy pasujacy bonus wygrywa, wiec mocniejsze rodziny stoja wyzej.
DERIVED_NAMES = [
    ('mods', 'physicalIncrease', 'Physical Damage'),
    ('mods', 'spellIncrease', 'Spell Damage'),
    ('mods', 'armourIncrease', 'Armour'),
    ('mods', 'armour', 'Armour'),
    ('mods', 'energyShieldIncrease', 'Energy Shield'),
    ('mods', 'energyShield', 'Energy Shield'),
    ('mods', 'lifeIncrease', 'Life'),
    ('mods', 'manaIncrease', 'Mana'),
    ('mods', 'lifeRegen', 'Life Regeneration'),
    ('mods', 'manaRegen', 'Mana Regeneration'),
    ('mods', 'energyShieldRecharge', 'Energy Shield Recharge'),
    ('mods', 'moveSpeed', 'Movement Speed'),
    ('mods', 'fireRes', 'Fire Resistance'),
    ('mods', 'coldRes', 'Cold Resistance'),
    ('mods', 'lightningRes', 'Lightning Resistance'),
    ('mods', 'chaosRes', 'Death Resistance'),
    ('mods', 'poisonRes', 'Poison Resistance'),
    ('mods', 'holyRes', 'Holy Resistance'),
    ('mods', 'physicalRes', 'Physical Reduction'),
    ('special', 'critChance', 'Critical Strike Chance'),
    ('special', 'critDamage', 'Critical Strike Damage'),
    ('special', 'lifeLeechChance', 'Life Leech'),
    ('special', 'manaLeechChance', 'Mana Leech'),
    ('stats', 'Attack Speed', 'Attack Speed'),
    ('stats', 'Strength', 'Strength'),
    ('stats', 'Dexterity', 'Dexterity'),
    ('stats', 'Intelligence', 'Intelligence'),
    ('stats', 'Vitality', 'Vitality'),
]

# Ile punktow kosztuje wezel danej rangi. Rangi bierzemy z Path of Building, wiec
# to jedyne miejsce, gdzie ustawia sie cene calego drzewka.
COST = {'small': 1, 'notable': 2, 'gate': 3, 'root': 0, 'mastery': 2}


def halved(bonus):
    """Polowa sily sasiada dla wezla dostawionego na odcinku. Ujemne skladniki
    pomijamy - kara keystone'a nie ma prawa rozlac sie po calej sciezce."""
    out = {}
    for group, values in bonus.items():
        for key, value in values.items():
            if value <= 0:
                continue
            out.setdefault(group, {})[key] = max(1, value // 2)
    return out


def derived_name(bonus):
    for group, key, name in DERIVED_NAMES:
        if bonus.get(group, {}).get(key):
            return name
    return 'Fate'


def build():
    legacy = runpy.run_path(str(ROOT / 'server/make-fate.py'))
    nodes = copy.deepcopy(legacy['build']())
    reference, positions, edges, extra = _layout()
    original = {n['id']: n for n in reference['nodes']}
    old_by_id = {n['id']: n for n in nodes}
    mapping = {reference['root']: 1000}

    # Preserve the few expensive Fate nodes as visually prominent locations.
    notable_ids = sorted(n['id'] for n in nodes if n['kind'] == 'notable')
    notable_slots = sorted(n['id'] for n in reference['nodes']
                           if n['role'] in ('isNotable', 'isKeystone'))
    mapping.update(zip(notable_slots, notable_ids))
    unused_ids = sorted(old_by_id.keys() - set(mapping.values()))
    remaining_slots = sorted(original.keys() - mapping.keys()) + extra
    assert len(unused_ids) == len(remaining_slots)
    mapping.update(zip(remaining_slots, unused_ids))
    ox, oy = positions[reference['root']]
    for slot, nid in mapping.items():
        node = old_by_id[nid]
        px, py = positions[slot]
        node['x'] = round((px-ox)*WORLD_SCALE/68, 6)
        node['y'] = round((py-oy)*WORLD_SCALE/62, 6)
        node['requires'], node['neighbors'] = [], []
        node['linkPoints'], node['linkArc'] = {}, {}
        node['pobId'] = slot
        role = original[slot]['role'] if slot in original else 'normal'
        node['visualKind'] = ('root' if nid == 1000 else
                              'gate' if role in ('isKeystone', 'classStartIndex') else
                              'notable' if role in ('isNotable', 'isJewelSocket') else 'small')
        node.pop('ringLevel', None)
        node.pop('ringPrevious', None)

    for edge in edges:
        a, b = mapping[edge['a']], mapping[edge['b']]
        old_by_id[a]['neighbors'].append(b)
        old_by_id[b]['neighbors'].append(a)
    distance, queue = {1000: 0}, deque([1000])
    while queue:
        nid = queue.popleft()
        for neighbor in sorted(old_by_id[nid]['neighbors']):
            if neighbor not in distance:
                distance[neighbor] = distance[nid] + 1
                queue.append(neighbor)
    assert len(distance) == 3037

    for edge in edges:
        a, b = mapping[edge['a']], mapping[edge['b']]
        arc = None
        if 'arc' in edge:
            raw = edge['arc']
            arc = dict(x=(raw['x']-ox)*WORLD_SCALE, y=(raw['y']-oy)*WORLD_SCALE,
                       r=raw['r']*WORLD_SCALE, start=raw['start'], sweep=raw['sweep'])
        if (distance[a], a) > (distance[b], b):
            a, b = b, a
            if arc:
                arc = dict(arc, start=arc['start']+arc['sweep'], sweep=-arc['sweep'])
        target = old_by_id[b]
        target['requires'].append(a)
        if arc:
            samples = max(2, math.ceil(abs(arc['sweep'])*arc['r']*2))
            points = [(arc['x']+math.sin(arc['start']+arc['sweep']*i/samples)*arc['r'],
                       arc['y']-math.cos(arc['start']+arc['sweep']*i/samples)*arc['r'])
                      for i in range(samples+1)]
            target['linkArc'][a] = arc
        else:
            first = old_by_id[a]
            points = [(first['x']*68, first['y']*62), (target['x']*68, target['y']*62)]
        target['linkPoints'][a] = points
    add_masteries(nodes, old_by_id, mapping, (ox, oy))
    for node in nodes:
        node['requires'].sort()
        node['neighbors'].sort()

    apply_identity(nodes, old_by_id)
    return nodes


def add_masteries(nodes, by_id, mapping, origin):
    """Dokleja wezly mastery obok gotowego ukladu.

    Kazdy stoi w srodku swojej grupy w Path of Exile (orbita 0), wiec pozycja jest
    oryginalna, a dotychczasowe wezly nie ruszaja sie ani o piksel. Identyfikatory ida
    z wlasnego zakresu, wiec zakupy z bazy zostaja nietkniete."""
    reference = json.loads(MASTERY.read_text())['nodes']
    slot_of = {slot: nid for slot, nid in mapping.items()}
    ox, oy = origin
    taken = [(node['x'] * 68, node['y'] * 62) for node in nodes]
    index = SpatialIndex()
    for x, y in taken:
        index.add(x, y)

    next_id, skipped = MASTERY_ID_BASE, 0
    for entry in reference:
        x, y = (entry['x'] - ox) * WORLD_SCALE, (entry['y'] - oy) * WORLD_SCALE
        # Srodek grupy bywa juz zajety przez wezel dostawiony na odcinku - takiego
        # mastery pomijamy, zamiast pchac dwa wezly na jedno miejsce.
        if not index.clear(x, y):
            skipped += 1
            continue
        neighbours = sorted({slot_of[link] for link in entry['links'] if link in slot_of})
        if not neighbours:
            skipped += 1
            continue

        node = dict(id=next_id, x=round(x / 68, 6), y=round(y / 62, 6), pool='passive',
                    kind='mastery', visualKind='mastery', cost=COST['mastery'],
                    pobId=-(10 ** 6) - next_id,
                    requires=[], neighbors=list(neighbours), linkPoints={}, linkArc={},
                    mastery=entry)
        next_id += 1
        index.add(x, y)
        nodes.append(node)
        by_id[node['id']] = node
        for neighbour in neighbours:
            by_id[neighbour]['neighbors'].append(node['id'])
            # Mastery zawsze wisi na juz istniejacym wezle, wiec to on jest warunkiem.
            node['requires'].append(neighbour)
            node['linkPoints'][neighbour] = [
                (by_id[neighbour]['x'] * 68, by_id[neighbour]['y'] * 62), (x, y)]
    if skipped:
        print(f'mastery pominietych (zajete miejsce albo brak sasiada): {skipped}',
              file=sys.stderr)
    return next_id - MASTERY_ID_BASE


def apply_identity(nodes, by_id):
    """Nazwa, opis i bonusy kazdego wezla. Wezly stojace na pozycjach Path of Building
    biora swoja tozsamosc z fate-pob-identity.json; wezly dostawione na odcinkach
    dziedzicza temat najblizszego z nich."""
    identity = json.loads(IDENTITY.read_text())['nodes']
    helpers = runpy.run_path(str(ROOT / 'server/make-fate-identity.py'))
    describe, icon_for = helpers['describe'], helpers['icon_for']

    entries = {}
    for node in nodes:
        entry = identity.get(str(node['pobId']))
        if entry:
            entries[node['id']] = entry

    for node in nodes:
        # Mastery nie dziedziczy tematu po sasiedzie - ma wlasna liste efektow.
        if node['id'] in entries or node['id'] == 1000 or node.get('mastery'):
            continue
        # Najblizszy wezel z oryginalu, liczony po polaczeniach - nie po odleglosci
        # w pikselach, bo o przynaleznosci do galezi decyduje droga, nie sasiedztwo.
        queue, seen = deque([node['id']]), {node['id']}
        while queue:
            current = queue.popleft()
            if current in entries and current != node['id']:
                bonus = halved(entries[current]['bonus'])
                entries[node['id']] = dict(name=derived_name(bonus), kind='small',
                                           bonus=bonus, derived=True)
                break
            for neighbor in by_id[current]['neighbors']:
                if neighbor not in seen:
                    seen.add(neighbor)
                    queue.append(neighbor)
        else:
            raise ValueError(f'Wezel {node["id"]} nie ma zadnego sasiada z Path of Building')

    for node in nodes:
        if node['id'] == 1000:
            node.update(cost=0, kind='root', stats={}, special={}, mods={}, granted=True)
            node.pop('icon', None)
            continue
        if node.get('mastery'):
            mastery = node.pop('mastery')
            effects = mastery['effects']
            node.update(name=mastery['name'], stats={}, special={}, mods={},
                        icon=effects[0]['icon'], effects=effects,
                        info='Choose one of %d effects.' % len(effects))
            continue
        entry = entries[node['id']]
        bonus = entry['bonus']
        # Stary, jednoskladnikowy opis bonusu z make-fate.py nie opisuje juz niczego.
        node.pop('bonus', None)
        node.update(name=entry['name'], kind=entry['kind'], cost=COST[entry['kind']],
                    info=describe(bonus), icon=icon_for(bonus),
                    stats=bonus.get('stats', {}), special=bonus.get('special', {}),
                    mods=bonus.get('mods', {}))


def lua_table(values):
    parts = []
    for key in sorted(values):
        name = key if key.isidentifier() else f'["{key}"]'
        parts.append(f'{name} = {values[key]}')
    return '{' + ', '.join(parts) + '}'


def emit(nodes):
    lines = ['-- Generated by server/make-fate-pob.py; geometry from PoB Community 3_29.',
             '-- 3037 Fate IDs, 3366 undirected connections.',
             '-- Geometry: server/fate-pob-layout.json. Names and bonuses:',
             '-- server/fate-pob-identity.json (see server/make-fate-identity.py).',
             '-- Bonus fields: stats and special go through the Fate condition, mods',
             '-- through Player:setFateMods - see the header of data/lib/core/creed.lua.',
             'CREED.passives = {']
    for node in nodes:
        fields = [f'id = {node["id"]}', f'x = {node["x"]:.6f}', f'y = {node["y"]:.6f}',
                  f'name = "{node["name"]}"', f'cost = {node["cost"]}',
                  f'kind = "{node["kind"]}"', 'pool = "passive"']
        if 'sector' in node:
            fields.append(f'sector = {node["sector"]}')
        for key in ('requires', 'neighbors'):
            fields.append(key + ' = {' + ', '.join(map(str, node[key])) + '}')
        if node.get('granted'):
            fields.append('granted = true')
        if node.get('icon'):
            fields.append(f'icon = "{node["icon"]}"')
        fields.append(f'info = "{node["info"]}"')
        for key in ('stats', 'special', 'mods'):
            if node.get(key):
                fields.append(f'{key} = ' + lua_table(node[key]))
        if node.get('effects'):
            # Mastery: gracz kupuje wezel i wybiera jeden z efektow. Kolejnosc listy
            # jest numerem wyboru zapisywanym w storage, wiec **nie wolno jej mieszac**
            # po wypuszczeniu drzewka.
            entries = []
            for effect in node['effects']:
                parts = [f'name = "{effect["name"]}"', f'info = "{effect["info"]}"',
                         f'icon = "{effect["icon"]}"']
                for key in ('stats', 'special', 'mods'):
                    if effect['bonus'].get(key):
                        parts.append(f'{key} = ' + lua_table(effect['bonus'][key]))
                entries.append('{' + ', '.join(parts) + '}')
            fields.append('effects = {' + ', '.join(entries) + '}')
        lines.append('\t{' + ', '.join(fields) + '},')
    lines.append('}')
    return '\n'.join(lines) + '\n'


if __name__ == '__main__':
    print(emit(build()), end='')
