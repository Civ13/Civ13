"""Original scripted 32px art for the hand and arm prostheses.

Every new pixel comes from the fixed palette and the character grids placed in
this file; there is no external, traced or generated artwork. Released under
Civ13's AGPL-3.0 licence. Run with Pillow from the repository root:

    python3 tests/sprites/create_prostheses.py [--check] [--preview sheet.png] [--worn sheet.png]

It appends to icons/mob/human_races/masks/prosthesis.dmi (32x32). The 19
states the sheet already held (the iron hook, the peg, wooden and metal legs
and feet, the mummy wrap) are read back from the sheet and written out again
pixel for pixel, in their old order and cells, with the `woodleg` hotspot;
OLD_SHA256 pins their pixels so a slip is caught. The new states follow:

Loose items (dirs = 1):
- hook_wood: a stone-age hook carved from wood alone - a dark carved socket
  cup for the stump, a cord lashing and a pale curved hardwood hook.
- arm_wood: a whole wooden arm - a leather harness loop over a carved shoulder
  cup, a strapped upper arm, a leather elbow hinge, a strapped forearm and the
  same pale wooden hook.
- arm_jointed: a modern jointed arm - a pale plastic shoulder socket, upper
  arm and forearm, a steel elbow joint with its pin, a steel wrist ring and an
  articulated hand with a thumb and four fingers with steel knuckles.

Worn overlays (dirs = 4 in DMI order SOUTH, NORTH, EAST, WEST), drawn without
an outline like the leg overlays, on the body of icons/mob/human_races/r_human.dmi:
- hook_wood_l, hook_wood_r: the wooden cuff over the wrist and the wooden hook
  in place of the hand, where hook_l and hook_r sit.
- arm_wood_l, arm_wood_r: shoulder cup, strapped wooden arm and hook, from the
  shoulder to the hand.
- arm_jointed_l, arm_jointed_r: plastic arm with the steel elbow and wrist and
  the articulated hand, from the shoulder to the hand.
- hand_jointed_l, hand_jointed_r: the steel wrist ring and articulated hand
  only.

_l is the patient's left side (the viewer's right when the patient faces
south), _r the right. Only the _l south and west views and the far-side sliver
are drawn; the rest are mirrors, as on the body: north is south mirrored about
x = 15, and the _r side views are the _l ones mirrored about x = 15.5. Facing
east the left arm is behind the torso, so only a sliver of the hand shows.

--check verifies the committed sheet against this script and the pinned old
states, --preview writes an 8x review sheet of the new states beside the iron
hook, --worn writes a 6x sheet of every new overlay on a plain body in all
four directions. To change the look, edit this script and rerun it; do not
hand-edit the DMI.
"""
import hashlib
import re
import sys
from pathlib import Path

from PIL import Image, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
S = 32
COLS = 8  # the sheet's old width, so the old states keep their cells
DMI = 'icons/mob/human_races/masks/prosthesis.dmi'
BODY = 'icons/mob/human_races/r_human.dmi'

# (state, dirs, extra metadata line) of the states this script must not touch
OLD = [
    ('hook_l', 4, ''), ('hook', 1, ''), ('woodleg_l', 4, ''), ('woodleg_r', 4, ''),
    ('woodleg', 1, '\thotspot = 12,16,1\n'), ('hook_r', 4, ''), ('pegleg', 1, ''),
    ('metalleg', 1, ''), ('pegleg_l', 4, ''), ('metalleg_l', 4, ''), ('pegleg_r', 4, ''),
    ('metalleg_r', 4, ''), ('woodfoot_r', 4, ''), ('woodfoot_l', 4, ''), ('metalfoot_l', 4, ''),
    ('woodfoot', 1, ''), ('metalfoot', 1, ''), ('mummy', 4, ''), ('metalfoot_r', 4, ''),
]
OLD_FRAMES = sum(d for _, d, _ in OLD)
# sha256 over the RGBA bytes of the old frames in sheet order
OLD_SHA256 = '649770b2f5ee50f8a199ad3dbc15913dfe715182c673c52319cadf965342f704'

PAL = {
    # the red-brown carved wood of the existing cuff and legs
    'a': '#461600', 'b': '#702400', 'c': '#a53500', 'd': '#bb3c00', 'e': '#ce4200',
    # pale hardwood of the carved hook
    'r': '#7d4c1e', 'q': '#a87232', 'p': '#cb9648', 't': '#e3b76a',
    # leather straps and hinge, cord lashing
    's': '#3a281b', 'S': '#5b4130', 'l': '#cdb680', 'L': '#9a8552',
    # pale prosthesis plastic
    'k': '#8d8779', 'f': '#b3ad9d', 'K': '#d5d0c1', 'h': '#efebdf',
    # steel joints, in the greys of the iron hook and metal leg
    'o': '#363838', 'j': '#5f5f66', 'm': '#808089', 'M': '#aaaab0',
}


