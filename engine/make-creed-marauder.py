# -*- coding: utf-8 -*-
"""Creed generator. Stable node ids, bonuses and costs are retained.
The passive nodes form a twelve-arm constellation; talent
branches are displayed separately by the client in the Spells window.
"""

# --- sciezki podklas ---
TRUNK_LEN = 21                   # pien; za nim jeszcze dwa ramiona i klucz
# Klaster siega 5 kratek w bok, zewnetrzny zaczyna sie za nim i siega 10.
#
# Sciezki to ta sama figura obrocona o 90 stopni, wiec sam brak kolizji pozycji nie
# wystarcza: przy |s| = a - 1 klastry sasiednich sciezek wchodza sobie w zeby i widac
# pokrzyzowane linie. Trzymamy wiec **|s| <= a - MARGIN**, czyli klaster o zasiegu 5
# zaczyna sie najwczesniej na 8. kratce, a o zasiegu 10 - na 13. Odstep poziomow musi
# byc co najmniej 4, bo klaster zajmuje trzy rzedy pnia i inaczej sasiednie sie stykaja.
BRANCH_MARGIN = 3
INNER_LEVELS = (8, 13, 17, 21)   # poziomy klastrow na pniu
OUTER_LEVELS = (13, 17, 21)      # ktore z nich maja jeszcze klaster dalej w bok
OUTER_BASE = 5                   # od ktorej kratki w bok zaczyna sie klaster zewnetrzny

# --- korona (gora) ---
# Trzy pietra, kazde to hub na srodkowej kolumnie, ramie w obie strony z zadartym
# koncem i iglice. Kolumna idzie srodkiem miedzy pietrami, wiec zadne pietro nie ma
# iglicy na x = 0. Nad ostatnim pietrem kolumna konczy sie kluczem - jak konce
# sciezek podklas. Odstep iglic musi byc 4: przy 3 ich korony stykaja sie w jeden
# rzad wezlow bez polaczen miedzy nimi i wyglada to jak blad.
# Kazde pietro ma iglice w gore I w dol, wiec pierwsze musi lezec na tyle wysoko,
# zeby te w dol zmiescily sie nad pasem sciezek w lewo i w prawo: ich klastry
# zewnetrzne siegaja 10 kratek w bok, czyli pas |y| <= 10 nalezy do nich.
CANOPY_TIERS = (
    {"y": -18, "arm": 16, "spires": (-16, -12, -8, -4, 4, 8, 12, 16)},
    {"y": -32, "arm": 12, "spires": (-12, -8, -4, 4, 8, 12)},
    {"y": -46, "arm": 8, "spires": (-8, -4, 4, 8)},
)
CANOPY_PEAK = 4                  # ile wezlow kolumny nad ostatnim pietrem

ROOT_ID = 1000
SPECIAL_TEXT = {
    "critChance": "critical hit chance",
    "critDamage": "critical hit damage",
    "lifeLeechChance": "life leech chance",
    "lifeLeechAmount": "life leech amount",
    "manaLeechChance": "mana leech chance",
    "manaLeechAmount": "mana leech amount",
}


class Builder(object):
    """Zbiera wezly i nadaje im kolejne id."""

    def __init__(self, start_id):
        self.nodes = []
        self.nid = start_id

    def add(self, x, y, name, cost, bonus, parent, kind="small"):
        # parent bywa lista - wezel-klucz wymaga dwoch naraz (silnik laczy je AND-em).
        if parent is None:
            requires = []
        elif isinstance(parent, (list, tuple)):
            requires = list(parent)
        else:
            requires = [parent]
        node = {"id": self.nid, "x": x, "y": y, "name": name, "cost": cost,
                "kind": kind, "bonus": bonus, "requires": requires}
        self.nodes.append(node)
        self.nid += 1
        return node["id"]


