"""Writes what `/civ design` ships from run.py's designs and pictures.mjs's pictures.

  python3 tests/design_catalogue/build.py --designs <run.py's output> --pictures <pictures.mjs's output>

Fills tools/design-planner/designs.json and tools/design-planner/pictures/. Needs Pillow.
"""
import argparse
import hashlib
import html
import json
from pathlib import Path
import re

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'tools/design-planner'
# The figures worth a line on a Discord card, by design kind; the rest are in the designer window.
FIGURES = {'CAR': ('Top speed', 'Speed', 'Full tank lasts', 'Flight time', 'Takeoff roll'), 'AIR': ('Best speed', 'Full tank lasts', 'Lifting gas'), 'SHIP': ('Pace', 'Fuel lasts', 'Aboard'),
           'SUB': ('Top speed', 'Submerged', 'Air'), 'TRAIN': ('Room', 'Top speed', 'Fuel', 'Water'), 'CRAFT': ('Full speed', 'Thrusters')}
LETTERED = {'CAR', 'AIR', 'STATION', 'CRAFT', 'SEABASE', 'MECH'}  # kinds whose picture shows each part's letter
KEPT = ('planner', 'role', 'size', 'power', 'made', 'people', 'cargo', 'name', 'code')
BUILDABLE = re.compile(r'^(As drawn (?:it|she) can .*)$', re.M)


def facts(design):
    """The card's lines about a design, in the game's own words."""
    lines = html.unescape(re.sub(r'<[^>]+>', '', design.get('summary', '').replace('<br>', '\n'))).split('\n')
    first = re.sub(r', (?:front|bow|north) to the top of the sheet|, from the front', '', lines[0])
    first = first.split(': ', 1)[1] if ': ' in first else first
    said = [first[:1].upper() + first[1:]] if first else []
    said += lines[1:2] if design['kind'] not in ('HARBOR', 'MECH', 'WATER', 'ROCKET') else []
    if design['kind'] == 'WATER':
        said = [f"{design['tiles']} tiles long. The numbers show which way the water runs."]
    figures = dict(design.get('figures', []))
    said += [f'{name}: {figures[name]}.' for name in FIGURES.get(design['kind'], ()) if name in figures]
    built = BUILDABLE.search('\n'.join(lines))
    return [line.replace(' a aluminium', ' an aluminium') for line in said], built[1] if built else ''


def parts(design):
    """What stands on the design: its letter on the picture when it has one, its name and how many."""
    if design['kind'] in ('TRAIN', 'HARBOR'):
        return ''
    return ', '.join((f'`{key}` ' if design['kind'] in LETTERED else '') + name + (f' x{count}' if count > 1 else '') for key, name, count in design['parts'])


def trimmed(image, kind):
    """The picture without the empty paper around a ship or a railway and the empty sky over a rocket."""
    width, height = image.size
    if kind in ('SHIP', 'RAIL'):
        # Paper is pale and its grid lines are a pixel or two; whatever is drawn is darker and thicker.
        mask = image.convert('L').point(lambda v: 255 if 40 < v < 182 else 0)
        ImageDraw.Draw(mask).rectangle((0, 0, width - 1, height - 1), outline=0, width=4)  # the sheet's frame
        mask = mask.filter(ImageFilter.MinFilter(3))
        box = mask.getbbox()
    elif kind == 'ROCKET':
        middle = (width // 3, 0, 2 * width // 3, height)
        found = image.crop(middle).convert('L').point(lambda v: 255 if v > 70 else 0).getbbox()
        box = (0, found[1], width, height)
    else:
        return image
    margin = 24
    return image.crop((max(0, box[0] - margin), max(0, box[1] - margin), min(width, box[2] + margin), min(height, box[3] + margin)))


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--designs', type=Path, required=True)
    parser.add_argument('--pictures', type=Path, required=True)
    args = parser.parse_args()
    folder = OUT / 'pictures'
    folder.mkdir(parents=True, exist_ok=True)
    designs = [json.loads(line) for line in (args.designs / 'designs.txt').read_text(encoding='utf-8').splitlines()]
    shots, wrote = {}, set()
    for shot in json.loads((args.pictures / 'captions.json').read_text(encoding='utf-8')):
        image = trimmed(Image.open(args.pictures / shot['file']).convert('RGB'), designs[shot['line']]['kind'])
        name = hashlib.sha256(repr(image.size).encode() + image.tobytes()).hexdigest()[:16] + '.png'
        if name not in wrote:
            image.quantize(96, dither=Image.Dither.NONE).save(folder / name, optimize=True)
            wrote.add(name)
        shots.setdefault(shot['line'], {}).setdefault('screen' if shot.get('screen') else 'pictures', []).append([shot['caption'], name])
    for path in folder.glob('*.png'):
        if path.name not in wrote:
            path.unlink()
    rows = []
    for line, design in enumerate(designs):
        said, built = facts(design)
        rows.append({**{key: design[key] for key in KEPT if design[key]}, 'facts': said, 'parts': parts(design), 'built': built, **shots[line]})
    text = '[\n' + ',\n'.join(json.dumps(row, ensure_ascii=False, separators=(',', ':')) for row in rows) + '\n]\n'
    (OUT / 'designs.json').write_text(text, encoding='utf-8')
    print(f'{len(rows)} designs, {len(wrote)} pictures, {sum(p.stat().st_size for p in folder.glob("*.png")) // 1024} KB of pictures, {len(text) // 1024} KB of designs')


if __name__ == '__main__':
    main()
