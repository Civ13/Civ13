"""Original scripted 32px art for the bedside patient monitor.

Every pixel comes from the fixed palette and the rectangles and points placed
in this file; there is no external, traced or generated artwork. Released
under Civ13's AGPL-3.0 licence. Run with Pillow from the repository root:

    python3 tests/sprites/create_patient_monitor.py [--check] [--preview sheet.png]

It writes icons/obj/patient_monitor.dmi (32x32, dirs = 1) with these states:

- monitor_off: a cream vital-signs monitor on a steel pole with a wheeled
  roll-stand base, seen from the front; screen dark, lamp unlit, a patient
  lead looped over the hook under the case.
- monitor_on: 4 frames, delay 2 each. A green heartbeat trace and a cyan
  breathing line scroll right to left 3px a frame (the 12px screen holds one
  whole beat, so the loop is seamless); the lamp is steady green.
- monitor_alarm: 2 frames, delay 3 each. A flat red line; the lamp and the
  red glow on the case around it blink on and off.

--check verifies the committed sheet against this script, --preview writes an
8x review sheet of every frame side by side. To change the look, edit this
script and rerun it; do not hand-edit the DMI. The canvas and DMI writer are
shared with create_telex.py.
"""
import sys
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from create_telex import ROOT, S, Canvas, write_sheet  # noqa: E402

DMI = 'icons/obj/patient_monitor.dmi'

PAL = {
    'outline': '#23262a',
    'c_hi': '#f1eee0', 'c_front': '#d3d0c0', 'c_shade': '#a9a696', 'c_dark': '#7f7d70',
    'bezel': '#34383c', 'bezel_hi': '#565c61',
    'scr': '#0b1410', 'scr_glint': '#1c2a24', 'scr_lit': '#0d1f16', 'scr_alarm': '#200c0c',
    'grid': '#143524',
    'ecg': '#4dff5a', 'ecg_dk': '#1f8a2c',
    'resp': '#45d7ee',
    'flat': '#ff3b30', 'flat_dk': '#8f1d18',
    'lamp_off': '#4a4f48', 'lamp_green': '#4dff5a',
    'lamp_red': '#ff3b30', 'lamp_red_hi': '#ffb0a6', 'lamp_red_off': '#5e1d19',
    'glow': '#e3a394',
    'knob': '#2c2f33', 'knob_hi': '#6f757b',
    'btn': '#5d7f9a', 'btn2': '#b9853a',
    'steel': '#a7abaf', 'steel_hi': '#d6d9db', 'steel_dk': '#6b6f73',
    'wheel': '#1c1d20', 'wheel_hi': '#4c4f55',
    'cable': '#4a4640', 'clip': '#b33a30',
}

# screen interior: 12 columns x 9 rows
SX0, SX1, SY0, SY1 = 9, 20, 6, 14
# one heartbeat per 12 columns (rows on the canvas): P bump, QRS spike, T bump
ECG = [10, 10, 9, 10, 10, 11, 7, 11, 10, 9, 9, 10]
# one slow breath per 12 columns
RESP = [12, 13, 13, 14, 14, 14, 14, 14, 14, 13, 13, 12]


def stand(c):
    # ---- pole with its mounting bracket under the case
    c.rect(14, 19, 17, 26, 'outline')
    c.rect(15, 19, 15, 26, 'steel')
    c.rect(16, 19, 16, 26, 'steel_dk')
    c.pts('steel_hi', (15, 21), (15, 22), (15, 23))
    c.rect(12, 19, 19, 20, 'outline')
    c.rect(13, 19, 18, 19, 'steel_dk')
    # ---- roll-stand base: cross bar, a leg toward the viewer, three casters
    c.rect(6, 26, 25, 28, 'outline')
    c.rect(7, 27, 24, 27, 'steel')
    c.rect(7, 27, 12, 27, 'steel_hi')
    c.rect(20, 27, 24, 27, 'steel_dk')
    c.rect(13, 25, 18, 28, 'outline')          # hub
    c.rect(14, 26, 17, 27, 'steel')
    c.pts('steel_hi', (14, 26), (15, 26))
    c.pts('steel_dk', (17, 27), (16, 27))
    c.rect(14, 28, 17, 30, 'outline')          # front leg and its caster
    c.rect(15, 28, 16, 28, 'steel_dk')
    c.rect(15, 29, 16, 30, 'wheel')
    c.px(15, 29, 'wheel_hi')
    for x in (6, 23):                          # side casters
        c.rect(x, 28, x + 2, 30, 'outline')
        c.rect(x, 29, x + 2, 30, 'wheel')
        c.px(x + 1, 29, 'wheel_hi')
    c.clear((6, 26), (25, 26), (6, 30), (8, 30), (23, 30), (25, 30), (14, 30), (17, 30))
    # ---- hook on the pole with the patient lead looped over it
    c.pts('steel_dk', (18, 23), (19, 23), (20, 22))
    c.pts('cable', (10, 19), (10, 20), (9, 21), (9, 22), (9, 23), (10, 24), (11, 24),
          (12, 23), (12, 22), (11, 21))
    c.px(11, 20, 'clip')