def cluster(build, pos, a, side, base, parent, stat, hub_name, notable, bonus):
    """Motyw z drzewka: dwa wezly dojscia, hub z ramionami i notable na koncu.
    Zwraca id notable - na nim wiesza sie klaster zewnetrzny."""
    def at(da, s):
        return pos(a + da, s * side)

    step = build.add(*at(0, base + 1), name=stat, cost=1,
                     bonus=("stat", stat, 1), parent=parent)
    step = build.add(*at(0, base + 2), name=stat, cost=1,
                     bonus=("stat", stat, 1), parent=step)
    hub = build.add(*at(0, base + 3), name=hub_name, cost=1,
                    bonus=("stat", stat, 2), parent=step)
    prongs = []
    for da in (-1, 1):
        arm = build.add(*at(da, base + 3), name=stat, cost=1,
                        bonus=("stat", stat, 1), parent=hub)
        prongs.append(build.add(*at(da, base + 4), name=stat, cost=1,
                                bonus=("stat", stat, 1), parent=arm))
    # Notable jest kluczem: zbiegaja sie w nim oba ramiona i trzeba miec obydwa.
    # Stoi o kratke dalej niz ramiona, zeby nie stykal sie z hubem bez polaczenia.
    return build.add(*at(0, base + 5), name=notable, cost=2, bonus=bonus,
                     parent=prongs, kind="notable")


def make_branch(cfg, start_id, gate_parent):
    """Sciezka podklasy: pien z klastrami po obu stronach."""
    dx, dy = cfg["dir"]
    sx, sy = cfg["side"]

    def pos(a, s):
        return dx * a + sx * s, dy * a + sy * s

    build = Builder(start_id)
    trunk, prev = {}, gate_parent
    for a in range(2, 2 + TRUNK_LEN):
        stat = cfg["trunk"][a % len(cfg["trunk"])]
        prev = build.add(*pos(a, 0), name=stat, cost=1,
                         bonus=("stat", stat, 1), parent=prev)
        trunk[a] = prev

    slot = 0
    for level in INNER_LEVELS:
        for side in (-1, 1):
            stat = cfg["wing"][slot % len(cfg["wing"])]
            inner = cluster(build, pos, level, side, 0, trunk[level], stat,
                            cfg["hubs"][slot], cfg["notables"][slot],
                            cfg["bonuses"][slot % len(cfg["bonuses"])])
            slot += 1
            if level in OUTER_LEVELS:
                stat = cfg["wing"][slot % len(cfg["wing"])]
                cluster(build, pos, level, side, OUTER_BASE, inner, stat,
                        cfg["hubs"][slot], cfg["notables"][slot],
                        cfg["bonuses"][slot % len(cfg["bonuses"])])
                slot += 1

    # Zakonczenie sciezki: pien rozdziela sie na dwa ramiona, a te zbiegaja sie
    # w klucz. Klucz wymaga OBU ramion naraz - to jedyne miejsce w drzewku, gdzie
    # wezel ma dwa wymagania.
    end = 1 + TRUNK_LEN
    stat = cfg["trunk"][0]
    prongs = [build.add(*pos(end + 1, side), name=stat, cost=1,
                        bonus=("stat", stat, 2), parent=trunk[end])
              for side in (-1, 1)]
    build.add(*pos(end + 2, 0), name=cfg["capstone"], cost=3,
              bonus=cfg["capstoneBonus"], parent=prongs, kind="notable")

    return build.nodes