def grid(x0, y0, rows, im=None):
    """Place a character grid with its top-left cell at (x0, y0); '.' is clear."""
    im = im or Image.new('RGBA', (S, S))
    for dy, row in enumerate(rows):
        for dx, ch in enumerate(row):
            if ch != '.':
                im.putpixel((x0 + dx, y0 + dy), tuple(bytes.fromhex(PAL[ch][1:])) + (255,))
    return im


def mirror(im, axis2):
    """Mirror left-right so that x maps to axis2 - x (30: front views, 31: side views)."""
    out = Image.new('RGBA', (S, S))
    for y in range(S):
        for x in range(S):
            px = im.getpixel((x, y))
            if px[3] and 0 <= axis2 - x < S:
                out.putpixel((axis2 - x, y), px)
    return out


# ---------------------------------------------------------------- loose items
def item_hook_wood():
    return grid(10, 6, [
        '...a....a...',
        '...ba..ab...',
        '...bcaabc...',
        '...bcddcb...',
        '...bdedcb...',
        '....cddb....',
        '....lLlL....',
        '....LlLl....',
        '.....tpq....',
        '.....tpqr...',
        '......tpqr..',
        '.......pqr..',
        '.......pqr..',
        '.t.....pqr..',
        '.tp....pqr..',
        '.pqp..tpqr..',
        '.rpqttpqr...',
        '..rqppqr....',
        '...rqqr.....',
        '....rr......',
    ])


def item_arm_wood():
    return grid(9, 1, [
        '....sSSSs.....',
        '...s.....s....',
        '...s.....s....',
        '..abbbbbbba...',
        '..bcdeddccb...',
        '..bcdedddcb...',
        '...bcdedcb....',
        '....cdedb.....',
        '....cdedb.....',
        '....SsSsS.....',
        '....cdedb.....',
        '....cdedb.....',
        '....cdedb.....',
        '...sSSlSSs....',
        '....sSSSs.....',
        '....cdedb.....',
        '.....cdedb....',
        '.....SsSsS....',
        '.....cdedb....',
        '......cdb.....',
        '......lLl.....',
        '......LlL.....',
        '.......tpq....',
        '.......tpqr...',
        '.t......pqr...',
        '.tp.....pqr...',
        '.pqp...tpqr...',
        '.rpqttppqr....',
        '..rqppqqr.....',
        '...rrrrr......',
    ])


def item_arm_jointed():
    return grid(9, 1, [
        '.....hhhh.....',
        '...hhKKKKf....',
        '..hKKKKKKKf...',
        '..hKKKKKKKfk..',
        '..hKKKKKKfk...',
        '...hKKKKKfk...',
        '....hKKKfk....',
        '....hKKKfk....',
        '....hKKKfk....',
        '....hKKKfk....',
        '....jmMMmj....',
        '...jmMoMMmj...',
        '....jmMMmj....',
        '....hKKKfk....',
        '....hKKKfk....',
        '....hKKKfk....',
        '....hKKKfk....',
        '.....hKKfk....',
        '.....hKKfk....',
        '.....jMMmj....',
        '....hKKKKKf...',
        '..h.hKKKKKfk..',
        '.hKmhKKKKKfk..',
        '.hf.m.m.m.m...',
        '.jf.K.K.K.f...',
        '..k.K.K.K.f...',
        '....m.m.m.k...',
        '....K.K.f.....',
        '....f.f.k.....',
    ])