def case(c, screen, lamp):
    c.rect(6, 2, 25, 18, 'outline')
    c.rect(7, 3, 24, 17, 'c_front')
    c.rect(7, 3, 24, 3, 'c_hi')
    c.rect(7, 4, 7, 16, 'c_hi')
    c.rect(24, 4, 24, 17, 'c_shade')
    c.rect(7, 17, 24, 17, 'c_shade')
    c.rect(8, 16, 23, 16, 'c_shade')
    c.px(24, 17, 'c_dark')
    c.clear((6, 2), (25, 2), (6, 18), (25, 18))
    c.pts('outline', (7, 3), (24, 3), (7, 17), (24, 17))
    # carry handle on top
    c.rect(12, 1, 19, 1, 'outline')
    c.pts('outline', (12, 2), (19, 2))
    c.rect(13, 2, 18, 2, 'c_dark')
    c.clear((13, 2), (14, 2), (15, 2), (16, 2), (17, 2), (18, 2))
    c.rect(13, 2, 18, 2, 'outline')
    c.rect(13, 1, 18, 1, 'c_shade')
    c.rect(12, 0, 19, 0, 'outline')
    c.clear((12, 0), (19, 0))
    # screen bezel and glass
    c.rect(8, 5, 21, 15, 'bezel')
    c.rect(8, 5, 21, 5, 'bezel_hi')
    c.rect(SX0, SY0, SX1, SY1, screen)
    # control column: lamp, knob, two buttons, speaker slots
    c.rect(22, 5, 23, 6, lamp)
    c.rect(22, 9, 23, 10, 'knob')
    c.px(22, 9, 'knob_hi')
    c.px(22, 12, 'btn')
    c.px(23, 12, 'btn2')
    c.pts('c_dark', (22, 14), (23, 14), (22, 15), (23, 15))


def trace(c, row_of, shift, colour, dim=None):
    """Draw a scrolling line, joining neighbouring columns vertically."""
    prev = None
    for i in range(SX1 - SX0 + 1):
        y = row_of[(i + shift) % len(row_of)]
        if prev is not None and abs(y - prev) > 1:
            for yy in range(min(y, prev) + 1, max(y, prev)):
                c.px(SX0 + i, yy, dim or colour)
        c.px(SX0 + i, y, colour)
        prev = y


def frame(mode='off', step=0):
    c = Canvas(PAL)
    stand(c)
    if mode == 'off':
        case(c, 'scr', 'lamp_off')
        c.pts('scr_glint', (10, 7), (11, 7), (10, 8), (12, 7))
    elif mode == 'on':
        case(c, 'scr_lit', 'lamp_green')
        for x in range(SX0 + 1, SX1, 4):       # faint graticule dots
            c.pts('grid', (x, 8), (x, 12))
        trace(c, RESP, step * 3, 'resp')
        trace(c, ECG, step * 3, 'ecg', 'ecg_dk')
    else:
        lit = step % 2 == 0
        case(c, 'scr_alarm', 'lamp_red' if lit else 'lamp_red_off')
        c.rect(SX0, 10, SX1, 10, 'flat' if lit else 'flat_dk')
        if lit:
            c.px(22, 5, 'lamp_red_hi')
            c.pts('glow', (22, 4), (23, 4), (22, 7), (23, 7), (24, 5), (24, 6))
    return c.im


def states():
    """[(state, frames, delay)] in sheet order."""
    return [
        ('monitor_off', [frame('off')], 0),
        ('monitor_on', [frame('on', i) for i in range(4)], 2),
        ('monitor_alarm', [frame('alarm', i) for i in range(2)], 3),
    ]


def preview(out, z=8, pad=8):
    """Every frame at 8x side by side on a floor-grey ground; not a screenshot."""
    frames = [f for _, frs, _ in states() for f in frs]
    img = Image.new('RGBA', (pad + len(frames) * (S * z + pad), S * z + 2 * pad), (58, 52, 46, 255))
    for i, f in enumerate(frames):
        x = pad + i * (S * z + pad)
        img.paste((126, 124, 118, 255), (x, pad, x + S * z, pad + S * z))
        img.alpha_composite(f.resize((S * z, S * z), Image.NEAREST), (x, pad))
    img.save(out)


def check():
    """The committed sheet must be exactly what this script draws."""
    import tempfile
    with tempfile.TemporaryDirectory() as tmp:
        fresh = Path(tmp) / 'fresh.dmi'
        write_sheet(fresh, states())
        a, b = Image.open(fresh), Image.open(ROOT / DMI)
        same = (a.info.get('Description') == b.info.get('Description')
                and a.size == b.size
                and a.convert('RGBA').tobytes() == b.convert('RGBA').tobytes())
    print('%s: %s' % (DMI, 'ok' if same else 'differs from create_patient_monitor.py'))
    return 0 if same else 1


if __name__ == '__main__':
    if '--check' in sys.argv:
        sys.exit(check())
    write_sheet(ROOT / DMI, states())
    if '--preview' in sys.argv:
        preview(sys.argv[sys.argv.index('--preview') + 1])