def make_canopy(cfg, start_id, root_id):
    """Korona: srodkowa kolumna, na niej trzy pietra ramion z iglicami, na szczycie klucz."""
    build = Builder(start_id)
    counters = {"hub": 0, "notable": 0, "bonus": 0, "stat": 0}

    def next_from(pool, key):
        value = cfg[pool][counters[key] % len(cfg[pool])]
        counters[key] += 1
        return value

    def stat():
        return next_from("wing", "stat")

    def column(prev, frm, to):
        """Kolumna na x = 0, od frm (wylacznie) do to (wlacznie)."""
        for y in range(frm - 1, to - 1, -1):
            # Nazwa malego wezla jest nazwa statu, ktory daje - stad jedno wywolanie.
            name = stat()
            prev = build.add(0, y, name, 1, ("stat", name, 1), prev)
        return prev

    prev, y = root_id, 0
    for tier in CANOPY_TIERS:
        prev = column(prev, y, tier["y"] + 1)
        y = tier["y"]
        hub = build.add(0, y, next_from("hubs", "hub"), 1, ("stat", "Strength", 2), prev)

        # Ramie w obie strony
        shoulder = {0: hub}
        for side in (-1, 1):
            arm_prev = hub
            for k in range(1, tier["arm"] + 1):
                name = stat()
                arm_prev = build.add(side * k, y, name, 1, ("stat", name, 1), arm_prev)
                shoulder[side * k] = arm_prev

            # Koniec ramienia zadziera do gory - to on robi z ramienia korone,
            # a nie kolejna prosta kreske jak w sciezkach podklas.
            tip = shoulder[side * tier["arm"]]
            for step in (1, 2):
                name = stat()
                tip = build.add(side * (tier["arm"] + step), y - step, name, 1,
                                ("stat", name, 1), tip)
            build.add(side * (tier["arm"] + 3), y - 3, next_from("notables", "notable"),
                      2, next_from("bonuses", "bonus"), tip, kind="notable")

        # Iglice z koronami - w gore i w dol, zeby miejsce miedzy pietrami nie stalo puste.
        for way in (-1, 1):
            for x0 in tier["spires"]:
                spire = shoulder[x0]
                for step in (1, 2):
                    name = stat()
                    spire = build.add(x0, y + way * step, name, 1,
                                      ("stat", name, 1), spire)
                top = build.add(x0, y + way * 3, next_from("hubs", "hub"), 1,
                                ("stat", "Vitality", 2), spire)
                arms = []
                for side in (-1, 1):
                    name = stat()
                    arm = build.add(x0 + side, y + way * 3, name, 1,
                                    ("stat", name, 1), top)
                    name = stat()
                    arms.append(build.add(x0 + side, y + way * 4, name, 1,
                                          ("stat", name, 1), arm))
                # Koniec iglicy jest kluczem tak samo, jak konce sciezek: wymaga obu ramion.
                build.add(x0, y + way * 5, next_from("notables", "notable"), 2,
                          next_from("bonuses", "bonus"), arms, kind="notable")

        prev = hub

    # Szczyt: kolumna nad ostatnim pietrem, dwa ramiona i klucz wymagajacy obu naraz -
    # tak samo konczy sie kazda sciezka podklasy.
    top_y = CANOPY_TIERS[-1]["y"] - CANOPY_PEAK
    prev = column(prev, CANOPY_TIERS[-1]["y"], top_y)
    prongs = [build.add(side, top_y - 1, "Strength", 1, ("stat", "Strength", 2), prev)
              for side in (-1, 1)]
    build.add(0, top_y - 2, cfg["capstone"], 3, cfg["capstoneBonus"], prongs,
              kind="notable")

    return build.nodes


