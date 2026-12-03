"""The hemp dressing bench in icons/obj/hemp_bench.dmi.

The bench used to borrow the empty drying rack of icons/obj/structures.dmi.
Every pixel here is placed by this script from a fixed palette (Pillow only);
no external or generated artwork.

The bench is a plank top on four legs seen a little from above, carrying the
three tools of its description: on the left the brake, a hinged wooden jaw
over a slatted bed; in the middle the scutching board, an upright board with
a notch, its wooden swingle lying on the bench in front; on the right a small
iron comb.

- `hemp_bench`: empty, the brake shut.
- `hemp_bench_1` to `hemp_bench_4`: loaded, by the bundle's finished stages.
  1 retted: dark wet stalks draped over the front edge to dry. 2 dried: pale
  stalks laid in the brake. 3 broken: a limp hank hung in the scutching
  board's notch, flecked with shive. 4 scutched: a clean pale hank laid in
  the comb with its tail over the bench end.
- `hemp_bench_1_work` to `hemp_bench_4_work` (4 frames of 3 ds): that stage
  being worked. The wet stalks are turned and drip; the brake jaw rises and
  falls on the stalks; the swingle strokes down the hank at the board; the
  hank is drawn back and forth through the comb.

Every state keeps 1px clear on each side of the tile. `--check` verifies the
committed sheet, `--preview <png>` writes a before and after review sheet.
To change the look, edit this script and rerun it; do not hand-edit the DMI.
Released under Civ13 AGPL-3.0.
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_clay_lime_fire import TIMBER, IRON, Frame, grain, plank  # noqa: E402
from create_rope_tools import line, old_frame, SHIVE, TOW, TOOTH  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/hemp_bench.dmi'

# retted hemp, still wet: light, mid, shade, deep
WET = [(128, 124, 74), (100, 98, 56), (76, 76, 44), (54, 54, 34)]
# dried stalks: glint, light, mid, shade
DRY = [(210, 194, 138), (180, 164, 108), (146, 132, 84), (110, 98, 60)]
# scutched fibre: glint, light, mid, shade
FIBRE = [(240, 230, 194), (216, 204, 160), (184, 170, 126), (142, 130, 94)]
DRIP = (132, 178, 206)

LEVER = ((15, 3), (17, 7), (18, 10), (17, 7))       # the brake handle through one stroke
STROKE = (4, 6, 9, 6)                               # the swingle's height through one stroke


def bench(f):
    for x in (8, 22):
        f.vline(x, 23, 27, TIMBER[4])
        f.vline(x + 1, 23, 27, TIMBER[4])
    for y in range(16, 20):
        for x in range(3, 29):
            c = TIMBER[1]
            if y == 16:
                c = TIMBER[0]
            elif grain(x // 3, y, 8) == 0:
                c = TIMBER[2]
            f.put(x, y, c)
    f.hline(3, 28, 18, TIMBER[2])
    f.pts(TIMBER[1], (9, 18), (10, 18), (20, 18), (21, 18))
    plank(f, 3, 20, 28, 22, seed=5, base=3)
    for x in (5, 25):
        f.vline(x, 23, 29, TIMBER[2])
        f.vline(x + 1, 23, 29, TIMBER[3])
    f.hline(7, 24, 26, TIMBER[3])
    f.hline(7, 24, 25, TIMBER[2])


def brake(f, handle=(18, 11)):
    """The slatted bed on its blocks, the pivot post and the jaw, its free
    end at `handle`."""
    f.pts(TIMBER[4], (5, 15), (6, 15), (14, 15), (15, 15))
    f.hline(4, 16, 13, TIMBER[1])
    f.hline(4, 16, 14, TIMBER[3])
    for x in (7, 10, 13):                       # the gaps between the slats
        f.put(x, 13, TIMBER[4])
    f.vline(3, 9, 14, TIMBER[2])
    f.vline(4, 9, 12, TIMBER[3])
    f.put(3, 9, TIMBER[0])
    pts = line(4, 11, handle[0], handle[1])
    for x, y in pts:
        f.put(x, y + 1, TIMBER[3])
    for x, y in pts:
        f.put(x, y, TIMBER[0])
    f.put(handle[0], handle[1], TIMBER[1])
    f.put(4, 11, IRON[1])                       # the pivot pin


def board(f):
    """The scutching board: an upright with a notch cut in its near edge."""
    for y in range(4, 16):
        f.put(21, y, TIMBER[1])
        f.put(22, y, TIMBER[2] if grain(3, y // 2, 4) else TIMBER[3])
        f.put(23, y, TIMBER[3])
    f.hline(21, 23, 4, TIMBER[0])
    for y in (7, 8):
        f.px.pop((21, y), None)
        f.put(22, y, TIMBER[4])
    f.hline(20, 24, 15, TIMBER[4])


def swingle_resting(f):
    f.hline(13, 18, 17, TIMBER[0])
    f.hline(13, 18, 18, TIMBER[3])
    f.pts(TIMBER[4], (19, 17), (20, 17))


def comb(f):
    for x in (26, 28):
        f.vline(x, 11, 13, TOOTH[2])
        f.put(x, 10, TOOTH[0])
    f.vline(27, 12, 13, TOOTH[3])
    f.hline(25, 28, 14, TIMBER[1])
    f.hline(25, 28, 15, TIMBER[3])


def shive(f, step, x0, wide):
    """Shive under the bench, more of it as the work goes on."""
    for i in range(4 + step * 2):
        f.put(x0 + grain(i, step, 4) % wide, 28 + grain(i, 3, 6) % 2, SHIVE[grain(i, 1, 5) % 2])


def retted(f, step=None):
    """Wet stalks draped over the front edge."""
    for x in range(9, 18):
        foot = 24 + grain(x, 2, 3) % 3
        if step is not None:
            foot += (0, 1, 0, -1)[(step + x) % 4]
        for y in range(15, foot + 1):
            c = WET[1 + (x % 3 == 0)] if grain(x, y // 3, 2) else WET[3]
            if y <= 16:
                c = WET[0]
            f.put(x, y, c)
        f.put(x, foot, WET[3])
    if step is not None:
        for n, x in enumerate((10, 13, 16)):
            f.put(x, 27 + (step + n) % 3, DRIP)


def dried(f):
    """Dry stalks laid across the brake bed, under the jaw."""
    for y, (x0, x1) in ((11, (3, 18)), (12, (2, 19))):
        for x in range(x0, x1 + 1):
            g = grain(x, y, 6)
            f.put(x, y, DRY[0] if g == 9 else DRY[1] if g > 3 else DRY[2] if y == 11 else DRY[3])
    f.pts(DRY[2], (20, 12), (2, 11))


def broken(f, step=None):
    """A limp hank hung in the board's notch."""
    f.pts(DRY[1], (21, 7), (22, 7), (24, 8), (24, 9), (24, 10))
    f.put(21, 8, DRY[2])
    for i, x in enumerate((18, 19, 20)):
        foot = (13, 14, 14)[i] - (1 if step in (2,) else 0)
        for y in range(7 + (i == 0), foot + 1):
            c = DRY[(1, 0, 2)[i]] if grain(x, y, 5) > 2 else SHIVE[1]
            f.put(x, y, c)
        f.put(x, foot, DRY[3])


