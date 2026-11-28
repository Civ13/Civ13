"""Original scripted 32px art for the 1960s-70s office fax machine (telecopier).

Every pixel comes from the fixed palette and the rectangles and points placed
in this file; there is no external, traced or generated artwork. Released
under Civ13's AGPL-3.0 licence. Run with Pillow from the repository root:

    python3 tests/sprites/create_fax_machine.py [--preview sheet.png]

It writes icons/obj/fax_machine.dmi (32x32, dirs = 1) with these states:

- fax: boxy beige case seen from the front and above, a black telephone
  handset lying in the acoustic coupler cups on the left, a smoked drum
  window and an empty sheet feed slot on the right, and a grey control strip
  on the front with an unlit lamp, two buttons and the exit slot.
- fax_paper: the same machine with a stack of blank sheets standing in the
  feed slot at the back.
- fax_sending: 4 frames, delay 2 each. A written sheet sinks into the feed
  slot while the lamp blinks green.
- fax_receiving: 4 frames, delay 2 each. Blank sheets stay in the feed slot,
  a printed sheet slides out of the exit slot at the front and the lamp
  blinks amber.

--preview draws this sheet together with the telex states of create_telex.py,
whose canvas, DMI writer and preview this file shares. To change the look,
edit this script and rerun it; do not hand-edit the DMI.
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import create_telex  # noqa: E402  shared canvas, DMI writer and preview
from create_telex import ROOT, Canvas, preview, write_sheet  # noqa: E402

DMI = 'icons/obj/fax_machine.dmi'

PAL = {
    'outline': '#2e2a20',
    'b_hi': '#efe6cb', 'b_top': '#d8cdac', 'b_front': '#b9ad8b', 'b_shade': '#94896a',
    'panel': '#6c6c68', 'panel_hi': '#8e8e89', 'panel_dk': '#474744',
    'slot': '#17171a',
    'smoke': '#3d444a', 'smoke_hi': '#69737b',
    'cup': '#55504a', 'cup_dk': '#2c2925',
    'set': '#232327', 'set_hi': '#54545e', 'cord': '#34343a',
    'paper': '#ffffff', 'paper_sh': '#e7e6e6', 'paper_dk': '#b9b8b2', 'paper_edge': '#8c8b84',
    'ink': '#5b5b60',
    'btn': '#d9d4c4', 'btn_red': '#a8382c',
    'lamp_off': '#3c4038', 'green': '#4dff5a', 'green_dk': '#1f8a2c',
    'amber': '#ffb52e', 'amber_dk': '#a3660c',
}


def body(c, lamp='lamp_off'):
    # ---- case: top face, then front face
    c.rect(3, 9, 28, 27, 'outline')
    c.rect(4, 10, 27, 19, 'b_top')
    c.rect(4, 10, 27, 10, 'b_hi')
    c.rect(4, 20, 27, 26, 'b_front')
    c.rect(4, 20, 27, 20, 'b_shade')
    c.rect(4, 26, 27, 26, 'b_shade')
    c.rect(27, 11, 27, 26, 'b_shade')
    c.clear((3, 9), (28, 9), (3, 27), (28, 27))
    c.pts('outline', (4, 10), (27, 10), (4, 26), (27, 26))
    # seam between the coupler side and the document side
    c.rect(12, 11, 12, 19, 'b_shade')
    # ---- acoustic coupler: two rubber cups with the handset lying in them
    for y in (11, 16):
        c.rect(5, y, 10, y + 3, 'cup_dk')
        c.rect(6, y, 9, y + 3, 'cup')
    c.rect(6, 10, 9, 19, 'set')
    c.rect(5, 11, 10, 13, 'set')              # earpiece
    c.rect(5, 16, 10, 18, 'set')              # mouthpiece
    c.rect(7, 14, 8, 15, 'set')
    c.pts('b_top', (6, 14), (6, 15), (9, 14), (9, 15), (6, 10), (9, 10), (6, 19), (9, 19))
    c.pts('set_hi', (6, 11), (7, 11), (7, 12), (7, 13), (7, 14), (7, 15), (7, 16), (6, 16))
    c.pts('cord', (8, 20), (8, 21), (7, 22), (7, 23), (8, 24))   # coiled cord
    # ---- document side: feed slot at the back, smoked drum window, vents
    c.rect(14, 11, 25, 11, 'slot')
    c.rect(14, 12, 25, 12, 'b_shade')
    c.rect(14, 14, 25, 16, 'smoke')
    c.rect(15, 14, 24, 14, 'smoke_hi')
    c.pts('slot', (14, 16), (25, 16))
    c.pts('b_shade', (15, 18), (17, 18), (19, 18), (21, 18), (23, 18))
    # ---- control strip on the front: lamp, buttons, exit slot
    c.rect(13, 21, 26, 24, 'panel')
    c.rect(13, 21, 26, 21, 'panel_hi')
    c.rect(13, 24, 26, 24, 'panel_dk')
    c.px(14, 22, lamp)
    c.px(14, 23, {'green': 'green_dk', 'amber': 'amber_dk'}.get(lamp, 'panel_dk'))
    c.pts('btn', (16, 22))
    c.pts('btn_red', (16, 23))
    c.rect(18, 23, 25, 23, 'slot')


def tray_stack(c):
    """Blank sheets standing in the feed slot."""
    c.rect(14, 4, 25, 11, 'paper_edge')
    c.rect(15, 5, 24, 11, 'paper')
    c.rect(15, 5, 24, 5, 'paper_sh')
    c.rect(24, 6, 24, 11, 'paper_dk')
    c.rect(15, 11, 24, 11, 'paper_sh')
    c.clear((14, 4))
    c.px(15, 5, 'paper_edge')


def feeding_sheet(c, top):
    """A written sheet in the feed slot with its top edge at row top."""
    c.rect(15, top, 24, 11, 'paper_edge')
    c.rect(16, top + 1, 23, 11, 'paper')
    c.rect(16, 11, 23, 11, 'paper_sh')
    for k, y in enumerate(range(top + 2, 11, 2)):
        c.rect(17, y, 22 - (k % 3 == 1) * 2, y, 'ink')


def exiting_sheet(c, bottom):
    """A printed sheet sliding out of the exit slot down to row bottom."""
    c.rect(18, 23, 25, bottom, 'paper_edge')
    c.rect(19, 23, 24, bottom - 1, 'paper')
    c.rect(19, 23, 24, 23, 'paper_dk')
    for k, y in enumerate(range(bottom - 2, 24, -2)):
        c.rect(20, y, 23 - (k % 3 == 1) * 2, y, 'ink')


def frame(paper=False, send=None, receive=None):
    c = Canvas(PAL)
    step = send if send is not None else receive
    lamp = 'lamp_off'
    if step is not None and step % 2 == 0:
        lamp = 'green' if send is not None else 'amber'
    body(c, lamp)
    if paper:
        tray_stack(c)
    if send is not None:
        feeding_sheet(c, 2 + send * 2)
    if receive is not None:
        exiting_sheet(c, 26 + receive * 2 - (receive == 3))
    return c.im


def states():
    """[(state, frames, delay)] in sheet order."""
    return [
        ('fax', [frame()], 0),
        ('fax_paper', [frame(paper=True)], 0),
        ('fax_sending', [frame(send=i) for i in range(4)], 2),
        ('fax_receiving', [frame(paper=True, receive=i) for i in range(4)], 2),
    ]


if __name__ == '__main__':
    write_sheet(ROOT / DMI, states())
    if '--preview' in sys.argv:
        preview([(create_telex.DMI, create_telex.states()), (DMI, states())],
                sys.argv[sys.argv.index('--preview') + 1])
