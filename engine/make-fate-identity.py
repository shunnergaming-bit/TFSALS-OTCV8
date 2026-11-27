"""Przeloz wezly drzewka Path of Exile na nazwy i bonusy dzialajace u nas.

Wejsciem jest tree.lua z Path of Building Community (3_29) - ten sam plik, z ktorego
wzieta jest geometria (patrz notes/fate-pob-geometry.md). Wyjsciem server/fate-pob-identity.json:
dla kazdego wezla nazwa, rola i **nasze** bonusy. Statystyki Path of Exile nie trafiaja
do gry - kazda linia jest tlumaczona na mechanike, ktora silnik naprawde liczy, albo
zapisywana jako nieprzetlumaczona.

Uruchamianie z katalogu repozytorium:
    python3 server/make-fate-identity.py [sciezka/do/tree.lua] > server/fate-pob-identity.json

Plik tree.lua wyjmuje sie z archiwum PathOfBuilding-dev.zip:
    unzip -j PathOfBuilding-dev.zip 'PathOfBuilding-dev/src/TreeData/3_29/tree.lua' -d <katalog>
"""
import hashlib
import json
import re
import subprocess
import sys
from collections import Counter, defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_TREE = Path('/tmp/lotus-pob-reference/src/TreeData/3_29/tree.lua')
LAYOUT = ROOT / 'server/fate-pob-layout.json'

# ----------------------------------------------------------------------------
# Skala wartosci
# ----------------------------------------------------------------------------
# Liczby z Path of Exile sa napisane pod ~123 punkty na postac. Nasze drzewko ma 3036
# platnych wezlow, wiec docelowa skala bedzie inna - ale dopoki nie wiadomo, ile punktow
# dostanie postac, najuczciwszym punktem startu sa liczby oryginalu. Kazda rodzina
# bonusow ma tu wlasny mnoznik; strojenie balansu to zmiana tych liczb i ponowny przebieg.
SCALE = {
    'attribute': 1.0,       # +N do statu
    'lifeIncrease': 1.0,    # % maksymalnego zycia
    'manaIncrease': 1.0,
    'energyShield': 1.0,
    'armour': 1.0,
    'physicalIncrease': 1.0,
    'spellIncrease': 1.0,
    # Kazdy punkt attack speed to -10 ms interwalu (config.lua), a sufit wypada przy
    # 100 punktach. Procenty z PoE trzeba wiec przycinac mocniej niz reszte.
    'attackSpeed': 0.34,
    # Crit w PoE jest mnoznikiem bazy ~5%, u nas to wprost szansa w procentach.
    'critChance': 0.15,
    'critDamage': 1.0,
    'resistance': 1.0,
    'moveSpeed': 1.0,
    'leech': 0.5,
    # "Regenerate 1% of Life per second" -> tyle punktow zycia na sekunde. Do zmiany
    # razem ze skala zycia postaci.
    'lifeRegenPerPercent': 6.0,
    'manaRegen': 0.08,      # % increased Mana Regeneration Rate -> many na sekunde
    # Celnosc i unik dzialaja teraz wprost, wiec liczby zostaja z oryginalu.
    'accuracy': 1.0,
    'evasion': 1.0,
    # Blok zeruje caly cios, wiec procenty z PoE (6-8% na wezel) sa u nas juz mocne.
    'block': 0.5,
    # Czas rzucania dzielimy tak jak PoE mnozy - liczby zostaja te same.
    'castSpeed': 1.0,
    # Konwersja przenosi obrazenia, nie dodaje ich, wiec liczby zostaja z oryginalu.
    'conversion': 1.0,
}

# Slowa, po ktorych poznajemy, czy "increased Damage" dotyczy broni czy czarow.
PHYSICAL_WORDS = ('Physical', 'Melee', 'Attack', 'Weapon', 'Axe', 'Sword', 'Mace',
                  'Sceptre', 'Staff', 'Staves', 'Dagger', 'Claw', 'Bow', 'Wand',
                  'Two Handed', 'One Handed', 'Dual Wielding', 'Shield', 'Impale',
                  'Bleeding', 'Retaliation', 'Projectile')
SPELL_WORDS = ('Spell', 'Fire', 'Cold', 'Lightning', 'Elemental', 'Chaos', 'Burning',
               'Ignite', 'Poison', 'Minion', 'Totem', 'Trap', 'Mine', 'Aura', 'Curse',
               'Brand', 'Area', 'Damage over Time', 'Golem', 'Herald')

NUMBER = r'([+-]?\d+(?:\.\d+)?)'


def add(bonus, group, key, value):
    """Dorzuca wartosc do jednej z trzech grup bonusow wezla."""
    if value == 0:
        return
    target = bonus.setdefault(group, {})
    target[key] = target.get(key, 0) + value


def scaled(value, knob, minimum=1):
    """Przelicza liczbe z PoE na nasza skale. Zaokragla od zera, zeby maly bonus
    nie zniknal do zera - w drzewku wezel bez efektu wyglada jak blad."""
    out = float(value) * SCALE[knob]
    if out == 0:
        return 0
    rounded = int(out + (0.5 if out > 0 else -0.5))
    if rounded == 0:
        rounded = minimum if out > 0 else -minimum
    return rounded


# ----------------------------------------------------------------------------
# Reguly tlumaczenia
# ----------------------------------------------------------------------------
# Kazda regula to (wyrazenie, funkcja). Pierwsza pasujaca wygrywa, wiec kolejnosc ma
# znaczenie: najpierw rzeczy konkretne, na koncu rodziny rozpoznawane po slowie kluczowym.
RULES = []


def rule(pattern):
    def wrap(fn):
        RULES.append((re.compile(pattern, re.IGNORECASE), fn))
        return fn
    return wrap


ATTRIBUTES = {'strength': 'Strength', 'dexterity': 'Dexterity', 'intelligence': 'Intelligence'}