def constellation(nodes):
    """Twelve independent spokes with paired, gently curving offshoots.

    IDs, bonuses and costs survive the redesign; prerequisites follow the new
    paths. Already purchased nodes remain owned, with no point migration.
    """
    import math
    slots = []
    for branch in range(12):
        angle = branch * 30
        scale = 1 + 0.045 * math.sin(branch * 1.7)
        trunk = []
        for i in range(16):
            radius = (2.2 + i * 1.05) * scale
            theta = angle + 8 * math.sin(i * 0.32)
            trunk.append(len(slots))
            slots.append([radius, theta, trunk[-2] if i else None, i == 15])
        radius, theta = slots[trunk[9]][:2]
        for side in (-1, 1):
            previous = trunk[9]
            length = 9 if branch == 11 and side == 1 else 10
            for step in range(1, length + 1):
                slots.append([radius + step * 0.85 * scale,
                              angle + 8 * math.sin((9 + step * 0.85 / 1.05) * 0.32)
                              + side * (3.0 + step * 0.75 + 0.6 * math.sin(step / 3)),
                              previous, step == length])
                previous = len(slots) - 1
    assert len(slots) == len(nodes)
    # Place major rewards at branch ends, while keeping all existing identities.
    notable = [n for n in nodes if n['kind'] == 'notable']
    ordinary = [n for n in nodes if n['kind'] != 'notable']
    assigned = [None] * len(slots)
    for i, slot in enumerate(slots):
        if slot[3]:
            assigned[i] = notable.pop(0)
    for i in range(9, len(slots), 36):
        if notable:
            assigned[i] = notable.pop(0)
    remaining = iter(ordinary + notable)
    for i in range(len(slots)):
        if assigned[i] is None:
            assigned[i] = next(remaining)
    for node, (radius, angle, parent, _) in zip(assigned, slots):
        node['x'] = round(radius * math.cos(math.radians(angle)), 4)
        node['y'] = round(radius * math.sin(math.radians(angle)) * 68 / 62, 4)
        node['requires'] = [ROOT_ID if parent is None else assigned[parent]['id']]
    return nodes


def expand_constellation(nodes):
    """Triple each passive edge, with two new paid nodes and stable old IDs.

    New IDs 3000..3861 map to the original child ID, so generation order cannot
    change persisted ownership. Original node bonuses/costs remain unchanged.
    """
    positions = {ROOT_ID: (0, 0)}
    positions.update({n['id']: (n['x'], n['y']) for n in nodes})
    added = []
    stats = ('Strength', 'Vitality', 'Attack Speed')
    for node in nodes:
        assert len(node['requires']) == 1
        parent = node['requires'][0]
        px, py = positions[parent]
        x, y = positions[node['id']]
        first_id = 3000 + 2 * (node['id'] - CANOPY_ID)
        for step in (1, 2):
            nid = first_id + step - 1
            stat = stats[(nid - 3000) % len(stats)]
            added.append({
                'id': nid, 'x': round(3 * px + (x - px) * step, 4),
                'y': round(3 * py + (y - py) * step, 4),
                'name': stat, 'kind': 'small', 'cost': 1,
                'bonus': ('stat', stat, 1), 'requires': [parent],
            })
            parent = nid
        node['x'], node['y'] = round(x * 3, 4), round(y * 3, 4)
        node['requires'] = [parent]
    return nodes + added