def swingle_stroke(f, step):
    """The swingle, edge on, scraping down the hank."""
    y = STROKE[step]
    f.vline(17, y, y + 5, TIMBER[0])
    f.vline(16, y, y + 5, TIMBER[2])
    f.put(16, y + 5, TIMBER[3])
    f.vline(17, y - 2, y - 1, TIMBER[4])
    f.pts(SHIVE[0], (15, 11 + step), (14, 8 + step * 2))
    f.put(18, 13 + (step % 2), SHIVE[1])


def scutched(f, pull=0, tow=0):
    """A clean hank laid in the comb, its tail over the bench end."""
    for y in (11, 12):
        for x in range(23 - pull, 30):
            g = grain(x + pull, y, 3)
            f.put(x, y, FIBRE[0] if g == 9 else FIBRE[1] if g > 2 else FIBRE[2])
    for x in (26, 28):                          # the teeth standing through it
        f.put(x, 11, TOOTH[1])
    for i, x in enumerate((29, 28)):
        foot = (21, 18)[i] + pull
        for y in range(12, foot + 1):
            f.put(x, y, FIBRE[1 + i] if grain(x, y - pull, 2) else FIBRE[3])
        f.put(x, foot, FIBRE[3])
    for i in range(tow):
        f.put(25 + i, 10, TOW[i % 2])