@rule(rf'^\+{NUMBER} to (Strength|Dexterity|Intelligence)(?: and (Strength|Dexterity|Intelligence))?$')
def _attributes(bonus, m):
    for name in (m.group(2), m.group(3)):
        if name:
            add(bonus, 'stats', ATTRIBUTES[name.lower()], scaled(m.group(1), 'attribute'))


@rule(rf'^\+{NUMBER} to all Attributes$')
def _all_attributes(bonus, m):
    for name in ATTRIBUTES.values():
        add(bonus, 'stats', name, scaled(m.group(1), 'attribute'))


@rule(rf'^{NUMBER}% increased maximum Life$')
def _life_increase(bonus, m):
    add(bonus, 'mods', 'lifeIncrease', scaled(m.group(1), 'lifeIncrease'))


@rule(rf'^\+{NUMBER} to maximum Life$')
def _life_flat(bonus, m):
    # Vitality to nasz stat zycia: jeden punkt = SKILL_POINTS.bonusPerPoint hp.
    add(bonus, 'stats', 'Vitality', max(1, int(float(m.group(1)) / 5)))


@rule(rf'^{NUMBER}% increased maximum Mana$')
def _mana_increase(bonus, m):
    add(bonus, 'mods', 'manaIncrease', scaled(m.group(1), 'manaIncrease'))


@rule(rf'^\+{NUMBER} to maximum Mana$')
def _mana_flat(bonus, m):
    add(bonus, 'mods', 'manaIncrease', max(1, int(float(m.group(1)) / 10)))


@rule(rf'^{NUMBER}% increased maximum Energy Shield$')
def _es_increase(bonus, m):
    add(bonus, 'mods', 'energyShieldIncrease', scaled(m.group(1), 'energyShield'))


@rule(rf'^\+{NUMBER} to maximum Energy Shield$')
def _es_flat(bonus, m):
    add(bonus, 'mods', 'energyShield', scaled(m.group(1), 'energyShield'))


@rule(r'Energy Shield Recharge Rate$')
def _es_recharge(bonus, m):
    value = re.search(NUMBER, m.string)
    add(bonus, 'mods', 'energyShieldRecharge', scaled(value.group(1), 'energyShield'))


@rule(rf'^{NUMBER}% increased (Armour|Evasion Rating)(?: and (Armour|Evasion Rating))?$')
def _armour_increase(bonus, m):
    # "Armour and Evasion" w PoE daje pelny procent obu statystykom, nie po polowie.
    for name in (m.group(2), m.group(3)):
        if name:
            key = 'armourIncrease' if name.lower().startswith('armour') else 'evasionIncrease'
            add(bonus, 'mods', key, scaled(m.group(1), 'armour'))


@rule(rf'^\+{NUMBER} to (Armour|Evasion Rating)$')
def _armour_flat(bonus, m):
    key = 'armour' if m.group(2).lower().startswith('armour') else 'evasion'
    add(bonus, 'mods', key, scaled(m.group(1), 'armour'))


@rule(rf'^\+{NUMBER}% to all Elemental Resistances$')
def _all_res(bonus, m):
    for key in ('fireRes', 'coldRes', 'lightningRes'):
        add(bonus, 'mods', key, scaled(m.group(1), 'resistance'))


@rule(rf'^\+{NUMBER}% to (Fire|Cold|Lightning|Chaos) Resistance$')
def _one_res(bonus, m):
    key = {'fire': 'fireRes', 'cold': 'coldRes',
           'lightning': 'lightningRes', 'chaos': 'chaosRes'}[m.group(2).lower()]
    add(bonus, 'mods', key, scaled(m.group(1), 'resistance'))


@rule(rf'^{NUMBER}% (?:additional )?Physical Damage Reduction')
def _phys_reduction(bonus, m):
    add(bonus, 'mods', 'physicalRes', scaled(m.group(1), 'resistance'))


@rule(rf'^{NUMBER}% increased Movement Speed$')
def _movement(bonus, m):
    add(bonus, 'mods', 'moveSpeed', scaled(m.group(1), 'moveSpeed'))


@rule(r'Regenerate .* Life per second')
def _life_regen(bonus, m):
    value = float(re.search(NUMBER, m.string).group(1))
    add(bonus, 'mods', 'lifeRegen', max(1, int(value * SCALE['lifeRegenPerPercent'] + 0.5)))


@rule(r'increased Life Regeneration Rate')
def _life_regen_rate(bonus, m):
    add(bonus, 'mods', 'lifeRegen', scaled(re.search(NUMBER, m.string).group(1), 'manaRegen'))


@rule(r'Mana Regeneration Rate')
def _mana_regen(bonus, m):
    add(bonus, 'mods', 'manaRegen', scaled(re.search(NUMBER, m.string).group(1), 'manaRegen'))


@rule(r'Leeched as Life|Life Leech|Leech .* as Life')
def _life_leech(bonus, m):
    value = scaled(re.search(NUMBER, m.string).group(1), 'leech')
    add(bonus, 'special', 'lifeLeechChance', value)
    add(bonus, 'special', 'lifeLeechAmount', value)


@rule(r'Leeched as Mana|Mana Leech|Leech .* as Mana')
def _mana_leech(bonus, m):
    value = scaled(re.search(NUMBER, m.string).group(1), 'leech')
    add(bonus, 'special', 'manaLeechChance', value)
    add(bonus, 'special', 'manaLeechAmount', value)


@rule(r'Critical Strike Multiplier|Damage over Time Multiplier')
def _crit_multi(bonus, m):
    add(bonus, 'special', 'critDamage', scaled(re.search(NUMBER, m.string).group(1), 'critDamage'))


@rule(r'Critical Strike Chance')
def _crit_chance(bonus, m):
    add(bonus, 'special', 'critChance', scaled(re.search(NUMBER, m.string).group(1), 'critChance'))


