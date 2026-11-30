"""Hand-placed 32px free-standing lightning rod (Franklin's, about 1750-1900):
a tall slim copper rod with a three-pronged point over a copper ball, clamped
in a squat stone footing, with a thin earthing cable run down into the ground.
`rod` is the weathered rod; `rod_struck` is the same rod just after a strike,
4 frames (1,1,1,2 ds, played once) going from white-hot with a spark crown to
a dim blue tip. Every pixel is placed by this script from a fixed palette
(Pillow only); no external or generated artwork.

Run with Pillow to reproduce icons/obj/lightning_rod.dmi. `--check` verifies
the committed sheet instead of writing it, `--preview <png>` writes a 4x
review sheet on grass and on a night ground. Released under Civ13 AGPL-3.0.
"""
import sys
from pathlib import Path
from PIL import Image, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
ICON = ROOT / 'icons/obj/lightning_rod.dmi'

OUT = (28, 22, 16)
COPPER = [(232, 150, 96), (196, 112, 66), (148, 78, 46), (100, 52, 34)]  # light .. dark
VERDIGRIS = [(126, 178, 150), (84, 136, 116)]
IRON = [(196, 200, 206), (132, 138, 148), (78, 84, 94)]
STONE = [(168, 166, 158), (150, 148, 140), (112, 110, 104), (84, 82, 78)]
EARTH = [(120, 96, 66), (88, 68, 46)]
HOT = (255, 255, 255)
ARC = (150, 200, 255)
ARC_DEEP = (84, 132, 232)

STRUCK_DELAYS = (1, 1, 1, 2)
# How hot the metal is in each struck frame, 1 = white.
STRUCK_HEAT = (1.0, 0.75, 0.42, 0.16)

# The earthing cable: clamped to the rod, hanging clear, then over the footing
# and into a little mound of turned earth.
CABLE = [(17, 17), (18, 18), (18, 19), (19, 20), (19, 21), (20, 22), (20, 23), (21, 24),
         (21, 25), (22, 26), (22, 27), (23, 28)]

# Spark crowns round the point, one list for each struck frame: (x, y, colour, alpha).
SPARKS = [
    [(15, 0, HOT, 255), (11, 1, HOT, 255), (20, 1, HOT, 255), (9, 3, ARC, 255), (22, 3, ARC, 255),
     (13, 1, ARC, 230), (18, 0, ARC, 230), (10, 5, ARC, 200), (21, 5, ARC, 200), (8, 1, ARC_DEEP, 200),
     (23, 1, ARC_DEEP, 200), (16, 0, ARC, 230), (10, 2, HOT, 255), (21, 2, HOT, 255)],
    [(14, 0, ARC, 230), (17, 1, HOT, 255), (10, 1, ARC, 220), (22, 2, ARC, 220), (9, 4, ARC_DEEP, 200),
     (21, 4, HOT, 240), (8, 6, ARC_DEEP, 160), (23, 5, ARC_DEEP, 160), (19, 9, ARC, 200),
     (12, 11, ARC_DEEP, 180), (24, 26, ARC, 200)],
    [(13, 0, ARC_DEEP, 180), (19, 1, ARC, 180), (10, 3, ARC_DEEP, 150), (22, 5, ARC_DEEP, 130),
     (18, 13, ARC_DEEP, 140)],
    [],
]


def blank():
    return Image.new('RGBA', (32, 32), (0, 0, 0, 0))


def put(image, x, y, colour, alpha=255):
    if 0 <= x < 32 and 0 <= y < 32:
        image.putpixel((x, y), tuple(colour) + (alpha,))


def outline(image):
    """A one pixel dark edge round everything drawn so far."""
    src = image.copy()
    for y in range(32):
        for x in range(32):
            if src.getpixel((x, y))[3]:
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if 0 <= nx < 32 and 0 <= ny < 32 and src.getpixel((nx, ny))[3]:
                    put(image, x, y, OUT)
                    break
    return image


