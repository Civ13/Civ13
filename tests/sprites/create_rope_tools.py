"""The flax comb and the hand ropewalk in icons/obj/rope_tools.dmi.

Both used to borrow the empty drying rack of icons/obj/structures.dmi. Every
pixel here is placed by this script from a fixed palette (Pillow only); no
external or generated artwork.

- `flax_comb`: a hackling bench seen a little from above - a plank top on
  four legs carrying a coarse hackle (a block of tall iron teeth) and a fine
  one beside it. `flax_comb_loaded` has a hank of rotted flax lying in the
  coarse teeth with its tail over the bench end. `flax_comb_use` (4 frames of
  3 ds) draws the hank back and forth through the teeth while tow gathers on
  them and shive drops under the bench.
- `ropewalk`: the two ends of a rope-making frame seen from the side. On the
  left the jack, an upright board with four iron hooks and a crank; on the
  right the traveller, a post with one swivel hook on a sledge, hauled back
  by a hanging stone so the work stays taut. `ropewalk_loaded` strings four
  yarns from the hooks to the swivel. `ropewalk_twisted` shows them twisted
  hard, with the grooved wooden top set in at the traveller ready to lay.
  `ropewalk_twist` and `ropewalk_lay` (4 frames of 3 ds each) are the two
  working loops: the crank goes round and the twist runs along the strands,
  and in the second the top stands mid-way with laid rope behind it.

Every state keeps 1px clear on each side of the tile. `--check` verifies the
committed sheet, `--preview <png>` writes a before and after review sheet.
To change the look, edit this script and rerun it; do not hand-edit the DMI.
Released under Civ13 AGPL-3.0.
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_clay_lime_fire import OUT, TIMBER, IRON, STONE, Frame, grain, plank  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/rope_tools.dmi'
OLD_SHEET = ROOT / 'icons/obj/structures.dmi'
OLD_STATE = 'drying_rack_empty'

# rotted flax: glint, light, mid, shade, deep
FLAX = [(206, 190, 128), (176, 160, 100), (142, 128, 76), (108, 96, 56), (78, 68, 40)]
# tow caught on the teeth, and the shive that falls out
TOW = [(232, 222, 180), (204, 192, 148)]
SHIVE = [(150, 132, 84), (116, 100, 62)]
# spun yarn: light, mid, shade
YARN = [(214, 196, 146), (178, 158, 108), (132, 114, 74)]
# iron teeth: tip glint, lit, body, shade
TOOTH = [(196, 200, 210), IRON[0], IRON[1], IRON[2]]


def line(x0, y0, x1, y1):
    """The pixels of a straight line, end points included."""
    pts, dx, dy = [], abs(x1 - x0), -abs(y1 - y0)
    sx, sy = (1 if x0 < x1 else -1), (1 if y0 < y1 else -1)
    err = dx + dy
    while True:
        pts.append((x0, y0))
        if (x0, y0) == (x1, y1):
            return pts
        e2 = 2 * err
        if e2 >= dy:
            err += dy
            x0 += sx
        if e2 <= dx:
            err += dx
            y0 += sy


# ------------------------------------------------------------ flax comb --

def hackle(f, x0, x1, top, foot, fine=False):
    """A hackle: a block on the bench with a bed of upright iron teeth."""
    # the back row, lower and in shade, so the front tips stand clear
    for x in range(x0 + 1, x1, 1 if fine else 2):
        f.vline(x, top + (2 if fine else 3), foot - 1, TOOTH[3])
    # the front row, each tooth a spike with a bright tip
    for x in range(x0, x1 + 1, 2):
        f.vline(x, top + 1, foot - 1, TOOTH[2])
        f.put(x, top, TOOTH[0])
        f.put(x, top + 1, TOOTH[1])
        f.put(x, top + 2, TOOTH[1])
    # the block they are driven into, bound with an iron strap
    f.hline(x0 - 1, x1 + 1, foot, TIMBER[0])
    f.hline(x0 - 1, x1 + 1, foot + 1, TIMBER[2])
    f.hline(x0 - 1, x1 + 1, foot + 2, TIMBER[3])
    f.put(x0 - 1, foot + 1, IRON[1])
    f.put(x1 + 1, foot + 1, IRON[1])


def flax_comb(loaded=False, step=None):
    f = Frame()
    # back legs, in shade under the top
    for x in (8, 22):
        f.vline(x, 23, 27, TIMBER[4])
        f.vline(x + 1, 23, 27, TIMBER[4])
    # shive under the bench, more of it as the work goes on
    if step is not None:
        for i in range(5 + step * 2):
            x = 9 + grain(i, step, 4) + grain(i, 7, 2) % 6
            y = 28 + grain(i, 3, 6) % 2
            f.put(x, y, SHIVE[grain(i, 1, 5) % 2])
        fall = ((13, 24), (17, 26), (11, 26), (15, 25))[step]
        f.put(fall[0], fall[1], SHIVE[0])
        f.put(fall[0] + 4, (fall[1] - 22 + 3) % 5 + 23, SHIVE[1])
    # the top: the boards seen from above, then their front edge
    for y in range(16, 20):
        for x in range(3, 29):
            c = TIMBER[1]
            if y == 16:
                c = TIMBER[0]
            elif grain(x // 3, y, 8) == 0:
                c = TIMBER[2]
            f.put(x, y, c)
    f.hline(3, 28, 18, TIMBER[2])               # the seam between two boards
    f.pts(TIMBER[1], (9, 18), (10, 18), (20, 18), (21, 18))
    plank(f, 3, 20, 28, 22, seed=5, base=3)
    # front legs and the stretcher between them
    for x in (5, 25):
        f.vline(x, 23, 29, TIMBER[2])
        f.vline(x + 1, 23, 29, TIMBER[3])
    f.hline(7, 24, 26, TIMBER[3])
    f.hline(7, 24, 25, TIMBER[2])
    # the hackles
    hackle(f, 8, 16, 5, 14)
    hackle(f, 21, 25, 9, 14, fine=True)
    if loaded:
        hank(f, 0 if step is None else (0, 2, 3, 1)[step], step)
    f.outline()
    return f


def hank(f, pull, step):
    """A hank of rotted flax lying in the coarse teeth. `pull` is how far it
    has been drawn toward the worker, to the left."""
    # the body across the teeth
    for row, y in enumerate((8, 9, 10, 11)):
        x0, x1 = 5 - pull + (row == 0), 19 - pull - (row in (0, 3))
        for x in range(x0, x1 + 1):
            g = grain(x + pull, y, 3)
            c = FLAX[1] if row == 0 else FLAX[2] if row < 3 else FLAX[3]
            if g < 2:
                c = FLAX[min(4, row + 1)]
            elif g == 9 and row < 2:
                c = FLAX[0]
            f.put(x, y, c)
    # teeth standing up through it
    for x in range(8, 17, 2):
        if 5 - pull < x < 19 - pull:
            f.put(x, 9, TOOTH[1])
            f.put(x, 10, TOOTH[2])
    # the tail hanging over the bench end, longer the further it is pulled
    for i, x in enumerate((2, 3, 4)):
        foot = 15 + pull + (1, 3, 0)[i]
        for y in range(11, foot + 1):
            f.put(x, y, FLAX[(2, 1, 3)[i]] if grain(x, y - pull, 2) else FLAX[4])
        f.put(x, foot, FLAX[3])
    f.pts(FLAX[2], (3, 10), (4, 10), (4, 9))
    # tow building up on the teeth while it is worked
    if step is not None:
        for i in range(step + 1):
            x = 9 + i * 2
            f.put(x, 7, TOW[0])
            f.put(x + 1, 7, TOW[1])
        f.put(17 - pull // 2, 7, TOW[1])


# -------------------------------------------------------------- ropewalk --

HOOKS = (8, 12, 16, 20)         # heights of the four hooks on the jack
HOOK_X = 11                     # the tip of each hook
SWIVEL = (22, 14)               # the traveller's swivel hook
CRANK = ((4, 9), (2, 13), (4, 17), (6, 13))     # the handle, going round


def jack(f, turn=0):
    """The crank end: an upright board on a sill, four hooks and the crank."""
    # sill and brace
    plank(f, 2, 27, 12, 29, seed=2, base=2)
    for i, (x, y) in enumerate(line(11, 26, 9, 22)):
        f.put(x, y, TIMBER[3])
        f.put(x + 1, y, TIMBER[4])
    # the board
    for y in range(4, 27):
        f.put(6, y, TIMBER[1])
        f.put(7, y, TIMBER[2] if grain(1, y // 2, 6) else TIMBER[3])
        f.put(8, y, TIMBER[3])
    f.hline(6, 8, 4, TIMBER[0])
    # hooks: a shank through the board and a turned-up tip
    for y in HOOKS:
        f.put(9, y, IRON[1])
        f.put(10, y, IRON[0])
        f.put(HOOK_X, y, IRON[1])
        f.put(HOOK_X, y - 1, IRON[2])
        f.put(5, y, IRON[2])
    # the crank: a bar joining the four shanks behind the board, and its handle
    f.vline(5, 8, 20, IRON[1])
    hx, hy = CRANK[turn % 4]
    for x, y in line(5, 13, hx, hy)[1:]:
        f.put(x, y, IRON[0])
    f.put(hx, hy, TIMBER[0])
    f.put(hx, hy + 1, TIMBER[2])
    f.put(5, 13, TOOTH[0])


def traveller(f):
    """The movable end: a post with one swivel hook on a sledge, drawn back
    by a stone hung over the post."""
    plank(f, 20, 27, 29, 29, seed=4, base=2)
    f.put(20, 27, TIMBER[3])
    f.put(21, 26, TIMBER[3])                    # the sledge's turned-up runner
    for y in range(9, 27):
        f.put(24, y, TIMBER[1])
        f.put(25, y, TIMBER[2] if grain(2, y // 2, 9) else TIMBER[3])
        f.put(26, y, TIMBER[3])
    f.hline(24, 26, 9, TIMBER[0])
    for x, y in line(23, 26, 22, 24):
        f.put(x, y, TIMBER[3])
    # the swivel hook
    f.put(23, 14, IRON[0])
    f.put(22, 14, IRON[1])
    f.put(22, 13, IRON[2])
    f.put(27, 14, IRON[2])
    # the cord over the post and the stone on it
    f.put(27, 13, YARN[2])
    f.vline(28, 13, 17, YARN[2])
    f.rect(27, 18, 29, 22, STONE[2])
    f.hline(27, 29, 18, STONE[1])
    f.put(27, 18, STONE[0])
    f.hline(27, 29, 22, STONE[3])
    f.vline(29, 19, 21, STONE[3])
    f.put(28, 20, STONE[3])


def top_block(f, x, y):
    """The top: a grooved wooden cone the strands run through, point forward."""
    f.vline(x, y - 2, y + 2, TIMBER[0])
    f.vline(x + 1, y - 2, y + 2, TIMBER[2])
    f.vline(x + 2, y - 1, y + 1, TIMBER[2])
    f.put(x + 3, y, TIMBER[3])
    f.put(x, y - 1, TIMBER[4])
    f.put(x, y + 1, TIMBER[4])
    f.put(x + 1, y + 2, TIMBER[3])


def strands(f, to, twisted=False, phase=0):
    """Four yarns from the hooks to the point `to`."""
    for i, hy in enumerate(HOOKS):
        for n, (x, y) in enumerate(line(HOOK_X + 1, hy, to[0], to[1])):
            if twisted:
                c = YARN[0] if (n + phase + i) % 3 == 0 else YARN[2] if (n + phase + i) % 3 == 1 else YARN[1]
            else:
                c = YARN[0] if i < 2 else YARN[1]
            f.put(x, y, c)


def laid(f, x0, x1, y, phase=0):
    """Laid rope: two pixels thick, with the lay running slantwise."""
    for x in range(x0, x1 + 1):
        f.put(x, y, YARN[0] if (x + phase) % 3 else YARN[2])
        f.put(x, y + 1, YARN[1] if (x + phase + 1) % 3 else YARN[2])


def ropewalk(stage=None, step=None):
    """stage None is the bare frame, 0 four yarns, 1 twisted strands; with a
    step it is that stage being worked."""
    f = Frame()
    turn = 0 if step is None else step
    sx, sy = SWIVEL
    if stage == 0:
        strands(f, (sx - 1, sy), twisted=step is not None, phase=-turn)
    elif stage == 1 and step is None:
        strands(f, (sx - 4, sy), twisted=True)
        top_block(f, sx - 5, sy)
    elif stage == 1:
        at = 14 + (0, 1, 0, -1)[step]
        strands(f, (at, sy), twisted=True, phase=-turn)
        laid(f, at + 3, sx - 1, sy, phase=turn)
        top_block(f, at - 1, sy)
    jack(f, turn)
    traveller(f)
    f.outline()
    return f


# ------------------------------------------------------------- the sheet --

def states():
    """[(state, frames, delay)] in sheet order."""
    return [
        ('flax_comb', [flax_comb()], 0),
        ('flax_comb_loaded', [flax_comb(True)], 0),
        ('flax_comb_use', [flax_comb(True, i) for i in range(4)], 3),
        ('ropewalk', [ropewalk()], 0),
        ('ropewalk_loaded', [ropewalk(0)], 0),
        ('ropewalk_twisted', [ropewalk(1)], 0),
        ('ropewalk_twist', [ropewalk(0, i) for i in range(4)], 3),
        ('ropewalk_lay', [ropewalk(1, i) for i in range(4)], 3),
    ]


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


def old_frame():
    """The drying rack both tools used to show."""
    sheet = Image.open(OLD_SHEET)
    rgba = sheet.convert('RGBA')
    cols = rgba.size[0] // 32
    at, name, dirs, frames = 0, None, 1, 1
    for row in sheet.info['Description'].split('\n') + ['state = ""']:
        row = row.strip()
        if row.startswith('state = '):
            if name == OLD_STATE:
                return rgba.crop(((at % cols) * 32, (at // cols) * 32, (at % cols) * 32 + 32, (at // cols) * 32 + 32))
            if name is not None:
                at += dirs * frames
            name, dirs, frames = row[9:-1], 1, 1
        elif row.startswith('dirs = '):
            dirs = int(row[7:])
        elif row.startswith('frames = '):
            frames = int(row[9:])
    raise KeyError(OLD_STATE)


def preview(path, scale=6):
    """Before and after, then every frame on grass, planks, snow and at night."""
    grounds = ((98, 122, 78, 255), (150, 118, 82, 255), (226, 232, 238, 255), (30, 38, 52, 255))
    ink, pad, label = (236, 236, 228), 6, 14
    cell = 32 * scale + pad
    rows = states()
    out = Image.new('RGBA', (pad + 5 * cell + 150, label + (len(rows) + 1) * (cell + label) + pad), (24, 24, 24, 255))
    dr = ImageDraw.Draw(out)

    def tile(im, bg, night=False):
        t = Image.new('RGBA', (32 * scale, 32 * scale), bg)
        t.alpha_composite(im.resize((32 * scale, 32 * scale), Image.NEAREST))
        if night:
            t.alpha_composite(Image.new('RGBA', t.size, (10, 14, 40, 90)))
        return t

    dr.text((pad, 1), 'before: both tools showed the empty drying rack', fill=ink)
    out.paste(tile(old_frame(), grounds[0]), (pad, label))
    out.paste(tile(old_frame(), grounds[1]), (pad + cell, label))
    y = label + cell
    for name, frs, delay in rows:
        dr.text((pad, y + 1), name + (' (%d frames of %d ds)' % (len(frs), delay) if len(frs) > 1 else ''), fill=ink)
        for i in range(4):
            fr = frs[i % len(frs)] if len(frs) > 1 else frs[0]
            out.paste(tile(fr.image(), grounds[0 if len(frs) > 1 else i], len(frs) == 1 and i == 3),
                      (pad + i * cell, y + label))
        # actual size, for how it reads in play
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
        print('rope tools sheet matches')
    else:
        write_dmi()
    if '--preview' in sys.argv:
        preview(sys.argv[sys.argv.index('--preview') + 1])