@rule(r'(?:Attack and Cast|Attack) Speed')
def _attack_speed(bonus, m):
    number = re.search(NUMBER, m.string)
    if not number:
        return
    if re.search(r'Minions|Totems|Traps|Mines', m.string, re.IGNORECASE):
        # Nie twoja bron, tylko przywolany pomocnik - idzie w sile czarow.
        add(bonus, 'mods', 'spellIncrease', scaled(number.group(1), 'spellIncrease'))
        return
    add(bonus, 'stats', 'Attack Speed', scaled(number.group(1), 'attackSpeed'))


@rule(r'Cast Speed')
def _cast_speed(bonus, m):
    # Mamy wlasny system czasu rzucania (CASTING), wiec to dziala wprost.
    number = re.search(NUMBER, m.string)
    if number:
        add(bonus, 'mods', 'castSpeed', scaled(number.group(1), 'castSpeed'))


@rule(r'Accuracy Rating|to Accuracy')
def _accuracy(bonus, m):
    number = re.search(NUMBER, m.string)
    if not number:
        return
    key = 'accuracyIncrease' if 'increased' in m.string.lower() else 'accuracy'
    add(bonus, 'mods', key, scaled(number.group(1), 'accuracy'))


@rule(r'Chance to Block')
def _block(bonus, m):
    number = re.search(NUMBER, m.string)
    if number:
        add(bonus, 'mods', 'blockChance', scaled(number.group(1), 'block'))


@rule(r'Chance to Suppress|chance to Evade|chance to Dodge')
def _dodge(bonus, m):
    # Szansa na unik z PoE jest u nas ratingiem uniku, bo tylko on wchodzi we wzor.
    number = re.search(NUMBER, m.string)
    if number:
        add(bonus, 'mods', 'evasionIncrease', scaled(number.group(1), 'evasion'))


@rule(r'Avoid being Stunned|Stun and Block Recovery|Block Recovery|Stun Threshold|Stun Duration')
def _stun(bonus, m):
    # Ogluszenia nie mamy - zostaje najblizsza rzecz, czyli armor.
    number = re.search(NUMBER, m.string)
    if number:
        add(bonus, 'mods', 'armourIncrease', scaled(number.group(1), 'block'))


@rule(r'Minions|Totems|Golems|Zombies|Skeletons|Spectres')
def _minions(bonus, m):
    # Przywolancow u nas nie ma jako osobnej mechaniki - caly ten kierunek drzewka
    # jest "magiczny", wiec bonus idzie w sile czarow.
    number = re.search(NUMBER, m.string)
    if number:
        add(bonus, 'mods', 'spellIncrease', scaled(number.group(1), 'spellIncrease'))


@rule(r'increased Area of Effect|Skill Effect Duration|effect of .*Auras|Aura Effect|Curse Effect|Effect of your Curses|increased Effect of|Skill Duration')
def _spell_utility(bonus, m):
    number = re.search(NUMBER, m.string)
    if number:
        add(bonus, 'mods', 'spellIncrease', scaled(number.group(1), 'spellIncrease'))


@rule(r'chance to (?:cause Bleeding|Impale|Maim|Blind|Knock)|Impale Effect|chance to Poison|chance to Ignite|chance to Freeze|chance to Shock|chance to Chill')
def _hit_riders(bonus, m):
    # Dodatkowych efektow trafienia nie liczymy - zostaje sila samego ciosu.
    number = re.search(NUMBER, m.string)
    if number:
        add(bonus, 'mods', 'physicalIncrease', scaled(number.group(1), 'physicalIncrease'))


@rule(r'Gain # Life per|Life per Enemy|Recouped as Life|Life Recovery|Life gained')
def _life_on_hit(bonus, m):
    number = re.search(NUMBER, m.string)
    if number:
        add(bonus, 'mods', 'lifeRegen', max(1, abs(scaled(number.group(1), 'manaRegen'))))


@rule(r'Defences|increased Defence')
def _defences(bonus, m):
    number = re.search(NUMBER, m.string)
    if number:
        add(bonus, 'mods', 'armourIncrease', scaled(number.group(1), 'armour'))


@rule(r'Cost Efficiency|Mana Cost|Mana Reservation')
def _mana_cost(bonus, m):
    number = re.search(NUMBER, m.string)
    if number:
        add(bonus, 'mods', 'manaIncrease', scaled(number.group(1), 'manaRegen'))


ELEMENT_MODS = {'fire': 'fireIncrease', 'cold': 'coldIncrease', 'lightning': 'lightningIncrease',
                'chaos': 'deathIncrease'}


@rule(rf'^{NUMBER}% of Physical Damage Converted to (Fire|Cold|Lightning|Chaos) Damage')
def _conversion(bonus, m):
    key = {'fire': 'physToFire', 'cold': 'physToCold',
           'lightning': 'physToLightning', 'chaos': 'physToDeath'}[m.group(2).lower()]
    add(bonus, 'mods', key, scaled(m.group(1), 'conversion'))


@rule(r'increased (?:Fire|Cold|Lightning|Chaos|Burning|Elemental) Damage')
def _element_damage(bonus, m):
    """Procenty obrazen zywiolem. Dzialaja na czary tego zywiolu i na bron, ktora nim
    bije - sama albo przez konwersje. Bron bez jednego i drugiego nic z nich nie ma."""
    number = re.search(NUMBER, m.string)
    if not number:
        return
    value = scaled(number.group(1), 'spellIncrease')
    if re.search(r'Elemental', m.string, re.IGNORECASE):
        # "increased Elemental Damage" w PoE dotyczy kazdego z trzech zywiolow osobno.
        for key in ('fireIncrease', 'coldIncrease', 'lightningIncrease'):
            add(bonus, 'mods', key, value)
        return
    if re.search(r'Burning', m.string, re.IGNORECASE):
        add(bonus, 'mods', 'fireIncrease', value)
        return
    element = re.search(r'(Fire|Cold|Lightning|Chaos)', m.string, re.IGNORECASE).group(1).lower()
    add(bonus, 'mods', ELEMENT_MODS[element], value)