PATHS = {
    "up": {
        "capstone": "Titan's Wrath",
        "capstoneBonus": ("stat", "Strength", 6),
        "trunk": ["Strength", "Vitality", "Attack Speed"],
        "wing": ["Strength", "Vitality", "Attack Speed", "Strength", "Vitality"],
        "hubs": ["Brute Force", "Thick Hide", "Iron Grip", "Battle Rhythm", "Raw Power",
                 "Hardened Bones", "Feral Instinct", "Heavy Blows", "War Hardened",
                 "Blood in the Mouth", "Broad Back", "Callused", "Deep Breath",
                 "Bull Neck", "Stone Fists", "Wide Stance", "Old Wounds", "Hot Iron",
                 "Long Fuse", "Dead Weight", "Rough Hands"],
        "notables": ["Stone Hide", "Bone Breaker", "Iron Skin", "Blood Rage",
                     "Unbreakable", "Savage Might", "Warlust", "Last Stand",
                     "Heart of the Mountain", "Mountain's Root", "Bloodhunger", "Ruin",
                     "Bear's Endurance", "Skullcracker", "Warcarved", "Iron Reserves",
                     "Grim Resolve", "Bloodied but Unbowed", "Storm of Blows",
                     "Hardened by War", "Giant's Blood", "Boneyard", "Wrath Unbound",
                     "Peak of Rage"],
        "bonuses": [("stat", "Strength", 3), ("stat", "Vitality", 3),
                    ("special", "critDamage", 5), ("stat", "Attack Speed", 3),
                    ("special", "critChance", 2)],
    },
    "left": {
        "capstone": "Immovable Object",
        "capstoneBonus": ("stat", "Vitality", 6),
        "dir": (-1, 0), "side": (0, 1),
        "trunk": ["Vitality", "Vitality", "Strength"],
        "wing": ["Vitality", "Strength", "Vitality", "Vitality", "Strength"],
        "hubs": ["Braced", "Weighted Plates", "Set Stance", "Deep Roots", "Shield of Flesh",
                 "Slab of Muscle", "Stubborn", "Anchored", "Hardened Core", "Weathered",
                 "Dug In", "Ironbound", "Scarred Plate", "Sheer Bulk"],
        "notables": ["Bulwark", "Immovable", "Iron Bastion", "Living Fortress",
                     "Bloodthirst", "Undying", "Granite Skin", "Aegis", "Colossus",
                     "Unstoppable", "Siege Anchor", "Wall of Meat", "Everstanding",
                     "Mountain's Weight"],
        "bonuses": [("stat", "Vitality", 3), ("stat", "Strength", 3),
                    ("special", "lifeLeechChance", 2), ("stat", "Vitality", 3),
                    ("special", "lifeLeechAmount", 3)],
    },
    "right": {
        "capstone": "Blood for Blood",
        "capstoneBonus": ("special", "critDamage", 10),
        "dir": (1, 0), "side": (0, 1),
        "trunk": ["Strength", "Strength", "Attack Speed"],
        "wing": ["Strength", "Attack Speed", "Strength", "Strength", "Attack Speed"],
        "hubs": ["Quick Temper", "Loose Grip", "Red Vision", "Hot Blood", "Wild Swings",
                 "No Guard", "Snapping Point", "Rush of Blood", "Sharp Instinct",
                 "Adrenaline", "Blood Frenzy", "Reckless", "Hair Trigger", "Boiling Point"],
        "notables": ["Killing Edge", "Frenzy", "Bloodlust", "Reckless Assault", "Butchery",
                     "Ravage", "Crimson Fury", "Headhunter", "Cull the Weak", "Endless Rage",
                     "Red Harvest", "Massacre", "Bloodsoaked", "Berserk Heart"],
        "bonuses": [("special", "critChance", 2), ("stat", "Attack Speed", 3),
                    ("stat", "Strength", 3), ("special", "critDamage", 5),
                    ("stat", "Strength", 3)],
    },
    "down": {
        "capstone": "Warchief",
        "capstoneBonus": ("stat", "Attack Speed", 6),
        "dir": (0, 1), "side": (1, 0),
        "trunk": ["Strength", "Vitality", "Attack Speed"],
        "wing": ["Vitality", "Strength", "Attack Speed", "Vitality", "Strength"],
        "hubs": ["Painted Skin", "Old Scars", "Drums of War", "Bone Charms", "Elder's Word",
                 "Spirit Talk", "Fire Keeper", "Hunt Leader", "Rite Scars", "Totem Bearer",
                 "War Paint", "Ash Marks", "Ancestor's Eye", "Camp Fire"],
        "notables": ["War Cry", "Warpath", "Rite of Blood", "Ancestral Call",
                     "Chief's Mandate", "Bloodline", "Tribal Fury", "Firewalker",
                     "Ancestral Bond", "King of the Tribe", "Blood Rite", "Smoke Signal",
                     "Elder's Blessing", "Pyre Lord"],
        "bonuses": [("stat", "Strength", 3), ("stat", "Vitality", 3),
                    ("stat", "Attack Speed", 3), ("special", "manaLeechChance", 2),
                    ("special", "critChance", 2)],
    },
}

# kierunek, id bramy, nazwa podklasy, id wokacji podklasy, poczatek id sciezki
GATES = [
    ("left", 1800, "Juggernaut", 10),
    ("right", 2100, "Berserker", 11),
    ("down", 2400, "Chieftain", 12),
]
CANOPY_ID = 1100