# ------------------------------------------------- worn pieces, patient's left
# South view: the arm is columns 20-23 (shoulder at 20,11), the hand rows 18-21.
HOOK_S = (20, 16, [
    '.bcb',
    '.cdb',
    '..lL',
    '..pq',
    't..q',
    'pqqr',
])
HOOK_W = (16, 16, [
    '.bccb',
    '.cddb',
    '..lL.',
    't..pq',
    'p..qr',
    '.pqr.',
])
HOOK_FAR = (20, 18, [
    '.q',
    '.q',
    'r.',
])
WOOD_ARM_S = (20, 11, [
    'b...',
    'cb..',
    'dcb.',
    'sSs.',
    'cedb',
    '.cdb',
    '.sSs',
])
WOOD_ARM_W = (16, 11, [
    '.bcb.',
    '.cddb',
    '.cedb',
    '.sSSs',
    '.cedb',
    '.cedb',
    '.sSSs',
])
HAND_S = (20, 17, [
    '.jMm',
    'hKKf',
    'hKKf',
    'KmKm',
    '.Kf.',
])
HAND_W = (16, 17, [
    '.jMMj',
    'hKKf.',
    'hKKf.',
    'mKmK.',
    '.fK..',
])
HAND_FAR = (20, 18, [
    'm',
    'K',
    'f',
])
JOINT_ARM_S = (20, 11, [
    'h...',
    'hK..',
    'hKf.',
    'hKf.',
    'jMom',
    '.hKf',
])
JOINT_ARM_W = (16, 11, [
    '.hKf.',
    '.hKKf',
    '.hKKf',
    '.hKKf',
    '.jMoj',
    '.hKKf',
])


def stack(*parts):
    im = Image.new('RGBA', (S, S))
    for part in parts:
        grid(*part, im=im)
    return im


def sides(name, south, west, far):
    """[(state, [S, N, E, W])] for the _l and _r overlays of one prosthesis."""
    north = mirror(south, 30)
    blank = Image.new('RGBA', (S, S))
    far = far or blank
    return [
        (name + '_l', [south, north, far, west]),
        (name + '_r', [north, south, mirror(west, 31), mirror(far, 31)]),
    ]


def new_states():
    """[(state, frames)] in sheet order; one frame is an item, four are S, N, E, W."""
    out = [('hook_wood', [item_hook_wood()])]
    out += sides('hook_wood', stack(HOOK_S), stack(HOOK_W), stack(HOOK_FAR))
    out += [('arm_wood', [item_arm_wood()])]
    out += sides('arm_wood', stack(WOOD_ARM_S, (20, 18, HOOK_S[2][2:])),
                 stack(WOOD_ARM_W, (16, 18, HOOK_W[2][2:])), stack(HOOK_FAR))
    out += [('arm_jointed', [item_arm_jointed()])]
    out += sides('arm_jointed', stack(JOINT_ARM_S, HAND_S), stack(JOINT_ARM_W, HAND_W), stack(HAND_FAR))
    out += sides('hand_jointed', stack(HAND_S), stack(HAND_W), stack(HAND_FAR))
    return out