@rule(r'Damage')
def _damage(bonus, m):
    """Rodzina "increased Damage" - najliczniejsza w drzewku. O tym, czy bonus idzie
    w bron czy w czary, decyduje slowo kluczowe w linii."""
    number = re.search(NUMBER, m.string)
    if not number:
        return
    text = m.string
    if re.search(r'taken|Recouped|Reflect|Enemies deal', text, re.IGNORECASE):
        return
    physical = any(word in text for word in PHYSICAL_WORDS)
    spell = any(word in text for word in SPELL_WORDS)
    if physical and not spell:
        add(bonus, 'mods', 'physicalIncrease', scaled(number.group(1), 'physicalIncrease'))
    elif spell and not physical:
        add(bonus, 'mods', 'spellIncrease', scaled(number.group(1), 'spellIncrease'))
    else:
        # Linia bez wyraznego przypisania (albo pasujaca do obu) - dzielimy po polowie,
        # zeby nie dawala podwojnie tego, co linia jednoznaczna.
        half = float(number.group(1)) / 2
        add(bonus, 'mods', 'physicalIncrease', scaled(half, 'physicalIncrease'))
        add(bonus, 'mods', 'spellIncrease', scaled(half, 'spellIncrease'))


def translate(line):
    """Zwraca (bonusy, czy_przetlumaczono) dla jednej linii z Path of Exile.

    Linia bez liczby (np. "Minions Explode when reduced to Low Life") nie ma czego
    przeniesc, tak samo jak linia, ktorej regula swiadomie nie obsluguje - obie licza
    sie jako nieprzetlumaczone, zeby bylo je widac w statystykach przebiegu."""
    bonus = {}
    if not re.search(r'\d', line):
        return bonus, False
    for pattern, handler in RULES:
        match = pattern.search(line)
        if match:
            handler(bonus, match)
            return bonus, bool(bonus)
    return bonus, False


# ----------------------------------------------------------------------------
# Wczytanie drzewka Path of Building
# ----------------------------------------------------------------------------
# tree.lua to tabela Lua, wiec czyta ja lua, a nie parser napisany w Pythonie.
EXPORT_LUA = r'''
local tree = dofile(arg[1])
local function esc(s)
  return (s:gsub('[\\"]', '\\%0'):gsub('\n', '\\n'):gsub('\r', ''):gsub('\t', ' '))
end
local out = {}
for id, node in pairs(tree.nodes) do
  if type(id) == 'number' then
    local stats = {}
    for _, s in ipairs(node.stats or {}) do stats[#stats + 1] = '"' .. esc(s) .. '"' end
    local flags = {}
    for _, flag in ipairs({'isNotable', 'isKeystone', 'isMastery', 'isJewelSocket', 'isProxy'}) do
      if node[flag] then flags[#flags + 1] = string.format('"%s":true', flag) end
    end
    if node.ascendancyName then
      flags[#flags + 1] = string.format('"ascendancy":"%s"', esc(node.ascendancyName))
    end
    if node.group then flags[#flags + 1] = string.format('"group":%d', node.group) end
    out[#out + 1] = string.format('{"id":%d,"name":"%s","icon":"%s","stats":[%s]%s}',
      id, esc(node.name or ''), esc(node.icon or ''), table.concat(stats, ','),
      #flags > 0 and ',' .. table.concat(flags, ',') or '')
  end
end
io.write('[', table.concat(out, ','), ']')
'''


def read_tree(path):
    script = Path(subprocess.run(['mktemp', '--suffix=.lua'], capture_output=True,
                                 text=True, check=True).stdout.strip())
    try:
        script.write_text(EXPORT_LUA)
        dump = subprocess.run(['lua', str(script), str(path)],
                              capture_output=True, text=True, check=True)
    finally:
        script.unlink(missing_ok=True)
    return {node['id']: node for node in json.loads(dump.stdout)}


# ----------------------------------------------------------------------------
# Opis wezla
# ----------------------------------------------------------------------------
# Tekst w dymku opisuje to, co wezel naprawde robi u nas - nie to, co robil w PoE.
# Kolejnosc jest stala, zeby wezly tej samej rodziny czytalo sie tak samo.
DESCRIPTIONS = [
    ('stats', 'Strength', '+{value} Strength'),
    ('stats', 'Dexterity', '+{value} Dexterity'),
    ('stats', 'Intelligence', '+{value} Intelligence'),
    ('stats', 'Vitality', '+{value} Vitality'),
    ('stats', 'Attack Speed', '+{value} Attack Speed'),
    ('mods', 'lifeIncrease', '{value}% increased maximum health'),
    ('mods', 'manaIncrease', '{value}% increased maximum mana'),
    ('mods', 'lifeRegen', '+{value} health regenerated per second'),
    ('mods', 'manaRegen', '+{value} mana regenerated per second'),
    ('mods', 'armour', '+{value} armour'),
    ('mods', 'armourIncrease', '{value}% increased armour'),
    ('mods', 'evasion', '+{value} evasion'),
    ('mods', 'evasionIncrease', '{value}% increased evasion'),
    ('mods', 'accuracy', '+{value} accuracy'),
    ('mods', 'accuracyIncrease', '{value}% increased accuracy'),
    ('mods', 'energyShield', '+{value} energy shield'),
    ('mods', 'energyShieldIncrease', '{value}% increased energy shield'),
    ('mods', 'energyShieldRecharge', '{value}% faster energy shield recharge'),
    ('mods', 'physicalIncrease', '{value}% increased physical damage'),
    ('mods', 'spellIncrease', '{value}% increased spell damage'),
    ('mods', 'fireIncrease', '{value}% increased fire damage'),
    ('mods', 'coldIncrease', '{value}% increased cold damage'),
    ('mods', 'lightningIncrease', '{value}% increased lightning damage'),
    ('mods', 'poisonIncrease', '{value}% increased poison damage'),
    ('mods', 'deathIncrease', '{value}% increased death damage'),
    ('mods', 'holyIncrease', '{value}% increased holy damage'),
    ('mods', 'castSpeed', '{value}% increased cast speed'),
    ('mods', 'blockChance', '+{value}% chance to block'),
    ('mods', 'physToFire', '{value}% of physical damage converted to fire'),
    ('mods', 'physToCold', '{value}% of physical damage converted to cold'),
    ('mods', 'physToLightning', '{value}% of physical damage converted to lightning'),
    ('mods', 'physToDeath', '{value}% of physical damage converted to death'),
    ('mods', 'moveSpeed', '{value}% increased movement speed'),
    ('mods', 'physicalRes', '{value}% physical damage reduction'),
    ('mods', 'fireRes', '+{value}% fire resistance'),
    ('mods', 'coldRes', '+{value}% cold resistance'),
    ('mods', 'lightningRes', '+{value}% lightning resistance'),
    ('mods', 'poisonRes', '+{value}% poison resistance'),
    ('mods', 'holyRes', '+{value}% holy resistance'),
    ('mods', 'chaosRes', '+{value}% death resistance'),
    ('special', 'critChance', '+{value}% critical hit chance'),
    ('special', 'critDamage', '+{value}% critical hit damage'),
    ('special', 'lifeLeechChance', '+{value}% life leech chance'),
    ('special', 'lifeLeechAmount', '+{value}% life leech amount'),
    ('special', 'manaLeechChance', '+{value}% mana leech chance'),
    ('special', 'manaLeechAmount', '+{value}% mana leech amount'),
]