def build():
    nodes = [{
        "id": ROOT_ID, "x": 0, "y": 0, "name": "Marauder", "cost": 0, "kind": "root",
        "bonus": None, "requires": [], "granted": True,
        "info": "The heart of the tree. You have it from the start.",
    }]

    canopy = constellation(make_canopy(PATHS["up"], CANOPY_ID, ROOT_ID))
    # Pierwszych 50 wezlow korony pokazuje wygenerowany zestaw ikon passive.
    for index, node in enumerate(canopy[:50], 1):
        node["icon"] = "passive_%02d" % index
    nodes += expand_constellation(canopy)

    for direction, base, name, subclass in GATES:
        cfg = PATHS[direction]
        dx, dy = cfg["dir"]
        nodes.append({
            "id": base, "x": dx, "y": dy, "name": name, "cost": 1, "kind": "gate",
            "bonus": None, "requires": [ROOT_ID], "subclass": subclass, "pool": "talent",
            "info": "You take the path of the %s. A subclass is chosen only once." % name,
        })
        # Cala galaz podklasy chodzi na puli "talent"; korona zostaje na "passive"
        # (domyslnej), wiec tam pola nie wypisujemy.
        branch = make_branch(cfg, base + 1, base)
        for node in branch:
            node["pool"] = "talent"
        nodes += branch

    return nodes


def info_for(bonus):
    kind, name, value = bonus
    if kind == "stat":
        return "+%d %s." % (value, name)
    return "+%d%% %s." % (value, SPECIAL_TEXT[name])


def lua_bonus(bonus):
    kind, name, value = bonus
    key = '["%s"]' % name if " " in name else name
    if kind == "stat":
        return "stats = {%s = %d}" % (key, value)
    return "special = {%s = %d}" % (key, value)


def emit(nodes):
    out = ["""-- Drzewko Creed Maraudera (wokacja 1). Plik wygenerowany przez
-- server/make-creed-marauder.py - tam siedzi uklad i tam sie go zmienia.
-- Opis pol wezla: naglowek data/lib/core/creed.lua.
--
-- Korzen "Marauder" stoi na (0,0), nic nie kosztuje i gracz ma go od razu (granted).
-- Pasywy tworza konstelacje w oknie Creed. Galezie podklas sa w oknie Spells.
-- Id, koszty i bonusy zachowane. Wymagania prowadza wzdluz 12 nowych ramion.
--
-- Numeracja (id siedzi w storage gracza, nodeStorageBase + id):
--   1000        korzen
--   1100..1530  dotychczasowe pasywy
--   3000..3861  nowe pasywy wydluzajace kazda sciezke 3x
--   1800        wybor Juggernauta, 1801.. jego sciezka (lewo)
--   2100        wybor Berserkera,  2101.. jego sciezka (prawo)
--   2400        wybor Chieftaina,  2401.. jego sciezka (dol)
-- Numeracja sprzed 08.09.2026 (101..132 i 1100..1700 w starym podziale) jest martwa.
--
-- Dwie pule punktow: korona chodzi na "passive" (domyslnej, bez pola w wezle),
-- a galezie podklas na "talent" - patrz CREED.pools w creed.lua. Klient rysuje
-- wezly puli talent jako kwadraty, a passive jako kola.
--
-- Bonusy sa na razie zaslepkami - liczy sie uklad, wartosci przyjda pozniej.

CREED.trees[1] = {"""]

    def flush(header, group):
        out.append("\t-- %s" % header)
        for node in group:
            parts = ["id = %d" % node["id"], "x = %g" % node["x"], "y = %g" % node["y"],
                     'name = "%s"' % node["name"], "cost = %d" % node["cost"],
                     'kind = "%s"' % node["kind"]]
            if node["requires"]:
                parts.append("requires = {%s}" % ", ".join(str(r) for r in node["requires"]))
            if node.get("subclass"):
                parts.append("subclass = %d" % node["subclass"])
            if node.get("granted"):
                parts.append("granted = true")
            if node.get("pool"):
                parts.append('pool = "%s"' % node["pool"])
            if node.get("icon"):
                parts.append('icon = "%s"' % node["icon"])
            tail = ['info = "%s"' % (node.get("info") or info_for(node["bonus"]))]
            if node["bonus"]:
                tail.append(lua_bonus(node["bonus"]))
            out.append("\t{%s,\n\t %s}," % (", ".join(parts), ", ".join(tail)))
        out.append("")

    groups = [("Korzen - srodek drzewka, przyznany od startu", ROOT_ID, ROOT_ID),
              ("Konstelacja pasywna (Creed)", CANOPY_ID, 1799),
              ("Dodatkowe pasywy: sciezki 3x", 3000, 3861)]
    for direction, base, name, _ in GATES:
        side = {"left": "w lewo", "right": "w prawo", "down": "w dol"}[direction]
        groups.append(("Wybor podklasy: %s i jego sciezka (%s)" % (name, side),
                       base, base + 299))
    for header, lo, hi in groups:
        flush(header, [n for n in nodes if lo <= n["id"] <= hi])

    out.append("}")
    return "\n".join(out) + "\n"