# ------------------------------------------------------------------ the sheet
def read_states(rel):
    """{state: [frames]} of a DMI whose states all have frames = 1."""
    im = Image.open(ROOT / rel)
    text = im.info['Description']
    im = im.convert('RGBA')
    cols, out, i = im.width // S, {}, 0
    for name, dirs, frames in re.findall(r'state = "(.*?)"\n\tdirs = (\d+)\n\tframes = (\d+)', text):
        cells = []
        for _ in range(int(dirs) * int(frames)):
            x, y = (i % cols) * S, (i // cols) * S
            cells.append(im.crop((x, y, x + S, y + S)))
            i += 1
        out.setdefault(name, cells)
    return out


def old_states():
    """The 19 original states, read back from the committed sheet."""
    have = read_states(DMI)
    return [(name, have[name][:dirs]) for name, dirs, _ in OLD]


def old_digest(sts):
    h = hashlib.sha256()
    for _, frames in sts:
        for f in frames:
            h.update(f.tobytes())
    return h.hexdigest()


def write_sheet(path, old, new):
    frames = [f for _, frs in old + new for f in frs]
    sheet = Image.new('RGBA', (COLS * S, -(-len(frames) // COLS) * S))
    for i, f in enumerate(frames):
        sheet.paste(f, ((i % COLS) * S, (i // COLS) * S))
    extra = {name: line for name, _, line in OLD}
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for name, frs in old + new:
        text += 'state = "%s"\n\tdirs = %d\n\tframes = 1\n%s' % (name, len(frs), extra.get(name, ''))
    text += '# END DMI\n'
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    sheet.save(path, format='PNG', pnginfo=meta, optimize=True)


def preview(out, z=8, pad=10):
    """New states at 8x and 1x beside the iron hook; not a screenshot."""
    have = read_states(DMI)
    rows = []
    row = [('hook (old)', have['hook'][0])] + [('hook_l %s (old)' % d, f) for d, f in zip('SNEW', have['hook_l'])]
    rows.append(row)
    cur = None
    for name, frs in new_states():
        if len(frs) == 1:
            cur = [(name, frs[0])]
            rows.append(cur)
        elif name.endswith('_l') and cur is not None and len(cur) == 1:
            cur += [('%s %s' % (name, d), f) for d, f in zip('SNEW', frs)]
        else:
            rows.append([('%s %s' % (name, d), f) for d, f in zip('SNEW', frs)])
    cell_w, cell_h = S * z + pad, 16 + S * z + 4 + S + pad
    img = Image.new('RGBA', (pad + max(len(r) for r in rows) * cell_w, pad + len(rows) * cell_h), (58, 52, 46, 255))
    d = ImageDraw.Draw(img)
    for j, row in enumerate(rows):
        for i, (label, f) in enumerate(row):
            x, y = pad + i * cell_w, pad + j * cell_h
            d.text((x, y), label, fill=(235, 235, 220))
            d.rectangle((x, y + 16, x + S * z - 1, y + 15 + S * z), fill=(126, 124, 118, 255))
            img.alpha_composite(f.resize((S * z, S * z), Image.NEAREST), (x, y + 16))
            d.rectangle((x, y + 20 + S * z, x + S - 1, y + 19 + S * z + S), fill=(126, 124, 118, 255))
            img.alpha_composite(f, (x, y + 20 + S * z))
    img.save(out)


def body(direction, missing=()):
    """A plain male body from r_human.dmi without the named limb parts."""
    have = read_states(BODY)
    im = Image.new('RGBA', (S, S))
    for part in ('torso', 'groin', 'head', 'r_leg', 'l_leg', 'r_foot', 'l_foot',
                 'r_arm', 'l_arm', 'r_hand', 'l_hand'):
        if part not in missing:
            im.alpha_composite(have[part + '_m'][direction])
    return im


def worn(out, z=6, pad=10):
    """Every new overlay on a plain body, S N E W; the lost limb is not drawn."""
    have = read_states(DMI)
    lost = {'hook': ('{}_hand',), 'hook_wood': ('{}_hand',), 'hand_jointed': ('{}_hand',),
            'arm_wood': ('{}_arm', '{}_hand'), 'arm_jointed': ('{}_arm', '{}_hand')}
    rows = [('hook_l', have['hook_l']), ('hook_r', have['hook_r'])]
    rows += [(n, f) for n, f in new_states() if len(f) == 4]
    cell_w, cell_h = S * z + pad, 16 + S * z + pad
    img = Image.new('RGBA', (pad + 4 * cell_w * 2, pad + -(-len(rows) // 2) * cell_h), (58, 52, 46, 255))
    d = ImageDraw.Draw(img)
    for j, (name, frs) in enumerate(rows):
        kind, side = name[:-2], name[-1]
        for i, f in enumerate(frs):
            x, y = pad + ((j % 2) * 4 + i) * cell_w, pad + (j // 2) * cell_h
            d.text((x, y), '%s %s' % (name, 'SNEW'[i]), fill=(235, 235, 220))
            d.rectangle((x, y + 16, x + S * z - 1, y + 15 + S * z), fill=(126, 124, 118, 255))
            man = body(i, [p.format(side) for p in lost[kind]])
            man.alpha_composite(f)
            img.alpha_composite(man.resize((S * z, S * z), Image.NEAREST), (x, y + 16))
    img.save(out)


def check():
    """The committed sheet must be the pinned old states plus what this script draws."""
    import tempfile
    old = old_states()
    pinned = old_digest(old) == OLD_SHA256
    with tempfile.TemporaryDirectory() as tmp:
        fresh = Path(tmp) / 'fresh.dmi'
        write_sheet(fresh, old, new_states())
        a, b = Image.open(fresh), Image.open(ROOT / DMI)
        same = (a.info.get('Description') == b.info.get('Description')
                and a.size == b.size
                and a.convert('RGBA').tobytes() == b.convert('RGBA').tobytes())
    if not pinned:
        print('%s: the original states differ from the pinned pixels' % DMI)
    print('%s: %s' % (DMI, 'ok' if same and pinned else 'differs from create_prostheses.py'))
    return 0 if same and pinned else 1


if __name__ == '__main__':
    if '--check' in sys.argv:
        sys.exit(check())
    originals = old_states()
    if old_digest(originals) != OLD_SHA256:
        sys.exit('%s: the original states differ from the pinned pixels; not writing' % DMI)
    write_sheet(ROOT / DMI, originals, new_states())
    if '--preview' in sys.argv:
        preview(sys.argv[sys.argv.index('--preview') + 1])
    if '--worn' in sys.argv:
        worn(sys.argv[sys.argv.index('--worn') + 1])