def describe(bonus):
    parts = []
    for group, key, template in DESCRIPTIONS:
        value = bonus.get(group, {}).get(key)
        if not value:
            continue
        if value < 0:
            # Kara keystone'a musi czytac sie jak kara. Tam, gdzie zdanie da sie odwrocic
            # (increased/faster), odwracamy je i zostawiamy liczbe dodatnia - jak w PoE.
            # Gdzie sie nie da, zostaje minus przy liczbie; samo "+" musi wtedy zniknac.
            if 'increased' in template:
                template, value = template.replace('increased', 'reduced'), abs(value)
            elif 'faster' in template:
                template, value = template.replace('faster', 'slower'), abs(value)
            else:
                template = template.replace('+{value}', '{value}')
        parts.append(template.format(value=value))
    return '. '.join(parts) + '.' if parts else ''


# Ikona wezla w kliencie. Pierwsze trafienie wygrywa, wiec silniejszy bonus stoi wyzej.
ICONS = [
    ('mods', 'physicalIncrease', 'physical'),
    ('mods', 'spellIncrease', 'spell'),
    ('mods', 'physToFire', 'fire'),
    ('mods', 'physToCold', 'cold'),
    ('mods', 'physToLightning', 'lightning'),
    ('mods', 'physToDeath', 'chaos'),
    ('mods', 'fireIncrease', 'fire'),
    ('mods', 'coldIncrease', 'cold'),
    ('mods', 'lightningIncrease', 'lightning'),
    ('mods', 'deathIncrease', 'chaos'),
    ('mods', 'poisonIncrease', 'chaos'),
    ('mods', 'holyIncrease', 'spell'),
    ('mods', 'castSpeed', 'attackspeed'),
    ('mods', 'blockChance', 'armour'),
    ('special', 'critChance', 'critchance'),
    ('special', 'critDamage', 'critdamage'),
    ('stats', 'Attack Speed', 'attackspeed'),
    ('mods', 'armourIncrease', 'armour'),
    ('mods', 'armour', 'armour'),
    ('mods', 'evasionIncrease', 'movement'),
    ('mods', 'evasion', 'movement'),
    ('mods', 'accuracyIncrease', 'critchance'),
    ('mods', 'accuracy', 'critchance'),
    ('mods', 'energyShieldIncrease', 'energyshield'),
    ('mods', 'energyShield', 'energyshield'),
    ('mods', 'fireRes', 'fire'),
    ('mods', 'coldRes', 'cold'),
    ('mods', 'lightningRes', 'lightning'),
    ('mods', 'chaosRes', 'chaos'),
    ('mods', 'physicalRes', 'armour'),
    ('mods', 'moveSpeed', 'movement'),
    ('mods', 'lifeRegen', 'liferegen'),
    ('mods', 'manaRegen', 'mana'),
    ('mods', 'lifeIncrease', 'life'),
    ('mods', 'manaIncrease', 'mana'),
    ('special', 'lifeLeechChance', 'lifeleech'),
    ('special', 'manaLeechChance', 'manaleech'),
    ('stats', 'Strength', 'strength'),
    ('stats', 'Dexterity', 'dexterity'),
    ('stats', 'Intelligence', 'intelligence'),
    ('stats', 'Vitality', 'life'),
]


def icon_for(bonus):
    for group, key, icon in ICONS:
        if bonus.get(group, {}).get(key):
            return icon
    return 'life'