def hemp_bench(stage=0, step=None):
    """stage 0 is the empty bench; 1 to 4 a loaded bundle by its finished
    stages; with a step it is that stage being worked."""
    f = Frame()
    bench(f)
    if stage == 2:
        handle = LEVER[step] if step is not None else (18, 9)
        if step is not None:
            shive(f, step, 7, 9)
        dried(f)
        brake(f, handle)
        if step == 2:
            f.pts(SHIVE[0], (8, 15), (12, 16), (16, 15))
    else:
        brake(f)
    board(f)
    comb(f)
    if not (stage == 3 and step is not None):
        swingle_resting(f)
    if stage == 1:
        retted(f, step)
    elif stage == 3:
        broken(f, step)
        if step is not None:
            shive(f, step, 12, 8)
            swingle_stroke(f, step)
    elif stage == 4:
        if step is None:
            scutched(f)
        else:
            scutched(f, (0, 1, 2, 1)[step], step + 1)
    f.outline()
    return f


def states():
    """[(state, frames, delay)] in sheet order."""
    out = [('hemp_bench', [hemp_bench()], 0)]
    out += [('hemp_bench_%d' % s, [hemp_bench(s)], 0) for s in range(1, 5)]
    out += [('hemp_bench_%d_work' % s, [hemp_bench(s, i) for i in range(4)], 3) for s in range(1, 5)]
    return out


def build():
    frames = [fr for _, frs, _ in states() for fr in frs]
    for fr in frames:
        for (x, y) in fr.px:
            assert 1 <= x <= 30 and 1 <= y <= 30, (x, y)
    cols = int(len(frames) ** 0.5 + 0.999)
    rows = (len(frames) + cols - 1) // cols
    im = Image.new('RGBA', (cols * 32, rows * 32))
    for i, fr in enumerate(frames):
        im.paste(fr.image(), ((i % cols) * 32, (i // cols) * 32))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for name, frs, delay in states():
        text += 'state = "%s"\n\tdirs = 1\n\tframes = %d\n' % (name, len(frs))
        if len(frs) > 1:
            text += '\tdelay = %s\n' % ','.join([str(delay)] * len(frs))
    text += '# END DMI\n'
    return im, text


def write_dmi():
    im, text = build()
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    im.save(SHEET, 'PNG', pnginfo=meta, optimize=True)


def check():
    im, text = build()
    old = Image.open(SHEET)
    return old.info.get('Description') == text and old.convert('RGBA').tobytes() == im.tobytes()


def preview(path, scale=6):
    """Before, then every state: four frames enlarged and at actual size."""
    grounds = ((98, 122, 78, 255), (150, 118, 82, 255), (226, 232, 238, 255), (30, 38, 52, 255))
    ink, pad, label = (236, 236, 228), 6, 14
    cell = 32 * scale + pad
    rows = states()
    out = Image.new('RGBA', (pad + 4 * cell + 150, label + (len(rows) + 1) * (cell + label) + pad), (24, 24, 24, 255))
    dr = ImageDraw.Draw(out)

    def tile(im, bg, night=False):
        t = Image.new('RGBA', (32 * scale, 32 * scale), bg)
        t.alpha_composite(im.resize((32 * scale, 32 * scale), Image.NEAREST))
        if night:
            t.alpha_composite(Image.new('RGBA', t.size, (10, 14, 40, 90)))
        return t

    dr.text((pad, 1), 'before: the bench showed the empty drying rack', fill=ink)
    out.paste(tile(old_frame(), grounds[0]), (pad, label))
    out.paste(tile(old_frame(), grounds[1]), (pad + cell, label))
    y = label + cell
    for name, frs, delay in rows:
        dr.text((pad, y + 1), name + (' (%d frames of %d ds)' % (len(frs), delay) if len(frs) > 1 else ''), fill=ink)
        for i in range(4):
            fr = frs[i % len(frs)] if len(frs) > 1 else frs[0]
            out.paste(tile(fr.image(), grounds[0 if len(frs) > 1 else i], len(frs) == 1 and i == 3),
                      (pad + i * cell, y + label))
        for i, fr in enumerate(frs):
            small = Image.new('RGBA', (32, 32), grounds[0])
            small.alpha_composite(fr.image())
            out.paste(small.resize((64, 64), Image.NEAREST), (pad + 4 * cell + (i % 2) * 70, y + label + (i // 2) * 70))
        y += cell + label
    out.save(path)


if __name__ == '__main__':
    if '--check' in sys.argv:
        if not check():
            sys.exit('stale sheet: ' + str(SHEET))
        print('hemp bench sheet matches')
    else:
        write_dmi()
    if '--preview' in sys.argv:
        preview(sys.argv[sys.argv.index('--preview') + 1])