def mix(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


def rod():
    """Returns (image, metal): metal is the set of rod, crown and cable pixels."""
    image = blank()
    metal = set()

    def m(x, y, colour):
        put(image, x, y, colour)
        metal.add((x, y))

    # Squat stone footing: a lit top face over a darker front, on a wider base course.
    for x in range(11, 21):
        put(image, x, 24, STONE[0])
        put(image, x, 25, STONE[1])
    for y in (26, 27):
        for x in range(11, 21):
            put(image, x, y, STONE[2] if x < 19 else STONE[3])
    for x in range(10, 22):
        put(image, x, 28, STONE[1] if x < 20 else STONE[2])
        put(image, x, 29, STONE[2] if x < 20 else STONE[3])
    for x, y in ((13, 26), (17, 27), (12, 29), (16, 29)):
        put(image, x, y, STONE[3])
    put(image, 12, 24, STONE[1])
    put(image, 18, 25, STONE[2])
    # Iron socket holding the rod.
    for x, colour in ((14, IRON[1]), (15, IRON[0]), (16, IRON[1]), (17, IRON[2])):
        put(image, x, 23, colour)
        put(image, x, 24, IRON[2] if x != 15 else IRON[1])
    # The rod, two pixels wide, lit from the left.
    for y in range(8, 23):
        m(15, y, COPPER[0] if y % 6 else COPPER[1])
        m(16, y, COPPER[2] if y % 4 else COPPER[3])
    # Verdigris where the rain sits.
    for x, y, colour in ((16, 10, VERDIGRIS[1]), (15, 13, VERDIGRIS[0]), (16, 14, VERDIGRIS[1]),
                         (16, 19, VERDIGRIS[1]), (15, 20, VERDIGRIS[0]), (16, 21, VERDIGRIS[1])):
        m(x, y, colour)
    # Cable clamp.
    m(15, 16, COPPER[2])
    m(16, 16, COPPER[3])
    # The ball under the point.
    for x, y, colour in ((15, 5, COPPER[0]), (16, 5, COPPER[1]),
                         (14, 6, COPPER[0]), (15, 6, COPPER[0]), (16, 6, COPPER[1]), (17, 6, COPPER[2]),
                         (14, 7, COPPER[1]), (15, 7, COPPER[1]), (16, 7, VERDIGRIS[1]), (17, 7, COPPER[3])):
        m(x, y, colour)
    # The point, and a prong either side: the three-pronged crown.
    for x, y, colour in ((15, 1, COPPER[0]), (15, 2, COPPER[0]), (15, 3, COPPER[0]), (16, 3, COPPER[2]),
                         (15, 4, COPPER[1]), (16, 4, COPPER[2]),
                         (13, 5, COPPER[1]), (12, 5, COPPER[1]), (11, 4, COPPER[0]), (11, 3, COPPER[0]),
                         (11, 2, COPPER[0]),
                         (18, 5, COPPER[2]), (19, 5, COPPER[2]), (20, 4, COPPER[2]), (20, 3, COPPER[1]),
                         (20, 2, COPPER[1])):
        m(x, y, colour)
    outline(image)
    # Drawn over the outline so the cable stays one pixel thin.
    for i, (x, y) in enumerate(CABLE):
        m(x, y, VERDIGRIS[1] if i in (4, 9) else (COPPER[1] if i % 2 else COPPER[2]))
    for x, colour in ((22, EARTH[1]), (23, EARTH[0]), (24, EARTH[0]), (25, EARTH[1])):
        put(image, x, 29, colour)
    put(image, 24, 28, EARTH[1])
    return image, metal


def struck(frame):
    image, metal = rod()
    heat = STRUCK_HEAT[frame]
    for x, y in metal:
        # Hottest at the point, cooling toward the ground.
        local = heat * (1.0 - 0.45 * (y - 1) / 28.0)
        base = image.getpixel((x, y))[:3]
        target = HOT if local > 0.6 else ARC
        put(image, x, y, mix(base, target, min(1.0, local * 1.25)))
    # The dark edge beside hot metal glows blue; unlit pixels beside it get a faint halo.
    src = image.copy()
    for y in range(32):
        for x in range(32):
            if (x, y) in metal:
                continue
            near = [n for n in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)) if n in metal]
            if not near:
                continue
            local = heat * (1.0 - 0.6 * (y - 1) / 28.0)
            pixel = src.getpixel((x, y))
            if pixel[3] and pixel[:3] == OUT:
                put(image, x, y, mix(OUT, ARC if local > 0.5 else ARC_DEEP, min(1.0, local * 1.1)))
            elif not pixel[3] and local > 0.3:
                put(image, x, y, ARC_DEEP, int(170 * local))
    for x, y, colour, alpha in SPARKS[frame]:
        put(image, x, y, colour, alpha)
    return image


def states():
    """[(state, [frames], delays or None, loop or None)]; every state is one direction."""
    return [
        ('rod', [rod()[0]], None, None),
        ('rod_struck', [struck(i) for i in range(len(STRUCK_DELAYS))], STRUCK_DELAYS, 1),
    ]


def dmi_png(st):
    frames = [fr for _, group, _, _ in st for fr in group]
    sheet = Image.new('RGBA', (32 * len(frames), 32), (0, 0, 0, 0))
    for i, fr in enumerate(frames):
        sheet.paste(fr, (i * 32, 0))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for name, group, delays, loop in st:
        text += 'state = "%s"\n\tdirs = 1\n\tframes = %d\n' % (name, len(group))
        if delays:
            text += '\tdelay = %s\n' % ','.join(str(d) for d in delays)
        if loop:
            text += '\tloop = %d\n' % loop
    text += '# END DMI\n'
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    return sheet, meta, text


def preview(path, st, scale=4):
    grounds = [(94, 132, 62), (16, 22, 30)]     # grass by day, the same ground at night
    frames = [fr for _, group, _, _ in st for fr in group]
    cell = 32 * scale
    sheet = Image.new('RGBA', (cell * len(frames), cell * len(grounds)), (40, 40, 44, 255))
    for r, ground in enumerate(grounds):
        for c, fr in enumerate(frames):
            tile = Image.new('RGBA', (32, 32), ground + (255,))
            # A few fixed blades so the ground reads as grass.
            for i in range(14):
                gx, gy = (i * 11 + 3) % 32, (i * 7 + 5) % 32
                tile.putpixel((gx, gy), mix(ground, (255, 255, 255) if i % 2 else (0, 0, 0), 0.12) + (255,))
            tile.alpha_composite(fr)
            sheet.paste(tile.resize((cell, cell), Image.NEAREST), (c * cell, r * cell))
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    sheet.save(path)


def check(sheet, text):
    with Image.open(ICON) as committed:
        committed.load()
        if committed.info.get('Description') != text:
            return 'metadata differs'
        if committed.size != sheet.size or committed.convert('RGBA').tobytes() != sheet.tobytes():
            return 'pixels differ'
    return None


if __name__ == '__main__':
    st = states()
    sheet, meta, text = dmi_png(st)
    if '--check' in sys.argv:
        problem = check(sheet, text)
        if problem:
            sys.exit('%s: %s; rerun %s' % (ICON.relative_to(ROOT), problem, Path(__file__).name))
        print('ok', ICON.relative_to(ROOT))
    else:
        sheet.save(ICON, format='PNG', pnginfo=meta)
        print('wrote', ICON.relative_to(ROOT))
    if '--preview' in sys.argv:
        preview(sys.argv[sys.argv.index('--preview') + 1], st)