# ----------------------------------------------------------------------------
# Keystone'y
# ----------------------------------------------------------------------------
# 48 wezlow z ramka keystone'a. W Path of Exile kazdy z nich zmienia regule gry - u nas
# takich regul nie ma (uniku, bloku, ladunkow, rezerwacji many), wiec kazdy dostaje
# mocny bonus **z kosztem**, w kierunku, o ktorym mowi jego nazwa. Nazwa i klimat sa
# z oryginalu, liczby sa nasze - to najwazniejsza tabela do strojenia balansu.
KEYSTONES = {
    'Acrobatics': dict(moveSpeed=8, evasionIncrease=60, armourIncrease=-40),
    'Ancestral Bond': dict(spellIncrease=40, physicalIncrease=-40),
    'Arrow Dancing': dict(physicalIncrease=12, moveSpeed=5, evasionIncrease=30, armourIncrease=-20),
    'Arsenal of Vengeance': dict(physicalIncrease=25, armourIncrease=15, moveSpeed=-6),
    'Avatar of Fire': dict(physToFire=50, fireIncrease=30, coldRes=-25, lightningRes=-25),
    'Bitter Frost': dict(physToCold=50, coldIncrease=30, fireRes=-25),
    'Blood Magic': dict(lifeIncrease=15, lifeRegen=10, manaIncrease=-75),
    'Bloodsoaked Blade': dict(physicalIncrease=20, armourIncrease=-20),
    'Call to Arms': dict(armourIncrease=25, physicalIncrease=10, manaIncrease=-25),
    # 75 to sufit odpornosci z drzewka (FATE_RESISTANCE_MAX) - wyzsza liczba tylko
    # klamalaby w opisie.
    'Chaos Inoculation': dict(chaosRes=75, energyShieldIncrease=100, lifeIncrease=-50),
    'Conduit': dict(manaIncrease=30, manaRegen=8, physicalIncrease=-15),
    'Crimson Dance': dict(physicalIncrease=30),
    'Divine Shield': dict(energyShield=200, energyShieldRecharge=50, lifeIncrease=-15),
    'Eldritch Battery': dict(manaIncrease=50, energyShieldIncrease=25, energyShieldRecharge=-50),
    'Elemental Equilibrium': dict(fireIncrease=25, coldIncrease=25, lightningIncrease=25,
                                 fireRes=-10, coldRes=-10, lightningRes=-10),
    'Elemental Overload': dict(fireIncrease=40, coldIncrease=40, lightningIncrease=40),
    'Eternal Youth': dict(lifeIncrease=25, lifeRegen=10, energyShieldIncrease=-50),
    'Ghost Dance': dict(moveSpeed=6, evasionIncrease=40, energyShieldRecharge=40, energyShieldIncrease=-20),
    'Ghost Reaver': dict(energyShieldIncrease=40, energyShieldRecharge=-100),
    'Glancing Blows': dict(blockChance=25, lifeIncrease=-15),
    'Hex Master': dict(spellIncrease=30, castSpeed=15, manaIncrease=-25),
    'Imbalanced Guard': dict(armourIncrease=100, physicalRes=-15),
    'Iron Grip': dict(physicalIncrease=10, armourIncrease=10),
    'Iron Reflexes': dict(armourIncrease=60, evasionIncrease=-100, moveSpeed=-8),
    'Iron Will': dict(spellIncrease=25),
    'Lethe Shade': dict(poisonRes=25, fireRes=15, moveSpeed=-6),
    'Magebane': dict(evasionIncrease=25, armourIncrease=20, energyShieldIncrease=-25),
    'Mind Over Matter': dict(manaIncrease=40, physicalRes=8, spellIncrease=-15),
    'Minion Instability': dict(spellIncrease=35, lifeIncrease=-15),
    'Necromantic Aegis': dict(spellIncrease=30, armourIncrease=-40),
    'Pain Attunement': dict(spellIncrease=35, lifeIncrease=-20),
    'Perfect Agony': dict(physicalIncrease=-20),
    'Point Blank': dict(physicalIncrease=30, moveSpeed=-6),
    'Precise Technique': dict(physicalIncrease=40, accuracyIncrease=50),
    'Resolute Technique': dict(physicalIncrease=25, accuracy=500),
    'Roiling Tempest': dict(physToLightning=50, lightningIncrease=35, coldRes=-25),
    'Runebinder': dict(spellIncrease=25, castSpeed=20, manaIncrease=-20),
    'Solipsism': dict(spellIncrease=15, energyShieldIncrease=-50),
    'Supreme Ego': dict(spellIncrease=30, manaIncrease=-30),
    'The Agnostic': dict(lifeRegen=20, manaIncrease=20, energyShieldIncrease=-100),
    'The Impaler': dict(physicalIncrease=30),
    'Unwavering Stance': dict(armour=300, armourIncrease=20, moveSpeed=-10),
    'Vaal Pact': dict(lifeIncrease=-10),
    'Versatile Combatant': dict(blockChance=15, spellIncrease=10, armourIncrease=-20),
    'Voracious Flame': dict(physToFire=30, fireIncrease=30, coldRes=-20, lightningRes=-20),
    'Wicked Ward': dict(energyShieldIncrease=60, energyShieldRecharge=-40),
    'Wind Dancer': dict(moveSpeed=10, evasionIncrease=50, armourIncrease=-25),
    "Zealot's Oath": dict(energyShieldRecharge=60, energyShieldIncrease=30, lifeIncrease=-20),
}

# Keystone'y, w ktorych czesc efektu nie da sie wyrazic modami - dokladamy staty
# albo special skille. Trzymane osobno, zeby tabela wyzej zostala jednorodna.
KEYSTONE_EXTRA = {
    'Ancestral Bond': dict(stats={'Intelligence': 20}),
    'Arsenal of Vengeance': dict(stats={'Attack Speed': -10}),
    'Bloodsoaked Blade': dict(special={'lifeLeechChance': 15, 'lifeLeechAmount': 10}),
    'Call to Arms': dict(stats={'Attack Speed': 8}),
    'Crimson Dance': dict(stats={'Attack Speed': 6}, special={'critDamage': -50}),
    'Elemental Overload': dict(special={'critChance': -100, 'critDamage': -100}),
    'Ghost Reaver': dict(special={'lifeLeechChance': 20, 'lifeLeechAmount': 15}),
    'Iron Grip': dict(stats={'Strength': 20, 'Dexterity': -10}),
    'Iron Will': dict(stats={'Strength': 15, 'Intelligence': -10}),
    'Magebane': dict(stats={'Dexterity': 20}),
    'Perfect Agony': dict(special={'critChance': 5, 'critDamage': 60}),
    'Precise Technique': dict(special={'critChance': -100}),
    'Resolute Technique': dict(stats={'Attack Speed': 5}, special={'critChance': -100}),
    'Solipsism': dict(stats={'Intelligence': 25}),
    'The Impaler': dict(stats={'Attack Speed': -8}),
    'Unwavering Stance': dict(stats={'Strength': 20}),
    'Vaal Pact': dict(special={'lifeLeechChance': 25, 'lifeLeechAmount': 20}),
    'Wind Dancer': dict(stats={'Attack Speed': 5}),
}

