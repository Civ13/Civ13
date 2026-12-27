"""The field research kit in icons/obj/field_research_kit.dmi.

`kit`: a research bench folded into a wooden case with brass corners, two
clasps and a handle, in the wood of the full bench. Every pixel is placed by this script (Pillow only); no external or generated
artwork. `--check` verifies the committed sheet, `--preview <png>` writes a
review sheet. To change the look, edit this script and rerun it; do not
hand-edit the DMI. Released under Civ13 AGPL-3.0.
"""
import sys
from pathlib import Path
from PIL import Image, PngImagePlugin

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_portable_generators import BRASS, Tile  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/field_research_kit.dmi'

# the research bench's boards: highlight, light, mid, dark, edge
WOOD = [(172, 116, 58), (150, 98, 46), (134, 84, 38), (104, 60, 28), (74, 36, 18)]


def kit():
    t = Tile()
    t.box(12, 8, 19, 9, WOOD[3])                         # handle
    t.box(12, 8, 13, 12, WOOD[3])
    t.box(18, 8, 19, 12, WOOD[3])
    t.box(12, 8, 19, 8, WOOD[1])
    t.box(5, 13, 26, 25, WOOD[1])
    t.box(5, 13, 26, 13, WOOD[0])
    t.box(5, 24, 26, 25, WOOD[3])
    t.box(5, 18, 26, 18, WOOD[4])                        # where the halves meet
    t.box(5, 19, 26, 19, WOOD[0])
    for x0, x1, y in ((8, 17, 15), (13, 22, 21), (7, 12, 23)):
        t.box(x0, y, x1, y, WOOD[2])
    for x, y in ((5, 13), (25, 13), (5, 24), (25, 24)):
        t.box(x, y, x + 1, y + 1, BRASS[1])
        t.put(x, y, BRASS[0])
    for x in (9, 21):                                    # clasps
        t.box(x, 17, x + 1, 20, BRASS[1])
        t.put(x, 17, BRASS[0])
        t.put(x + 1, 20, BRASS[2])
    t.outline()
    return t


def states():
    """[(state, image)] in sheet order; every state is one direction, one frame."""
    return [('kit', kit().image())]


def build():
    tiles = states()
    im = Image.new('RGBA', (len(tiles) * 32, 32))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for i, (name, tile) in enumerate(tiles):
        im.paste(tile, (i * 32, 0))
        text += 'state = "%s"\n\tdirs = 1\n\tframes = 1\n' % name
    return im, text + '# END DMI\n'


def preview(path, scale=6):
    out = Image.new('RGBA', (len(states()) * 32 * scale, 32 * scale), (92, 118, 74, 255))
    for i, (_, tile) in enumerate(states()):
        big = tile.resize((32 * scale, 32 * scale), Image.NEAREST)
        out.alpha_composite(big, (i * 32 * scale, 0))
    out.save(path)


def main():
    im, text = build()
    if '--check' in sys.argv:
        old = Image.open(SHEET)
        if old.info.get('Description') != text or old.convert('RGBA').tobytes() != im.tobytes():
            print('icons/obj/field_research_kit.dmi is stale; rerun tests/sprites/create_field_research_kit.py')
            return 1
        return 0
    if '--preview' in sys.argv:
        preview(sys.argv[sys.argv.index('--preview') + 1])
        return 0
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    im.save(SHEET, 'PNG', pnginfo=meta, optimize=True)
    return 0


if __name__ == '__main__':
    sys.exit(main())
