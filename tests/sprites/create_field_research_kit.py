"""The field research kit in icons/obj/field_research_kit.dmi, and worn on the
back in icons/mob/field_research_kit.dmi (four directions).

`kit`: a research bench folded into a wooden case with brass corners, two
clasps and a handle, in the wood of the full bench. Every pixel is placed by this script (Pillow only); no external or generated
artwork. `--check` verifies the committed sheets, `--preview <png>` writes a
review sheet. To change the look, edit this script and rerun it; do not
hand-edit the DMI. Released under Civ13 AGPL-3.0.
"""
import sys
from pathlib import Path
from PIL import Image, PngImagePlugin

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_diving_gear import Frame, base_body  # noqa: E402
from create_portable_generators import BRASS, Tile  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/field_research_kit.dmi'
WORN = ROOT / 'icons/mob/field_research_kit.dmi'

# the research bench's boards: highlight, light, mid, dark, edge
WOOD = [(172, 116, 58), (150, 98, 46), (134, 84, 38), (104, 60, 28), (74, 36, 18)]
# the shoulder straps: light, mid, dark
LEATHER = [(122, 84, 52), (92, 60, 36), (58, 36, 22)]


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


def worn(direction):
    """The case strapped to the back, facing S, N, E or W (0 to 3)."""
    f = Frame()

    def box(x0, y0, x1, y1, c):
        for y in range(y0, y1 + 1):
            f.h(y, x0, x1, c)

    if direction == 0:
        # the body covers all of the case but its edges
        body = base_body(0).getchannel('A').load()
        for y in range(9, 22):
            for x in range(7, 25):
                if not body[x, y]:
                    f.put(x, y, WOOD[4] if x in (7, 24) or y in (9, 21) else WOOD[2])
        f.pts(BRASS[1], (8, 10), (23, 10), (8, 20), (23, 20))
        for x in (12, 18):
            f.v(x, 10, 16, LEATHER[0])
            f.v(x + 1, 10, 16, LEATHER[2])
        f.pts(BRASS[1], (12, 14), (18, 14))
    elif direction == 1:
        box(7, 9, 24, 21, WOOD[4])
        box(8, 10, 23, 20, WOOD[1])
        f.h(10, 8, 23, WOOD[0])
        f.h(20, 8, 23, WOOD[3])
        f.h(14, 8, 23, WOOD[4])                          # where the halves meet
        f.h(15, 8, 23, WOOD[0])
        f.h(12, 11, 18, WOOD[2])
        f.h(18, 13, 21, WOOD[2])
        for x, y in ((8, 10), (22, 10), (8, 19), (22, 19)):
            box(x, y, x + 1, y + 1, BRASS[1])
            f.put(x, y, BRASS[0])
        for x in (11, 19):                               # clasps
            box(x, 13, x + 1, 16, BRASS[1])
            f.put(x, 13, BRASS[0])
            f.put(x + 1, 16, BRASS[2])
        f.h(7, 14, 17, WOOD[3])                          # handle
        f.pts(WOOD[4], (13, 8), (18, 8))
    else:
        # its narrow end, flat against the back, and the near strap round the shoulder
        box(6, 9, 11, 21, WOOD[4])
        box(7, 10, 10, 20, WOOD[2])
        f.v(7, 10, 20, WOOD[1])
        f.v(9, 10, 20, WOOD[4])
        f.h(10, 7, 10, WOOD[0])
        for y in (10, 19):
            f.pts(BRASS[1], (7, y), (10, y), (7, y + 1), (10, y + 1))
        for x, y in ((12, 10), (13, 9), (14, 9), (15, 10), (16, 11), (16, 12), (16, 13), (15, 14), (14, 15), (13, 16), (12, 16)):
            f.put(x, y, LEATHER[1])
        f.pts(LEATHER[2], (15, 11), (15, 12), (15, 13), (14, 14))
        if direction == 3:
            f = f.mirror()
    return f.image()


def sheets():
    """{path: [(state, [images by direction])]}, every state one frame."""
    return {SHEET: [('kit', [kit().image()])], WORN: [('kit', [worn(d) for d in range(4)])]}


def build(states):
    tiles = [im for _, dirs in states for im in dirs]
    im = Image.new('RGBA', (len(tiles) * 32, 32))
    for i, tile in enumerate(tiles):
        im.paste(tile, (i * 32, 0))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for name, dirs in states:
        text += 'state = "%s"\n\tdirs = %d\n\tframes = 1\n' % (name, len(dirs))
    return im, text + '# END DMI\n'


def preview(path, scale=6):
    """The kit worn on the base body in four directions, then on its own."""
    tiles = []
    for direction in range(4):
        body = base_body(direction)
        body.alpha_composite(worn(direction))
        tiles.append(body)
    tiles.append(kit().image())
    out = Image.new('RGBA', (len(tiles) * 32 * scale, 32 * scale), (92, 118, 74, 255))
    for i, tile in enumerate(tiles):
        out.alpha_composite(tile.resize((32 * scale, 32 * scale), Image.NEAREST), (i * 32 * scale, 0))
    out.save(path)


def main():
    if '--preview' in sys.argv:
        preview(sys.argv[sys.argv.index('--preview') + 1])
        return 0
    for path, states in sheets().items():
        im, text = build(states)
        if '--check' in sys.argv:
            old = Image.open(path)
            if old.info.get('Description') != text or old.convert('RGBA').tobytes() != im.tobytes():
                print('%s is stale; rerun tests/sprites/create_field_research_kit.py' % path.relative_to(ROOT))
                return 1
            continue
        meta = PngImagePlugin.PngInfo()
        meta.add_text('Description', text, zip=True)
        im.save(path, 'PNG', pnginfo=meta, optimize=True)
    return 0


if __name__ == '__main__':
    sys.exit(main())