# Siedem pozycji startowych klas Path of Exile. Jedna z nich jest korzeniem Fate,
# pozostale szesc zostaje mocnymi wezlami wejsciowymi w swoje strony drzewka.
CLASS_STARTS = {
    'MARAUDER': ('Warrior Origin', dict(stats={'Strength': 15}, mods={'armourIncrease': 20})),
    'RANGER': ('Hunter Origin', dict(stats={'Dexterity': 15}, mods={'moveSpeed': 5})),
    'WITCH': ('Arcane Origin', dict(stats={'Intelligence': 15}, mods={'manaIncrease': 20})),
    'DUELIST': ('Blademaster Origin', dict(stats={'Strength': 8, 'Dexterity': 8, 'Attack Speed': 5})),
    'TEMPLAR': ('Zealot Origin', dict(stats={'Strength': 8, 'Intelligence': 8}, mods={'spellIncrease': 15})),
    'SIX': ('Shadow Origin', dict(stats={'Dexterity': 8, 'Intelligence': 8},
                                  special={'critChance': 3, 'critDamage': 15})),
}

# Gniazd na klejnoty nie obslugujemy, wiec zostaja uniwersalnymi wezlami.
JEWEL_SOCKETS = {
    'Basic Jewel Socket': ('Lesser Fate Socket', dict(stats={'Strength': 3, 'Dexterity': 3, 'Intelligence': 3})),
    'Large Jewel Socket': ('Greater Fate Socket', dict(stats={'Strength': 5, 'Dexterity': 5, 'Intelligence': 5})),
}


# ----------------------------------------------------------------------------
# Wezly bez odpowiednika
# ----------------------------------------------------------------------------
# Czesc drzewka Path of Exile mowi o rzeczach, ktorych u nas po prostu nie ma: flaszkach,
# okrzykach bojowych, pulapkach, ladunkach. Taki wezel nie moze zostac pusty, bo w grze
# wyglada na zepsuty - dostaje wiec staty strony drzewka, na ktorej stoi. Strone poznajemy
# po najblizszej pozycji startowej klasy, czyli dokladnie tak, jak czyta sie drzewko okiem.
CLASS_ATTRIBUTES = {
    'MARAUDER': ('Strength',),
    'RANGER': ('Dexterity',),
    'WITCH': ('Intelligence',),
    'DUELIST': ('Strength', 'Dexterity'),
    'TEMPLAR': ('Strength', 'Intelligence'),
    'SIX': ('Dexterity', 'Intelligence'),
    'Seven': ('Strength', 'Dexterity', 'Intelligence'),
}

# Nazwa malego wezla. W Path of Exile nazwa malego wezla to opis jego statystyki
# ("Claw Critical Strike Chance"), wiec po przelozeniu na nasze mechaniki przestalaby
# sie zgadzac z tym, co wezel robi - dlatego male wezly nazywamy po swojemu.
# Nazwy wlasne zostaja tam, gdzie sa wlasne: przy notable'ach i keystone'ach.
NODE_NAMES = [
    ('mods', 'physicalIncrease', 'Physical Damage'),
    ('mods', 'spellIncrease', 'Spell Damage'),
    ('mods', 'physToFire', 'Fire Conversion'),
    ('mods', 'physToCold', 'Cold Conversion'),
    ('mods', 'physToLightning', 'Lightning Conversion'),
    ('mods', 'physToDeath', 'Death Conversion'),
    ('mods', 'fireIncrease', 'Fire Damage'),
    ('mods', 'coldIncrease', 'Cold Damage'),
    ('mods', 'lightningIncrease', 'Lightning Damage'),
    ('mods', 'deathIncrease', 'Death Damage'),
    ('mods', 'poisonIncrease', 'Poison Damage'),
    ('mods', 'holyIncrease', 'Holy Damage'),
    ('mods', 'castSpeed', 'Cast Speed'),
    ('mods', 'blockChance', 'Block Chance'),
    ('special', 'critChance', 'Critical Strike Chance'),
    ('special', 'critDamage', 'Critical Strike Damage'),
    ('stats', 'Attack Speed', 'Attack Speed'),
    ('mods', 'armourIncrease', 'Armour'),
    ('mods', 'armour', 'Armour'),
    ('mods', 'evasionIncrease', 'Evasion'),
    ('mods', 'evasion', 'Evasion'),
    ('mods', 'accuracyIncrease', 'Accuracy'),
    ('mods', 'accuracy', 'Accuracy'),
    ('mods', 'energyShieldIncrease', 'Energy Shield'),
    ('mods', 'energyShield', 'Energy Shield'),
    ('mods', 'energyShieldRecharge', 'Energy Shield Recharge'),
    ('mods', 'fireRes', 'Fire Resistance'),
    ('mods', 'coldRes', 'Cold Resistance'),
    ('mods', 'lightningRes', 'Lightning Resistance'),
    ('mods', 'chaosRes', 'Death Resistance'),
    ('mods', 'poisonRes', 'Poison Resistance'),
    ('mods', 'holyRes', 'Holy Resistance'),
    ('mods', 'physicalRes', 'Physical Reduction'),
    ('mods', 'moveSpeed', 'Movement Speed'),
    ('mods', 'lifeRegen', 'Life Regeneration'),
    ('mods', 'manaRegen', 'Mana Regeneration'),
    ('special', 'lifeLeechChance', 'Life Leech'),
    ('special', 'manaLeechChance', 'Mana Leech'),
    ('mods', 'lifeIncrease', 'Life'),
    ('mods', 'manaIncrease', 'Mana'),
    ('stats', 'Vitality', 'Vitality'),
    ('stats', 'Strength', 'Strength'),
    ('stats', 'Dexterity', 'Dexterity'),
    ('stats', 'Intelligence', 'Intelligence'),
]