if __name__ == "__main__":
    import sys, collections

    nodes = build()

    seen_pos, seen_id = collections.defaultdict(list), collections.defaultdict(list)
    for n in nodes:
        seen_pos[(n.get("pool", "passive"), n["x"], n["y"])].append(n["id"])
        seen_id[n["id"]].append(n["name"])
    dup_pos = {k: v for k, v in seen_pos.items() if len(v) > 1}
    dup_id = {k: v for k, v in seen_id.items() if len(v) > 1}
    ids = set(seen_id)
    bad_req = [(n["id"], r) for n in nodes for r in n["requires"] if r not in ids]

    print("wezlow: %d" % len(nodes), file=sys.stderr)
    print("kolizje pozycji: %s" % (dup_pos or "brak"), file=sys.stderr)
    print("duplikaty id: %s" % (dup_id or "brak"), file=sys.stderr)
    print("wiszace requires: %s" % (bad_req or "brak"), file=sys.stderr)
    # Odstep miedzy galeziami. Brak kolizji pozycji nie wystarcza - dwie sasiednie
    # sciezki moga sie przepleść bez nachodzenia na siebie ani jednym wezlem.
    branches = {}
    for n in nodes:
        if n.get("pool") != "talent":
            continue
        key = next(g[2] for g in reversed(GATES) if g[1] <= n["id"])
        branches.setdefault(key, []).append(n)
    worst = None
    names = sorted(branches)
    for i, a in enumerate(names):
        for b in names[i + 1:]:
            for p in branches[a]:
                # Przy samym korzeniu wszystkie cztery galezie sie schodza - to nie
                # jest przeplot, tylko srodek drzewka.
                if max(abs(p["x"]), abs(p["y"])) <= 3:
                    continue
                for q in branches[b]:
                    if max(abs(q["x"]), abs(q["y"])) <= 3:
                        continue
                    d = max(abs(p["x"] - q["x"]), abs(p["y"] - q["y"]))
                    if worst is None or d < worst[0]:
                        worst = (d, a, b, (p["x"], p["y"]), (q["x"], q["y"]))
    print("najmniejszy odstep miedzy galeziami: %d kratki %s" % (
        worst[0], "(%s %s <-> %s %s)" % (worst[1], worst[3], worst[2], worst[4])),
        file=sys.stderr)
    if worst[0] < BRANCH_MARGIN:
        print("UWAGA: galezie sie przeplataja!", file=sys.stderr)

    print("zakres x: %d..%d  y: %d..%d" % (
        min(n["x"] for n in nodes), max(n["x"] for n in nodes),
        min(n["y"] for n in nodes), max(n["y"] for n in nodes)), file=sys.stderr)
    for header, lo, hi in [("gora", CANOPY_ID, 1799)] + \
            [(g[2], g[1], g[1] + 299) for g in GATES]:
        print("%s: %d wezlow" % (header, sum(1 for n in nodes if lo <= n["id"] <= hi)),
              file=sys.stderr)

    sys.stdout.write(emit(nodes))