def name_for(bonus):
    """Nazwa wezla od jego najmocniejszej rodziny bonusow. Wezel mieszany bierze
    nazwe od pierwszej z listy, czyli od tej, ktora widac w grze najbardziej."""
    for group, key, name in NODE_NAMES:
        if bonus.get(group, {}).get(key, 0) > 0:
            return name
    return 'Fate'


# Ile "wagi" bonusow ma miec co najmniej notable. Cwiartka z nich opisuje w PoE rzeczy,
# ktorych nie mamy, wiec po tlumaczeniu zostawalo z nich tyle, co z malego wezla - a wezel
# z ramka, nazwa i cena 2 punktow ma byc wart podejscia.
#
# Najpierw wzmacniamy to, co wezel juz daje (do NOTABLE_BOOST razy) - dzieki temu
# "Vampirism" zostaje wezlem regeneracji, a nie zamienia sie w kupke statow. Dopiero
# reszte do progu dosypuja staty strony drzewka.
NOTABLE_FLOOR = 12
NOTABLE_BOOST = 5


def weight(bonus):
    return sum(abs(value) for group in bonus.values() for value in group.values())


def nearest_class(position, starts):
    return min(starts, key=lambda entry: (position[0] - entry[1][0]) ** 2
               + (position[1] - entry[1][1]) ** 2)[0]


def merge(bonus, extra):
    for group, values in extra.items():
        for key, value in values.items():
            add(bonus, group, key, value)


def build(tree_path):
    nodes = read_tree(tree_path)
    layout = json.loads(LAYOUT.read_text())
    roles = {n['id']: n['role'] for n in layout['nodes']}
    positions = {n['id']: (n['x'], n['y']) for n in layout['nodes']}
    starts = [(nodes[n['id']]['name'], positions[n['id']])
              for n in layout['nodes'] if n['role'] == 'classStartIndex']

    identity, unmatched, fallbacks, reinforced = {}, Counter(), 0, 0
    for pob_id, role in roles.items():
        node = nodes[pob_id]
        name, bonus = node['name'], {}

        if role == 'classStartIndex':
            if name in CLASS_STARTS:
                name, extra = CLASS_STARTS[name]
                merge(bonus, extra)
            kind = 'gate'
        elif role == 'isKeystone':
            merge(bonus, {'mods': KEYSTONES.get(name, {})})
            merge(bonus, KEYSTONE_EXTRA.get(name, {}))
            kind = 'gate'
        elif role == 'isJewelSocket':
            name, extra = JEWEL_SOCKETS.get(name, (name, {}))
            merge(bonus, extra)
            kind = 'notable'
        else:
            kind = 'notable' if role == 'isNotable' else 'small'
            for line in node['stats']:
                translated, matched = translate(line)
                merge(bonus, translated)
                if not matched:
                    unmatched[re.sub(r'-?\d+(\.\d+)?', '#', line)] += 1

        fallback = not bonus
        if kind == 'notable' and 0 < weight(bonus) < NOTABLE_FLOOR:
            factor = min(NOTABLE_BOOST, -(-NOTABLE_FLOOR // weight(bonus)))
            if factor > 1:
                for group_name, group in bonus.items():
                    for key in group:
                        # Attack speed ma twardy sufit w silniku (100 punktow = minimalny
                        # interwal), wiec jako jedyny nie idzie w gore razem z reszta.
                        if (group_name, key) != ('stats', 'Attack Speed'):
                            group[key] *= factor
                reinforced += 1

        missing = NOTABLE_FLOOR - weight(bonus) if kind == 'notable' else 0
        if fallback or missing > 0:
            attributes = CLASS_ATTRIBUTES[nearest_class(positions[pob_id], starts)]
            value = max(missing, 6 if kind == 'notable' else 3) // len(attributes) or 1
            for attribute in attributes:
                add(bonus, 'stats', attribute, value)
            fallbacks += 1 if fallback else 0

        if kind == 'small':
            name = name_for(bonus)

        identity[pob_id] = dict(name=name, role=role, kind=kind, bonus=bonus,
                                info=describe(bonus), icon=icon_for(bonus),
                                pobStats=len(node['stats']), fallback=fallback)
    return identity, unmatched, fallbacks, reinforced


def main():
    tree_path = Path(sys.argv[1]) if len(sys.argv) > 1 else DEFAULT_TREE
    if not tree_path.exists():
        sys.exit(f'Brak {tree_path} - podaj sciezke do tree.lua z PathOfBuilding-dev.zip')

    identity, unmatched, fallbacks, reinforced = build(tree_path)
    empty = [i for i, n in identity.items() if not n['bonus']]

    # Statystyki na stderr, dane na stdout - przekierowanie 2>&1 do pliku wynikowego
    # wstawiloby je w pierwsza linie JSON-a.
    print(f'wezlow: {len(identity)}', file=sys.stderr)
    print(f'wezlow ze statami zastepczymi: {fallbacks}', file=sys.stderr)
    print(f'notabli wzmocnionych do progu {NOTABLE_FLOOR}: {reinforced}', file=sys.stderr)
    print(f'wezlow bez zadnego bonusu: {len(empty)}', file=sys.stderr)
    print(f'nieprzetlumaczonych linii: {sum(unmatched.values())} '
          f'({len(unmatched)} rodzajow)', file=sys.stderr)
    for line, count in unmatched.most_common(25):
        print(f'  {count:4d}  {line}', file=sys.stderr)

    # Pochodzenie zapisujemy tak samo, jak przy geometrii (fate-pob-layout.json):
    # suma kontrolna pozwala sprawdzic, czy ktos nie podmienil zrodla miedzy przebiegami.
    digest = hashlib.sha256(tree_path.read_bytes()).hexdigest()
    print(json.dumps(dict(source=dict(name='Path of Building Community', tree='3_29',
                                      file=tree_path.name, sha256=digest),
                          nodes={str(k): v for k, v in sorted(identity.items())}),
                     indent=1, sort_keys=True))


if __name__ == '__main__':
    main()
