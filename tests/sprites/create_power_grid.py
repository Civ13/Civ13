"""Hand-placed 32px sprites for the AC/DC electricity grid in
icons/obj/power_grid.dmi: converters, transformers, protection devices and
distribution hardware, from 1890s cast iron and brass to modern grey cabinets.

Direction convention for the four-direction machines (`mg_set`,
`rotary_converter` and their `_on` states): the machine faces the way its
OUTPUT leaves. The INPUT terminal box - a closed black box with a dark cable
running off the tile edge - is on the BACK, opposite the facing direction; the
output is a pair of bare brass posts with copper leads on the FRONT. So facing
south the input box is at the top of the tile, facing east it is on the left.
East and west are side views, south and north look down the shaft from above.

States (1 direction unless noted):
  mg_set / mg_set_on (4 dirs; _on 4 frames): black motor and green generator
      coupled on one bed.
  rotary_converter / rotary_converter_on (4 dirs; _on 4 frames): one navy
      field frame, brass slip rings at the back, copper commutator in front.
  alternator / alternator_on (_on 4 frames): the belt-driven sibling of the
      `dynamo` in transmission.dmi - same bed, pulley and belt, but a closed
      oxide-red ribbed stator, brass slip rings and three terminal posts.
  step_up_transformer, substation, concrete_pole.
  fuse_box / fuse_box_blown, breaker / breaker_open / breaker_tripped,
  isolator / isolator_open.
  fuse_box_flush / _blown, breaker_flush / _open / _tripped,
  isolator_flush / _open: the same devices fixed to a wall with the feed
      cable hidden - no post, ground conduit, feet, legs or floor shadow;
      a backboard, wall lugs or a bolted rail instead.
  line_switch, time_switch, daylight_switch, each with _off, _flush and
  _flush_off: switches that sit in a cable run. The plain state is closed
      (amber pilot lit), _off is open (pilot dark). The line switch has one
      big handle on a brass dial plate (up = on, level to the right = off);
      the time switch a clock dial with a red and a blue tappet and a small
      lever under it; the daylight switch a clear dome over its cell and a
      relay window. Standing forms have one steel conduit to a floor flange;
      _flush forms hang on a timber pattress or steel wall lugs instead.
  mercury_arc_rectifier / _on (4 frames), synchroscope / _on (8 frames, the
      pointer turns and the lamps dim as it passes the top) / synchroscope_sync
      (pointer held at the top, lamps dark, green pilot lit).
  solid_state_rectifier / _on (blue stripe, "~ > ="), inverter / _on (orange
      stripe, "= > ~"), hvdc_station / _on (2 frames), grid_panel / _on.
  inductive_pad / inductive_pad_on (_on 2 frames): a flat charging pad on the
      floor, a two-turn coil marking on top that lights cyan and pulses.
  power_beam_transmitter / _on (4 dirs): a microwave dish on a short pedestal
      with its cabinet behind it, pointing the way it faces; _on lights the
      feed horn.
  rectenna / rectenna_on (4 dirs): a leaning frame of small dipoles over a
      mesh ground plane, its face toward its direction, junction box behind;
      _on lights the box's two green lamps.

Palette, outline and light (from the upper left) follow
create_transmission.py: the same cast iron, brass, copper, steel and timber.
The transformer tank greys are taken from icons/obj/powertransformer.dmi and
the concrete pole keeps the foot, crossarm height and insulator row of the
wooden `utility_pole` in power_distribution.dmi.

Every pixel is placed by this script from a fixed palette (Pillow only); no
external or generated artwork. Run it to reproduce the sheet; `--check`
verifies the committed sheet instead of writing it, `--preview <png>` writes a
labelled 4x review sheet on floor tiles (it includes the pylon from
create_power_pylon.py). Released under Civ13 AGPL-3.0.
"""
import math
import sys
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/power_grid.dmi'
COLS = 12                                  # frames per sheet row

OUT = (30, 22, 16, 255)
SHADOW = (20, 16, 12, 80)
TIMBER = [(186, 140, 90, 255), (156, 110, 66, 255), (124, 84, 48, 255), (92, 60, 34, 255), (62, 40, 24, 255)]
STEEL = [(206, 214, 226, 255), (160, 170, 186, 255), (104, 114, 132, 255)]
POLISH = (244, 248, 252, 255)
CAST = [(114, 116, 124, 255), (74, 76, 86, 255), (46, 48, 58, 255), (30, 30, 38, 255)]
BRASS = [(240, 206, 104, 255), (198, 154, 58, 255), (136, 98, 38, 255)]
COPPER = [(232, 150, 92, 255), (186, 100, 58, 255), (122, 60, 40, 255)]
LEATHER = [(150, 100, 76, 255), (112, 70, 54, 255), (78, 48, 40, 255), (48, 30, 26, 255)]
SPARK = [(255, 244, 170, 255), (176, 222, 255, 255)]
PIT = (40, 28, 20, 255)
# five-step paint ramps: highlight, light, mid, dark, deep
BLACK = [(120, 122, 130, 255), (84, 86, 96, 255), (58, 60, 70, 255), (40, 42, 50, 255), (28, 28, 36, 255)]
GREEN = [(104, 150, 118, 255), (78, 124, 96, 255), (42, 82, 64, 255), (30, 62, 50, 255), (24, 50, 42, 255)]
OXIDE = [(196, 104, 86, 255), (160, 70, 60, 255), (124, 46, 46, 255), (90, 34, 40, 255), (62, 24, 32, 255)]
NAVY = [(122, 144, 176, 255), (84, 106, 142, 255), (56, 74, 106, 255), (42, 56, 86, 255), (30, 40, 64, 255)]
# transformer tank grey, from powertransformer.dmi
TANK = [(159, 166, 166, 255), (145, 151, 151, 255), (129, 135, 135, 255), (97, 101, 101, 255), (71, 75, 75, 255)]
# modern cabinet enamel
CAB = [(218, 220, 218, 255), (194, 198, 198, 255), (166, 170, 174, 255), (128, 132, 138, 255), (92, 96, 104, 255)]
CONC = [(208, 204, 194, 255), (182, 178, 168, 255), (152, 148, 140, 255), (118, 114, 108, 255), (88, 86, 82, 255)]
GRAVEL = [(164, 160, 150, 255), (142, 138, 130, 255), (120, 116, 110, 255)]
PORC = [(251, 252, 253, 255), (217, 221, 225, 255), (154, 161, 168, 255)]
GLAZE = [(176, 106, 74, 255), (130, 68, 50, 255), (88, 44, 36, 255)]
SLATE = [(86, 90, 100, 255), (52, 54, 64, 255), (34, 36, 44, 255), (22, 22, 30, 255)]
CABLE = [(84, 84, 92, 255), (48, 48, 56, 255)]
WIRE = (43, 43, 43, 255)
RED = [(232, 70, 54, 255), (170, 40, 36, 255), (96, 30, 30, 255)]
LIME = [(120, 232, 110, 255), (52, 164, 70, 255), (26, 74, 40, 255)]
AMBER = [(255, 224, 138, 255), (255, 180, 60, 255), (90, 59, 28, 255)]
YELLOW = [(246, 214, 70, 255), (200, 160, 40, 255)]
BLUE = [(96, 150, 220, 255), (52, 100, 176, 255), (34, 66, 120, 255)]
ORANGE = [(246, 150, 60, 255), (206, 104, 34, 255), (140, 66, 26, 255)]
CYAN = [(170, 240, 255, 255), (80, 190, 236, 255)]
FACE = [(240, 236, 220, 255), (204, 198, 178, 255)]
WHITE = (236, 238, 236, 255)
DARK = (26, 28, 34, 255)


class Canvas:
    """A sparse pixel frame. `flipx`/`flipy` mirror everything drawn through
    put(); raw() and the passes that follow (outline, shadow, blend, glow)
    work in tile coordinates."""

    def __init__(self, w=32, h=32, flipx=False, flipy=False):
        self.w, self.h, self.flipx, self.flipy = w, h, flipx, flipy
        self.px = {}

    def raw(self, x, y, c):
        if 0 <= x < self.w and 0 <= y < self.h:
            self.px[(x, y)] = c

    def put(self, x, y, c):
        if self.flipx:
            x = self.w - 1 - x
        if self.flipy:
            y = self.h - 1 - y
        self.raw(x, y, c)

    def pts(self, c, *points):
        for x, y in points:
            self.put(x, y, c)

    def hline(self, x0, x1, y, c):
        for x in range(x0, x1 + 1):
            self.put(x, y, c)

    def vline(self, x, y0, y1, c):
        for y in range(y0, y1 + 1):
            self.put(x, y, c)

    def rect(self, x0, y0, x1, y1, c):
        for y in range(y0, y1 + 1):
            self.hline(x0, x1, y, c)

    def line(self, x0, y0, x1, y1, c):
        n = max(abs(x1 - x0), abs(y1 - y0), 1)
        out = []
        for i in range(n + 1):
            p = (round(x0 + (x1 - x0) * i / n), round(y0 + (y1 - y0) * i / n))
            self.put(p[0], p[1], c)
            out.append(p)
        return out

    def outline(self, c=OUT):
        """A 1px dark edge on every clear pixel that touches a drawn one."""
        edge = set()
        for (x, y) in self.px:
            for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if (nx, ny) not in self.px:
                    edge.add((nx, ny))
        for x, y in edge:
            self.raw(x, y, c)
        return self

    def shadow(self, x0, y0, x1, y1):
        """A soft ground shadow, only where nothing is drawn yet."""
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                if (x, y) not in self.px:
                    self.raw(x, y, SHADOW)
        return self

    def blend(self, x, y, c):
        """Lay a see-through colour over whatever is there (tile coords)."""
        if not (0 <= x < self.w and 0 <= y < self.h):
            return
        old = self.px.get((x, y))
        if old is None or old[3] == 0:
            self.px[(x, y)] = c
            return
        a = c[3] / 255.0
        self.px[(x, y)] = tuple(round(c[i] * a + old[i] * (1 - a)) for i in range(3)) + (max(old[3], c[3]),)

    def glow(self, c, only=None):
        """A faint halo on clear pixels next to drawn ones (after outline)."""
        edge = set()
        for (x, y), v in self.px.items():
            if only and not only(x, y):
                continue
            for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if (nx, ny) not in self.px:
                    edge.add((nx, ny))
        for x, y in edge:
            self.raw(x, y, c)
        return self

    def image(self):
        im = Image.new('RGBA', (self.w, self.h))
        for (x, y), c in self.px.items():
            im.putpixel((x, y), c)
        return im


# ------------------------------------------------------------- primitives

def ramp_index(t):
    """Which step of a five-step ramp a round surface shows at t (0 = the lit
    edge, 1 = the far edge)."""
    if t <= 0.1:
        return 1
    if t <= 0.3:
        return 0
    if t <= 0.48:
        return 1
    if t <= 0.7:
        return 2
    if t <= 0.9:
        return 3
    return 4


def hcyl(f, x0, y0, x1, y1, ramp, rounded=True):
    """A drum lying along the tile, shaded down its rows."""
    for y in range(y0, y1 + 1):
        c = ramp[ramp_index((y - y0) / max(1, y1 - y0))]
        for x in range(x0, x1 + 1):
            if rounded and y in (y0, y1) and x in (x0, x1):
                continue
            f.put(x, y, c)


def vcyl(f, x0, y0, x1, y1, ramp, rounded=True):
    """A drum seen from above or standing up, shaded across its columns."""
    for x in range(x0, x1 + 1):
        c = ramp[ramp_index((x - x0) / max(1, x1 - x0))]
        for y in range(y0, y1 + 1):
            if rounded and y in (y0, y1) and x in (x0, x1):
                continue
            f.put(x, y, c)


def box(f, x0, y0, x1, y1, ramp):
    """A flat-faced block: lit top and left edges, shaded right and bottom."""
    f.rect(x0, y0, x1, y1, ramp[2])
    f.hline(x0, x1, y0, ramp[0])
    f.vline(x0, y0, y1, ramp[1])
    f.vline(x1, y0 + 1, y1, ramp[3])
    f.hline(x0 + 1, x1, y1, ramp[4] if len(ramp) > 4 else ramp[3])


def bushing(f, x, y0, y1, pal=PORC, cap=BRASS):
    """A ribbed porcelain insulator standing on x: 3px sheds and 1px core."""
    for y in range(y0 + 1, y1 + 1):
        if (y - y0) % 2:
            f.put(x - 1, y, pal[0])
            f.put(x, y, pal[1])
            f.put(x + 1, y, pal[2])
        else:
            f.put(x, y, pal[2])
    f.put(x, y0, cap[1])
    f.put(x, y0 - 1, cap[0])


def belt_run(f, x0, x1, y0, y1, step):
    """The dynamo's leather belt, seen on its face, running up the tile."""
    for y in range(y0, y1 + 1):
        seam = (y - step) % 4 == 0
        for x in range(x0, x1 + 1):
            c = LEATHER[1]
            if x == x0:
                c = LEATHER[0]
            elif x == x1:
                c = LEATHER[2]
            if seam:
                c = LEATHER[2] if x == x0 else LEATHER[3]
            f.put(x, y, c)


def grain(a, b, seed=0):
    v = (a * 73856093) ^ (b * 19349663) ^ (seed * 83492791)
    return (v >> 3) % 11


# -------------------------------------------------- motor-generator set

def mg_set(d, step=0, on=False):
    """d: 0 south, 1 north, 2 east, 3 west (the way the output faces)."""
    if d >= 2:
        f = Canvas(flipx=(d == 3))
        # cast bed on two feet
        f.rect(1, 26, 30, 28, CAST[1])
        f.hline(1, 30, 26, CAST[0])
        f.hline(1, 30, 28, CAST[3])
        f.pts(STEEL[1], (3, 27), (15, 27), (28, 27))
        # shaft
        f.rect(4, 17, 29, 18, STEEL[1])
        f.hline(4, 29, 17, POLISH)
        # back: input box on a bracket, its cable off the tile edge
        f.rect(0, 11, 1, 12, CABLE[1])
        f.hline(0, 1, 11, CABLE[0])
        box(f, 2, 8, 5, 15, SLATE)
        f.pts(BRASS[0], (3, 10), (3, 13))
        f.rect(3, 16, 4, 25, CAST[2])
        f.vline(3, 16, 25, CAST[1])
        # motor: black iron barrel with brass bands
        hcyl(f, 6, 10, 13, 24, BLACK)
        for x in (7, 12):
            for y in range(11, 24):
                f.put(x, y, BRASS[0] if y < 14 else BRASS[1] if y < 20 else BRASS[2])
        f.rect(9, 15, 10, 16, BRASS[1])
        f.put(9, 15, BRASS[0])
        f.rect(7, 25, 12, 25, CAST[2])
        # flanged coupling, one bolt going round
        f.rect(14, 14, 16, 21, CAST[1])
        f.vline(14, 14, 21, CAST[0])
        f.vline(15, 14, 21, CAST[3])
        f.hline(14, 16, 14, CAST[0])
        f.put(15, (15, 17, 19, 20)[step], BRASS[0])
        # generator: green barrel with vent slots
        hcyl(f, 17, 10, 25, 24, GREEN)
        for y in (14, 16, 18, 20):
            f.hline(19, 23, y, GREEN[4] if (y // 2 + step) % 2 else PIT)
        f.rect(18, 25, 24, 25, CAST[2])
        # commutator and brushes
        for y in range(14, 22):
            k = (y - step) % 4
            f.hline(26, 27, y, (COPPER[2], COPPER[0], COPPER[1], COPPER[1])[k])
        f.vline(27, 11, 13, BRASS[1])
        f.put(27, 11, BRASS[0])
        f.vline(27, 22, 23, BRASS[2])
        # front bearing pedestal
        f.rect(28, 15, 30, 25, CAST[1])
        f.vline(28, 15, 25, CAST[0])
        f.vline(30, 16, 25, CAST[2])
        f.rect(28, 17, 29, 18, STEEL[2])
        f.put(28, 17, POLISH)
        # front: output board, two brass posts, copper leads off the tile
        f.rect(25, 8, 30, 9, TIMBER[2])
        f.hline(25, 30, 8, TIMBER[1])
        for x in (26, 29):
            f.vline(x, 5, 7, BRASS[1])
            f.put(x, 5, BRASS[0])
        f.pts(COPPER[1], (27, 10), (31, 8), (31, 9))
        f.put(31, 8, COPPER[0])
        f.outline()
        if on:
            x, y, c = ((27, 14, 0), (26, 21, 1), (26, 14, 1), (27, 21, 0))[step]
            f.put(x, y, SPARK[c])
        f.shadow(2, 30, 31, 30)
        return f
    f = Canvas(flipy=(d == 1))
    # bed seen from above, its front edge toward the viewer
    for y in (29, 30):
        for x in range(7, 25):
            f.raw(x, y, CAST[2] if y == 29 else CAST[3])
    f.rect(7, 3, 24, 28, CAST[1])
    f.vline(7, 3, 28, CAST[0])
    f.vline(24, 3, 28, CAST[2])
    f.pts(STEEL[1], (8, 4), (23, 4), (8, 27), (23, 27))
    # back: input box and its cable off the tile edge
    f.rect(15, 0, 16, 1, CABLE[1])
    f.vline(15, 0, 1, CABLE[0])
    box(f, 11, 2, 20, 5, SLATE)
    f.pts(BRASS[0], (13, 3), (18, 3))
    # motor
    vcyl(f, 9, 6, 22, 14, BLACK)
    for y in (7, 13):
        for x in range(9, 23):
            f.put(x, y, BRASS[0] if x < 13 else BRASS[1] if x < 19 else BRASS[2])
    f.rect(12, 9, 13, 11, BRASS[1])
    f.put(12, 9, BRASS[0])
    # coupling
    f.rect(13, 15, 18, 16, CAST[1])
    f.hline(13, 18, 15, CAST[0])
    f.put((14, 15, 16, 17)[step], 16, BRASS[0])
    # generator
    vcyl(f, 9, 17, 22, 24, GREEN)
    for x in (12, 14, 16, 18):
        f.vline(x, 19, 22, GREEN[4] if (x // 2 + step) % 2 else PIT)
    # commutator
    for x in range(12, 20):
        k = (x - step) % 4
        f.vline(x, 25, 26, (COPPER[2], COPPER[0], COPPER[1], COPPER[1])[k])
    f.pts(BRASS[1], (11, 25), (20, 25))
    f.pts(BRASS[2], (11, 26), (20, 26))
    # front: output board, posts and copper leads off the tile
    f.rect(11, 27, 20, 28, TIMBER[2])
    f.hline(11, 20, 27, TIMBER[1])
    for x in (13, 18):
        f.put(x, 27, BRASS[0])
        f.put(x, 28, BRASS[1])
        f.vline(x, 29, 31, COPPER[1])
        f.put(x, 29, COPPER[0])
    f.outline()
    if on:
        f.put((12, 19, 14, 17)[step], 25, SPARK[step % 2])
    f.shadow(25, 6, 25, 30)
    return f


# ----------------------------------------------------- rotary converter

def rotary_converter(d, step=0, on=False):
    if d >= 2:
        f = Canvas(flipx=(d == 3))
        f.rect(1, 26, 30, 28, CAST[1])
        f.hline(1, 30, 26, CAST[0])
        f.hline(1, 30, 28, CAST[3])
        f.pts(STEEL[1], (3, 27), (28, 27))
        f.rect(3, 17, 29, 18, STEEL[1])
        f.hline(3, 29, 17, POLISH)
        # back pedestal bearing
        f.rect(1, 15, 3, 25, CAST[1])
        f.vline(1, 15, 25, CAST[0])
        f.vline(3, 16, 25, CAST[2])
        f.put(2, 14, BRASS[1])
        # slip rings: three brass rings on a dark sleeve
        f.rect(5, 14, 9, 21, SLATE[2])
        for x in (5, 7, 9):
            for y in range(13, 23):
                c = BRASS[0] if y < 16 else BRASS[1] if y < 20 else BRASS[2]
                if on and (y + step + x) % 4 == 0:
                    c = BRASS[0]
                f.put(x, y, c)
        # back: input box above the rings, cable off the tile edge, leads down
        f.rect(0, 6, 1, 7, CABLE[1])
        f.hline(0, 1, 6, CABLE[0])
        box(f, 2, 3, 8, 9, SLATE)
        f.pts(BRASS[0], (4, 5), (6, 5), (4, 7), (6, 7))
        for x in (5, 7, 9):
            f.vline(x, 10, 12, CABLE[1])
        f.put(9, 9, CABLE[1])
        # armature ends either side of the frame
        for x in (10, 22):
            for y in range(11, 24):
                f.put(x, y, COPPER[2] if (y + step) % 2 else CAST[2])
        # field frame: one tall navy ring, pole bolts, lifting eye, nameplate
        hcyl(f, 11, 6, 21, 25, NAVY)
        f.pts(NAVY[4], (11, 7), (21, 7), (11, 24), (21, 24))
        for y in (9, 16, 22):
            f.pts(BRASS[1], (13, y), (19, y))
        f.pts(BRASS[0], (13, 9), (19, 9))
        f.rect(15, 12, 17, 13, BRASS[1])
        f.put(15, 12, BRASS[0])
        f.rect(15, 4, 17, 5, STEEL[2])
        f.put(16, 5, PIT)
        f.put(15, 4, STEEL[0])
        f.rect(12, 25, 20, 25, CAST[2])
        # commutator, wider than the rings, and its brushes
        for y in range(13, 23):
            k = (y - step) % 4
            f.hline(23, 27, y, (COPPER[2], COPPER[0], COPPER[1], COPPER[1])[k])
        f.vline(25, 10, 12, BRASS[1])
        f.put(25, 10, BRASS[0])
        f.vline(25, 23, 24, BRASS[2])
        # front pedestal
        f.rect(28, 15, 30, 25, CAST[1])
        f.vline(28, 15, 25, CAST[0])
        f.vline(30, 16, 25, CAST[2])
        f.put(29, 14, BRASS[1])
        # front: output board and posts, copper leads off the tile
        f.rect(24, 7, 30, 8, TIMBER[2])
        f.hline(24, 30, 7, TIMBER[1])
        for x in (26, 29):
            f.vline(x, 4, 6, BRASS[1])
            f.put(x, 4, BRASS[0])
        f.pts(COPPER[1], (25, 9), (31, 7), (31, 8))
        f.put(31, 7, COPPER[0])
        f.outline()
        if on:
            x, y, c = ((26, 13, 0), (24, 22, 1), (24, 13, 1), (26, 22, 0))[step]
            f.put(x, y, SPARK[c])
        f.shadow(2, 30, 31, 30)
        return f
    f = Canvas(flipy=(d == 1))
    for y in (29, 30):
        for x in range(6, 26):
            f.raw(x, y, CAST[2] if y == 29 else CAST[3])
    f.rect(6, 3, 25, 28, CAST[1])
    f.vline(6, 3, 28, CAST[0])
    f.vline(25, 3, 28, CAST[2])
    f.pts(STEEL[1], (7, 4), (24, 4), (7, 27), (24, 27))
    # shaft
    vcyl(f, 14, 5, 17, 26, [POLISH, STEEL[0], STEEL[1], STEEL[2], STEEL[2]], rounded=False)
    # back: input box, cable off the tile edge
    f.rect(15, 0, 16, 1, CABLE[1])
    f.vline(15, 0, 1, CABLE[0])
    box(f, 10, 1, 21, 4, SLATE)
    f.pts(BRASS[0], (12, 2), (15, 2), (18, 2))
    # slip rings
    f.rect(11, 5, 20, 10, SLATE[2])
    for y in (6, 8, 10):
        for x in range(10, 22):
            c = BRASS[0] if x < 14 else BRASS[1] if x < 18 else BRASS[2]
            if on and (x + step + y) % 4 == 0:
                c = BRASS[0]
            f.put(x, y, c)
    f.pts(CABLE[1], (9, 6), (9, 8), (9, 10), (22, 6), (22, 8), (22, 10))
    # field frame from above
    vcyl(f, 4, 11, 27, 20, NAVY)
    for x in (7, 12, 19, 24):
        f.pts(BRASS[1], (x, 13), (x, 18))
    f.pts(BRASS[0], (7, 13), (12, 13))
    f.rect(15, 15, 16, 16, STEEL[2])
    f.put(15, 15, STEEL[0])
    # commutator
    for x in range(10, 22):
        k = (x - step) % 4
        f.vline(x, 21, 25, (COPPER[2], COPPER[0], COPPER[1], COPPER[1])[k])
    f.pts(BRASS[1], (9, 22), (9, 23), (22, 22), (22, 23))
    # front: output board, posts and leads
    f.rect(11, 26, 20, 28, TIMBER[2])
    f.hline(11, 20, 26, TIMBER[1])
    for x in (13, 18):
        f.put(x, 27, BRASS[0])
        f.put(x, 28, BRASS[1])
        f.vline(x, 29, 31, COPPER[1])
        f.put(x, 29, COPPER[0])
    f.outline()
    if on:
        f.put((10, 21, 13, 18)[step], 21, SPARK[step % 2])
    f.shadow(26, 21, 26, 30)
    return f


# ------------------------------------------------------------ alternator

def alternator(step=0, running=False):
    """The dynamo's sibling: same bed, pulley, belt and bearing, but a closed
    oxide-red stator with cooling ribs and a rotor window, two brass slip
    rings in place of the commutator, and three terminal posts."""
    f = Canvas()
    f.rect(1, 27, 30, 29, TIMBER[3])
    f.hline(1, 30, 27, TIMBER[1])
    f.hline(1, 30, 29, TIMBER[4])
    f.pts(TIMBER[4], (3, 28), (28, 28))
    f.rect(7, 17, 27, 19, STEEL[1])
    f.hline(7, 27, 17, POLISH)
    f.hline(7, 27, 19, STEEL[2])
    # pulley on edge with the belt off the upper tile edge (as the dynamo)
    f.rect(2, 11, 6, 25, CAST[1])
    f.vline(2, 11, 25, CAST[0])
    f.vline(6, 11, 25, CAST[2])
    f.hline(2, 6, 11, CAST[0])
    f.hline(3, 6, 25, CAST[3])
    f.rect(7, 15, 8, 21, CAST[1])
    f.hline(7, 8, 15, CAST[0])
    f.hline(7, 8, 21, CAST[2])
    belt_run(f, 3, 5, 0, 23, step)
    f.hline(3, 5, 24, LEATHER[3])
    # stator: a ribbed drum between two end bells, on cast feet
    hcyl(f, 10, 7, 20, 26, OXIDE)
    for x in (11, 13, 15, 17, 19):
        for y in range(8, 26):
            f.put(x, y, OXIDE[min(4, ramp_index((y - 7) / 19) + 1)])
    f.rect(9, 10, 9, 23, OXIDE[2])
    f.put(9, 10, OXIDE[1])
    f.rect(21, 10, 21, 23, OXIDE[3])
    f.rect(9, 26, 21, 26, CAST[2])
    f.pts(CAST[0], (9, 26), (10, 26))
    # rotor window: poles going past
    f.rect(12, 14, 18, 21, PIT)
    for y in range(15, 21):
        k = (y - step) % 4
        f.hline(13, 17, y, (COPPER[0], COPPER[1], CAST[2], CAST[1])[k] if y < 19
                else (COPPER[1], COPPER[2], CAST[3], CAST[2])[k])
    f.pts(BRASS[1], (12, 13), (18, 13), (12, 22), (18, 22))
    # slip rings and brushes
    f.rect(22, 16, 25, 20, SLATE[2])
    for x in (22, 24):
        for y in range(15, 22):
            c = BRASS[0] if y < 17 else BRASS[1] if y < 20 else BRASS[2]
            if running and (y + step) % 4 == 0:
                c = POLISH
            f.put(x, y, c)
    for x in (22, 24):
        f.vline(x, 12, 14, SLATE[0])
        f.put(x, 12, BRASS[1])
    f.hline(22, 24, 11, BRASS[1])
    f.put(22, 11, BRASS[0])
    # outboard pedestal bearing with its oil cup
    f.rect(26, 15, 29, 21, CAST[1])
    f.hline(26, 29, 15, CAST[0])
    f.vline(26, 15, 21, CAST[0])
    f.vline(29, 16, 21, CAST[2])
    f.rect(27, 22, 29, 26, CAST[1])
    f.vline(27, 22, 26, CAST[0])
    f.hline(26, 30, 26, CAST[2])
    f.rect(27, 17, 28, 19, STEEL[2])
    f.put(27, 17, POLISH)
    f.rect(27, 13, 28, 14, BRASS[1])
    f.put(27, 13, BRASS[0])
    # terminal board on the stator: three posts, a lead to the brushes
    f.rect(10, 5, 20, 6, SLATE[1])
    f.hline(10, 20, 5, SLATE[0])
    for x in (12, 15, 18):
        f.vline(x, 2, 4, BRASS[1])
        f.put(x, 2, BRASS[0])
        f.put(x, 5, BRASS[2])
    f.pts(CABLE[1], (21, 6), (22, 7), (23, 8), (23, 9), (23, 10))
    f.outline()
    f.shadow(2, 30, 31, 30)
    return f


# ------------------------------------------------------------ transformers

def step_up_transformer():
    f = Canvas()
    # skid
    f.rect(4, 29, 27, 30, CAST[2])
    f.hline(4, 27, 29, CAST[1])
    # radiator banks either side
    for x0, dark in ((1, 0), (26, 1)):
        for x in range(x0, x0 + 5):
            fin = (x - x0) % 2 == 0
            for y in range(14, 28):
                f.put(x, y, TANK[1 + dark] if fin else TANK[4])
            f.put(x, 14, TANK[0] if fin else TANK[3])
        f.hline(x0, x0 + 4, 13, TANK[1])
        f.hline(x0, x0 + 4, 28, TANK[4])
    # tank: lid seen from above, then the front
    f.rect(6, 11, 25, 12, TANK[0])
    f.hline(6, 25, 12, TANK[1])
    box(f, 6, 13, 25, 28, TANK)
    f.hline(7, 24, 20, TANK[3])
    f.hline(7, 24, 21, TANK[1])
    for x in (8, 12, 16, 20, 24):
        f.put(x, 14, TANK[4])
    # fittings: brass plate, oil gauge, warning sign, drain valve
    f.rect(14, 16, 18, 18, BRASS[1])
    f.hline(14, 18, 16, BRASS[0])
    f.pts(BRASS[2], (15, 17), (17, 17))
    f.rect(9, 16, 11, 18, DARK)
    f.put(10, 17, FACE[0])
    f.put(10, 16, RED[0])
    for i, y in enumerate((23, 24, 25)):
        f.hline(20 - i, 20 + i, y, YELLOW[0])
    f.pts(DARK, (20, 24), (20, 25))
    f.hline(18, 22, 26, YELLOW[1])
    f.rect(9, 25, 10, 26, RED[1])
    f.put(9, 25, RED[0])
    f.put(8, 26, CAST[2])
    # conservator tank on its struts, pipe down to the lid
    hcyl(f, 20, 5, 29, 8, TANK)
    f.put(29, 6, FACE[0])
    f.vline(22, 9, 10, TANK[4])
    f.vline(27, 9, 10, TANK[4])
    # three tall high-voltage bushings
    for x in (9, 13, 17):
        bushing(f, x, 1, 9)
        f.rect(x - 1, 10, x + 1, 10, TANK[3])
    f.outline()
    f.shadow(3, 31, 29, 31)
    return f


def substation():
    f = Canvas()
    # gravel pad with a concrete kerb
    for y in range(20, 31):
        for x in range(1, 31):
            f.put(x, y, GRAVEL[grain(x, y, 4) % 3 if grain(x, y, 4) < 6 else 1])
    f.hline(1, 30, 20, CONC[1])
    f.hline(1, 30, 30, CONC[3])
    f.vline(1, 20, 30, CONC[1])
    f.vline(30, 20, 30, CONC[3])
    # back fence rail and posts
    f.hline(2, 29, 11, STEEL[2])
    for x in (2, 29):
        f.vline(x, 10, 20, STEEL[1])
    # bus gantry: two steel posts and a lattice beam
    for x in (5, 26):
        f.vline(x, 2, 23, STEEL[1])
        f.vline(x + 1, 3, 23, STEEL[2])
    f.rect(4, 1, 28, 2, STEEL[1])
    f.hline(4, 28, 1, STEEL[0])
    for x in range(5, 28, 2):
        f.put(x, 2, STEEL[2])
    # hanging insulators and droppers to the bushings
    for x in (11, 16, 21):
        f.put(x, 3, PORC[2])
        f.put(x, 4, PORC[0])
        f.put(x, 5, PORC[1])
        f.vline(x, 6, 8, WIRE)
    # the transformer
    for x in (8, 9, 22, 23):
        for y in range(14, 24):
            f.put(x, y, TANK[1] if x in (8, 22) else TANK[4])
    box(f, 10, 13, 21, 25, TANK)
    f.hline(10, 21, 12, TANK[0])
    f.hline(11, 20, 19, TANK[3])
    f.rect(14, 15, 17, 16, BRASS[1])
    f.hline(14, 17, 15, BRASS[0])
    for x in (11, 16, 21 - 1):
        bushing(f, x, 8, 11)
    f.outline()
    # chain-link front fence, see-through, with its rails, posts and sign
    mesh = (176, 182, 194, 120)
    for y in range(19, 29):
        for x in range(2, 30):
            if (x + y) % 2 == 0:
                f.blend(x, y, mesh)
    for x in (1, 11, 20, 30):
        for y in range(17, 30):
            f.raw(x, y, STEEL[1] if x < 16 else STEEL[2])
        f.raw(x, 17, STEEL[0])
    for x in range(1, 31):
        f.raw(x, 18, STEEL[0])
        f.raw(x, 29, STEEL[2])
    for y in range(21, 25):
        for x in range(14, 18):
            f.raw(x, y, YELLOW[0] if y < 24 else YELLOW[1])
    for x, y in ((16, 21), (15, 22), (16, 22), (15, 23)):
        f.raw(x, y, DARK)
    f.shadow(2, 31, 30, 31)
    return f


def concrete_pole():
    """The wooden utility pole's sibling: same foot, crossarm height and
    insulator row (6), but a tapered spun-concrete shaft, a galvanised steel
    arm and three larger pin insulators."""
    f = Canvas()
    # packed earth at the foot (as the wooden pole)
    for y, (x0, x1) in zip((28, 29, 30, 31), ((13, 19), (11, 21), (11, 21), (13, 19))):
        f.hline(x0, x1, y, (58, 58, 54, 255))
    f.hline(13, 19, 30, (74, 77, 82, 255))
    # shaft: thinner above the band
    for y in range(8, 30):
        x0, x1 = (15, 17) if y < 17 else (14, 18)
        for x in range(x0, x1 + 1):
            c = CONC[2]
            if x == x0:
                c = CONC[0]
            elif x == x0 + 1:
                c = CONC[1]
            elif x == x1:
                c = CONC[4]
            elif x == x1 - 1 and x1 - x0 > 2:
                c = CONC[3]
            f.put(x, y, c)
    f.hline(14, 18, 17, CONC[1])
    f.pts(CONC[4], (16, 13), (16, 20), (16, 25))           # step bolt holes
    f.rect(14, 22, 18, 23, YELLOW[0])                      # number plate
    f.pts(DARK, (15, 22), (17, 23))
    f.hline(14, 18, 23, YELLOW[1])
    # steel braces and band
    f.line(9, 10, 14, 15, STEEL[2])
    f.line(23, 10, 18, 15, STEEL[2])
    f.hline(15, 17, 15, STEEL[1])
    # galvanised crossarm
    f.rect(5, 8, 27, 9, STEEL[1])
    f.hline(5, 27, 8, STEEL[0])
    f.hline(5, 27, 9, STEEL[2])
    f.pts(CAST[2], (16, 8), (16, 9))
    # pin insulators: two skirts on a steel pin
    for x in (7, 16, 25):
        f.put(x, 7, CAST[1])
        f.hline(x - 1, x + 1, 6, PORC[1])
        f.put(x + 1, 6, PORC[2])
        f.hline(x - 1, x + 1, 5, PORC[0])
        f.put(x + 1, 5, PORC[1])
        f.put(x, 4, PORC[1])
    f.outline()
    return f


# ------------------------------------------------------ protection devices

def fuse_box(blown=False, flush=False):
    """flush: fixed to a wall with its feed hidden - a timber backboard
    screwed to the wall and a cable gland on the hood, instead of the post
    and the conduits down to the ground."""
    f = Canvas()
    if flush:
        # timber backboard, a brass screw in each lower corner
        f.rect(7, 6, 24, 21, TIMBER[2])
        f.vline(24, 6, 21, TIMBER[3])
        f.hline(7, 24, 21, TIMBER[4])
        f.hline(9, 23, 19, TIMBER[1])
        f.pts(BRASS[1], (9, 20), (22, 20))
        # cable gland on the hood: the feed comes out of the wall behind
        f.rect(19, 2, 20, 3, STEEL[1])
        f.vline(20, 2, 3, STEEL[2])
    else:
        # timber post and a steel conduit down to the ground
        f.rect(15, 19, 17, 29, TIMBER[2])
        f.vline(15, 19, 29, TIMBER[1])
        f.vline(17, 19, 29, TIMBER[3])
        f.vline(12, 19, 29, STEEL[1])
        f.vline(20, 19, 29, STEEL[2])
        f.pts(CAST[2], (12, 24), (20, 24))
    # cast box with a rain hood, door swung open to the left
    f.hline(8, 23, 4, BLACK[0])
    f.hline(8, 23, 5, BLACK[2])
    box(f, 9, 6, 22, 18, BLACK)
    f.rect(11, 8, 20, 16, DARK)
    f.rect(5, 7, 8, 17, BLACK[2])
    f.vline(5, 7, 17, BLACK[1])
    f.hline(5, 8, 7, BLACK[0])
    f.pts(BRASS[1], (8, 9), (8, 15))
    # porcelain fuse carrier, brass contacts, the link in its groove
    f.rect(13, 9, 18, 15, PORC[1])
    f.vline(13, 9, 15, PORC[0])
    f.vline(18, 9, 15, PORC[2])
    f.hline(12, 19, 8, BRASS[1])
    f.hline(12, 19, 16, BRASS[2])
    f.pts(BRASS[0], (12, 8), (13, 8), (12, 16))
    f.rect(15, 10, 16, 14, PORC[2])
    if not blown:
        f.vline(15, 9, 15, COPPER[0])
        f.vline(16, 9, 15, COPPER[1])
    else:
        f.pts(COPPER[2], (15, 9), (16, 9), (15, 15), (16, 15), (15, 10))
        f.rect(15, 11, 16, 14, DARK)
        f.pts((255, 150, 60, 255), (16, 14))
        # cracked, sooted porcelain
        f.pts(DARK, (14, 10), (17, 12), (18, 13), (13, 13))
    f.outline()
    if blown:
        soot = (24, 20, 18, 150)
        for x, y in ((14, 9), (17, 9), (14, 11), (17, 11), (14, 12), (17, 13), (14, 14), (13, 10), (18, 10),
                     (12, 7), (13, 7), (14, 7), (15, 7), (16, 7), (17, 7), (18, 7), (14, 6), (15, 6), (16, 6),
                     (17, 6), (15, 5), (16, 5), (15, 4), (16, 4), (17, 5), (14, 5)):
            f.blend(x, y, soot)
        for x, y in ((15, 2), (16, 2), (16, 1), (17, 2), (14, 2)):
            f.blend(x, y, (24, 20, 18, 110))
    if not flush:
        f.shadow(11, 30, 22, 30)
    return f


def breaker(mode='closed', flush=False):
    """mode: closed (lever up, white bar in the window), open (lever down,
    green flag) or tripped (lever fallen to the middle, red flag).
    flush: fixed to a wall with its feed hidden - four steel wall lugs and
    one cable gland on top, instead of the two conduits and the feet."""
    f = Canvas()
    if flush:
        # one short cable gland on top
        f.rect(15, 1, 16, 2, STEEL[1])
        f.vline(16, 1, 2, STEEL[2])
        # wall lugs, a screw in each
        for x in (5, 25):
            for y in (7, 24):
                f.rect(x, y, x + 1, y + 2, STEEL[1])
                f.hline(x, x + 1, y, STEEL[0])
                f.hline(x, x + 1, y + 2, STEEL[2])
                f.put(x if x < 16 else x + 1, y + 1, CAST[3])
    else:
        # conduits in at the top
        for x in (10, 20):
            f.rect(x, 1, x + 1, 3, STEEL[1])
            f.vline(x + 1, 1, 3, STEEL[2])
    # cabinet on feet, top seen from above
    f.rect(7, 3, 24, 4, BLACK[0])
    f.hline(7, 24, 4, BLACK[1])
    box(f, 7, 5, 24, 28, BLACK)
    if not flush:
        f.rect(8, 29, 10, 30, CAST[3])
        f.rect(21, 29, 23, 30, CAST[3])
    # door panel and its hinges
    f.rect(9, 7, 22, 26, BLACK[2])
    f.hline(9, 22, 7, BLACK[1])
    f.vline(9, 7, 26, BLACK[1])
    f.vline(22, 7, 26, BLACK[3])
    f.hline(9, 22, 26, BLACK[4])
    f.pts(BRASS[1], (8, 9), (8, 24))
    # flag window in a brass bezel
    f.rect(11, 9, 20, 13, BRASS[1])
    f.hline(11, 20, 9, BRASS[0])
    f.hline(11, 20, 13, BRASS[2])
    f.rect(12, 10, 19, 12, DARK)
    if mode == 'closed':
        f.rect(15, 10, 16, 12, WHITE)
    elif mode == 'open':
        f.rect(12, 10, 19, 12, LIME[1])
        f.hline(12, 19, 10, LIME[0])
        f.rect(15, 10, 16, 12, LIME[2])
        f.put(15, 11, LIME[0])
    else:
        f.rect(12, 10, 19, 12, RED[0])
        f.hline(12, 19, 12, RED[1])
        f.pts(WHITE, (15, 10), (16, 10), (15, 11), (16, 12))
    # lever slot and handle
    f.rect(15, 15, 16, 24, DARK)
    f.pts(WHITE, (19, 16))
    f.pts(LIME[1], (19, 23))
    ky = {'closed': 15, 'open': 22, 'tripped': 19}[mode]
    f.rect(15, min(ky, 19), 16, max(ky, 19) + 1, STEEL[1])
    knob = RED if mode == 'tripped' else SLATE
    f.rect(13, ky, 18, ky + 2, knob[1])
    f.hline(13, 18, ky, knob[0])
    f.hline(13, 18, ky + 2, knob[2])
    f.put(13, ky + 1, knob[0])
    f.outline()
    if not flush:
        f.shadow(8, 31, 25, 31)
    return f


def isolator(opened=False, flush=False):
    """flush: fixed to a wall with its feed hidden - the base channel is
    a rail bolted to the wall, with no legs and no line stubs to the tile
    edges."""
    f = Canvas()
    # steel base channel on two legs
    f.rect(3, 26, 28, 27, STEEL[1])
    f.hline(3, 28, 26, STEEL[0])
    f.hline(3, 28, 27, STEEL[2])
    if flush:
        # a deeper wall rail, bolted through at each end
        f.hline(3, 28, 27, STEEL[1])
        f.hline(3, 28, 28, STEEL[2])
        f.pts(CAST[3], (4, 27), (27, 27))
        f.pts(CAST[2], (15, 27), (16, 27))
    else:
        for x in (5, 25):
            f.rect(x, 28, x + 1, 30, CAST[1])
            f.vline(x + 1, 28, 30, CAST[2])
    # two brown post insulators with steel caps
    for x0 in (5, 22):
        for y in range(15, 26):
            wide = (y - 15) % 2 == 0
            xs = range(x0, x0 + 5) if wide else range(x0 + 1, x0 + 4)
            for x in xs:
                t = (x - x0) / 4
                f.put(x, y, GLAZE[0] if t < 0.3 else GLAZE[1] if t < 0.7 else GLAZE[2])
        f.rect(x0 + 1, 13, x0 + 3, 14, STEEL[1])
        f.hline(x0 + 1, x0 + 3, 13, STEEL[0])
    # line stubs to the tile edges
    # hinge on the left cap, jaw on the right
    f.rect(6, 10, 8, 12, BRASS[1])
    f.hline(6, 8, 10, BRASS[0])
    f.put(7, 11, CAST[2])
    f.rect(23, 11, 25, 12, BRASS[1])
    f.pts(BRASS[0], (23, 9), (23, 10), (25, 9))
    f.pts(BRASS[2], (25, 10), (25, 11))
    if not opened:
        f.hline(8, 26, 10, COPPER[0])
        f.hline(8, 26, 11, COPPER[2])
        f.hline(9, 22, 9, COPPER[1])
        f.rect(27, 9, 28, 11, SLATE[1])                    # hook-stick eye
        f.put(27, 10, PIT)
    else:
        for x, y in f.line(8, 10, 17, 1, COPPER[0]):
            f.put(x + 1, y, COPPER[2])
            f.put(x, y - 1, COPPER[1])
        f.rect(17, 0, 19, 1, SLATE[1])
        f.put(18, 1, PIT)
        f.put(24, 11, PIT)
    f.outline()
    if flush:
        return f
    # line stubs to the tile edges
    f.hline(0, 4, 13, WIRE)
    f.hline(27, 31, 13, WIRE)
    f.shadow(4, 31, 28, 31)
    return f


# ------------------------------------------------------ cable-run switches

def switch_conduit(f, y0):
    """The standing mount of the cable-run switches: one steel conduit from
    the box down to a cast floor flange."""
    f.rect(15, y0, 16, 28, STEEL[1])
    f.vline(16, y0, 28, STEEL[2])
    f.pts(CAST[2], (15, 25), (16, 25))
    f.hline(14, 17, 29, CAST[1])
    f.put(17, 29, CAST[2])


def wall_lugs(f, xs, ys):
    """Steel fixing lugs behind a wall-hung box, a screw in each."""
    for x in xs:
        for y in ys:
            f.rect(x, y, x + 1, y + 2, STEEL[1])
            f.hline(x, x + 1, y, STEEL[0])
            f.hline(x, x + 1, y + 2, STEEL[2])
            f.put(x if x < 16 else x + 1, y + 1, CAST[3])


def disc(f, cx, cy, r, pal):
    """A round face lit from the upper left: pal is light, mid, shade."""
    for y in range(int(cy - r), int(cy + r) + 2):
        for x in range(int(cx - r), int(cx + r) + 2):
            if (x - cx) ** 2 + (y - cy) ** 2 <= r * r:
                t = ((x - cx) + (y - cy)) / (2 * r)
                f.put(x, y, pal[0] if t < -0.3 else pal[2] if t > 0.3 else pal[1])


def pilot(f, x, y, lit, w=2):
    """A w x 2 amber pilot jewel: lit while the circuit is closed."""
    for i in range(w):
        f.put(x + i, y, (AMBER[0] if i == 0 else AMBER[1]) if lit else AMBER[2])
        f.put(x + i, y + 1, AMBER[1] if lit else DARK)
    if not lit:
        f.put(x, y, CAST[1])


def line_switch(on=True, flush=False):
    """A hand switch in a cable run: a cast box, a brass dial plate and one
    big handle. on: handle up, pilot lit. off: handle swung out level to the
    right, pilot dark.
    flush: on a timber pattress screwed to the wall, no conduit."""
    f = Canvas()
    if flush:
        f.rect(8, 5, 23, 23, TIMBER[2])
        f.hline(8, 23, 5, TIMBER[1])
        f.vline(23, 5, 23, TIMBER[3])
        f.hline(8, 23, 23, TIMBER[4])
        f.pts(BRASS[1], (9, 6), (22, 6), (9, 22), (22, 22))
    else:
        switch_conduit(f, 22)
    f.hline(10, 21, 7, BLACK[0])
    box(f, 10, 8, 21, 21, BLACK)
    # brass dial plate, an "on" mark at the top and an "off" mark on the right
    disc(f, 15.5, 13.5, 4.2, BRASS)
    f.pts(WHITE, (15, 9), (16, 9))
    f.pts(LIME[1], (20, 13), (20, 14))
    pilot(f, 15, 19, on)
    # handle: a steel arm from the hub to a black grip clear of the box
    if on:
        f.rect(15, 5, 16, 13, STEEL[1])
        f.vline(15, 5, 13, STEEL[0])
        f.rect(14, 2, 17, 5, SLATE[1])
        f.hline(14, 17, 2, SLATE[0])
        f.vline(14, 2, 5, SLATE[0])
        f.hline(15, 17, 5, SLATE[2])
    else:
        f.rect(16, 13, 23, 14, STEEL[1])
        f.hline(16, 23, 13, STEEL[0])
        f.rect(23, 12, 26, 15, SLATE[1])
        f.hline(23, 26, 12, SLATE[0])
        f.vline(23, 12, 15, SLATE[0])
        f.hline(24, 26, 15, SLATE[2])
    # hub
    f.rect(15, 13, 16, 14, CAST[1])
    f.put(15, 13, CAST[0])
    f.outline()
    if not flush:
        f.shadow(12, 30, 20, 30)
    return f


def time_switch(on=True, flush=False):
    """A clockwork time switch: a cast box with a round dial in a brass
    bezel, a red "on" and a blue "off" tappet on the rim, and a small lever
    under the dial. on: lever to the right, pilot lit.
    flush: on four wall lugs, no conduit."""
    f = Canvas()
    if flush:
        wall_lugs(f, (7, 23), (7, 17))
    else:
        switch_conduit(f, 22)
    f.hline(9, 22, 4, BLACK[0])
    box(f, 9, 5, 22, 21, BLACK)
    disc(f, 15.5, 11.5, 6.1, BRASS)
    disc(f, 15.5, 11.5, 4.6, [FACE[0], FACE[0], FACE[1]])
    # hour marks, one hand, the hub
    f.pts(DARK, (15, 7), (16, 7), (11, 11), (11, 12), (20, 11), (20, 12), (15, 16), (16, 16))
    f.line(15, 11, 18, 9, DARK)
    f.rect(15, 11, 16, 12, BRASS[2])
    f.put(15, 11, BRASS[0])
    # tappets clipped on the rim
    f.pts(RED[0], (11, 7), (12, 6))
    f.put(11, 6, RED[1])
    f.pts(BLUE[0], (19, 6), (20, 7))
    f.put(20, 6, BLUE[1])
    # lever in its slot, pilot beside it
    f.hline(11, 16, 19, DARK)
    kx = 15 if on else 11
    f.rect(kx, 18, kx + 1, 20, STEEL[1])
    f.hline(kx, kx + 1, 18, POLISH)
    f.hline(kx, kx + 1, 20, STEEL[2])
    pilot(f, 18, 19, on, 3)
    f.outline()
    if not flush:
        f.shadow(12, 30, 20, 30)
    return f


GLASS = [POLISH, (190, 226, 250, 255), (140, 186, 228, 255), (96, 142, 196, 255)]


def daylight_switch(on=True, flush=False):
    """A photocell switch: a small enamel box with a clear dome over the
    cell on top and a relay window on the front. on: the relay bar bridges
    its contacts and the pilot is lit.
    flush: on two wall lugs, no conduit."""
    f = Canvas()
    if flush:
        wall_lugs(f, (9, 21), (14,))
    else:
        switch_conduit(f, 21)
    # dome: glass over a dark cell with its copper track
    for y, x0, x1 in ((4, 14, 17), (5, 13, 18), (6, 12, 19), (7, 12, 19), (8, 12, 19), (9, 12, 19)):
        for x in range(x0, x1 + 1):
            t = (x - 12) / 7 + (y - 4) / 14
            f.put(x, y, GLASS[1] if t < 0.5 else GLASS[2] if t < 0.95 else GLASS[3])
    f.pts(GLASS[0], (14, 5), (13, 6), (13, 7))
    f.rect(14, 7, 17, 9, CAST[2])
    f.pts(COPPER[0], (14, 7), (15, 8), (16, 7), (17, 8))
    f.pts(COPPER[1], (14, 9), (16, 9))
    # steel collar and the enamel box
    f.hline(11, 20, 10, STEEL[0])
    f.put(20, 10, STEEL[2])
    box(f, 11, 11, 20, 20, CAB)
    # relay window: two brass contacts and the copper bar
    f.rect(13, 13, 18, 15, DARK)
    f.pts(BRASS[0], (13, 14), (18, 14))
    if on:
        f.hline(14, 17, 14, COPPER[0])
    else:
        f.pts(COPPER[1], (14, 14), (15, 13), (16, 13))
    pilot(f, 14, 17, on, 4)
    f.outline()
    if not flush:
        f.shadow(12, 30, 20, 30)
    return f


# ------------------------------------------------- mercury arc rectifier

BULB_HALF = (3, 5, 6, 7, 8, 8, 8, 8, 8, 8, 7, 7, 6, 5, 5, 4, 4, 4, 5, 5, 5, 4, 3)    # rows 2..24


def mercury_arc_rectifier(step=0, on=False):
    f = Canvas()
    glass = (160, 198, 196, 120)
    rim = (206, 230, 228, 210)
    shine = (246, 252, 252, 235)
    # iron cradle: base, legs and a hoop round the neck
    f.rect(8, 27, 23, 29, CAST[1])
    f.hline(8, 23, 27, CAST[0])
    f.hline(8, 23, 29, CAST[3])
    for x in (10, 21):
        f.vline(x, 19, 26, CAST[1])
    inside = set()
    for i, hw in enumerate(BULB_HALF):
        y = 2 + i
        for x in range(16 - hw, 16 + hw):
            inside.add((x, y))
    # anode arms: glass tubes out and down, graphite caps
    arms = (((9, 12), (3, 15)), ((10, 17), (4, 21)), ((22, 12), (28, 15)), ((21, 17), (27, 21)))
    arm_px = set()
    for (x0, y0), (x1, y1) in arms:
        n = max(abs(x1 - x0), abs(y1 - y0))
        for i in range(n + 1):
            x, y = round(x0 + (x1 - x0) * i / n), round(y0 + (y1 - y0) * i / n)
            arm_px.update(((x, y), (x, y + 1)))
    for (x, y) in inside | arm_px:
        f.put(x, y, glass)
    for (x, y) in inside:
        if (x - 1, y) not in inside or (x, y - 1) not in inside:
            f.put(x, y, rim)
    f.pts(shine, (11, 5), (10, 6), (10, 7), (10, 8), (12, 4), (13, 20))
    if on:
        flick = (0, 18, -10, 12)[step]
        for (x, y) in inside | arm_px:
            depth = (y - 2) / 22
            a = int(120 + 110 * depth) + flick
            f.put(x, y, (126 + int(70 * depth), 110 + int(50 * depth), 255, max(90, min(255, a))))
        # the arc from the cathode spot up to the anodes
        for k, ((x0, y0), (x1, y1)) in enumerate(arms):
            if (k + step) % 2 == 0:
                f.line(15 + (k % 2), 21, x0, y0 + 1, (214, 204, 255, 255))
                f.line(x0, y0 + 1, x1, y1 + 1, (190, 176, 255, 255))
        f.pts(shine, (11, 5), (10, 6), (10, 7))
    # mercury pool and graphite anode caps
    for y in (22, 23, 24):
        hw = BULB_HALF[y - 2]
        f.hline(16 - hw, 15 + hw, y, STEEL[1] if y > 22 else STEEL[0])
    if on:
        f.put((14, 16, 15, 17)[step], 22, (255, 255, 255, 255))
    else:
        f.put(14, 22, POLISH)
    for (x0, y0), (x1, y1) in arms:
        sx = -1 if x1 < 16 else 1
        f.rect(min(x1, x1 + sx), y1, max(x1, x1 + sx), y1 + 2, SLATE[2])
        f.put(x1 if sx > 0 else x1 + sx, y1, SLATE[0])
        f.put(x1 + sx, y1 + 3, COPPER[1])
    # cathode lead and the hoop in front
    f.pts(COPPER[1], (15, 25), (16, 25), (15, 26), (16, 26))
    f.hline(10, 21, 19, CAST[0])
    f.outline()
    if on:
        f.glow((150, 120, 255, 70 if step % 2 else 100), only=lambda x, y: y < 26)
    f.shadow(9, 31, 24, 31)
    return f


# ------------------------------------------------------------ synchroscope

def synchroscope(angle=-140.0, lamps=0.0, pilot=False):
    """`angle` in degrees, -90 = straight up; `lamps` 0 (dark) to 1 (bright)."""
    f = Canvas()
    # pedestal
    vcyl(f, 14, 21, 17, 27, BLACK, rounded=False)
    f.rect(10, 28, 21, 29, BLACK[2])
    f.hline(10, 21, 28, BLACK[0])
    f.hline(10, 21, 29, BLACK[4])
    # slate panel in a brass edge
    box(f, 5, 1, 26, 20, SLATE)
    f.hline(5, 26, 1, BRASS[0])
    f.vline(5, 1, 20, BRASS[1])
    f.vline(26, 2, 20, BRASS[2])
    f.hline(6, 26, 20, BRASS[2])
    # dial
    cx, cy = 15.5, 9.5
    for y in range(2, 18):
        for x in range(8, 24):
            dist = math.hypot(x - cx, y - cy)
            if dist <= 6.0:
                f.put(x, y, FACE[0] if (x - cx) + (y - cy) < 4 else FACE[1])
            elif dist <= 7.1:
                f.put(x, y, BRASS[0] if (x - cx) + (y - cy) < 0 else BRASS[2])
    f.pts(DARK, (15, 4), (16, 4))                          # the synchronism mark
    f.pts(RED[1], (10, 9), (10, 10))                       # slow
    f.pts(BLUE[1], (21, 9), (21, 10))                      # fast
    a = math.radians(angle)
    f.line(15, 9, round(15.5 + 4.6 * math.cos(a) - 0.5), round(9.5 + 4.6 * math.sin(a) - 0.5), DARK)
    f.rect(15, 9, 16, 10, BRASS[2])
    # two synchronising lamps and the pilot between them
    for x in (7, 23):
        if lamps > 0.66:
            c0, c1 = AMBER[0], AMBER[1]
        elif lamps > 0.33:
            c0, c1 = AMBER[1], (200, 130, 44, 255)
        else:
            c0, c1 = (120, 80, 36, 255), AMBER[2]
        f.put(x, 17, c0)
        f.put(x + 1, 17, c1)
        f.put(x, 18, c1)
        f.put(x + 1, 18, c1 if lamps > 0.66 else AMBER[2])
    f.rect(15, 18, 16, 19, LIME[0] if pilot else LIME[2])
    if pilot:
        f.put(16, 19, LIME[1])
    f.outline()
    f.shadow(11, 30, 22, 30)
    return f


def synchroscope_on(i):
    angle = -90 + 45 * i
    return synchroscope(angle, lamps=(1 - math.cos(math.radians(45 * i))) / 2)


# ---------------------------------------------------------- modern cabinets

def glyph_ac(f, x, y, c):
    """A 4x3 sine squiggle."""
    f.pts(c, (x, y + 1), (x + 1, y), (x + 2, y + 2), (x + 3, y + 1))


def glyph_dc(f, x, y, c):
    """A 3x3 solid-over-dashed DC mark."""
    f.hline(x, x + 2, y, c)
    f.pts(c, (x, y + 2), (x + 2, y + 2))


def glyph_arrow(f, x, y, c):
    f.hline(x, x + 3, y + 1, c)
    f.pts(c, (x + 2, y), (x + 2, y + 2))


def led(f, x, y, pal, lit):
    f.put(x, y, pal[0] if lit else pal[2])


def solid_state_rectifier(on=False):
    """Tall narrow cabinet, aluminium heat-sink fins down both sides, a blue
    stripe and an "AC > DC" plate."""
    f = Canvas()
    f.rect(8, 29, 23, 30, CAB[4])
    # heat sinks
    for x0 in (5, 24):
        for y in range(8, 24):
            for x in range(x0, x0 + 3):
                f.put(x, y, (CAST[0] if x0 == 5 else CAST[1]) if y % 2 == 0 else CAST[3])
    # top and front
    f.rect(8, 3, 23, 4, CAB[0])
    f.hline(8, 23, 4, CAB[1])
    box(f, 8, 5, 23, 28, CAB)
    f.rect(9, 6, 22, 7, BLUE[1])
    f.hline(9, 22, 6, BLUE[0])
    # label plate: ~ > =
    f.rect(9, 9, 22, 13, DARK)
    glyph_ac(f, 10, 10, WHITE)
    glyph_arrow(f, 15, 10, BLUE[0])
    glyph_dc(f, 20, 10, WHITE)
    # status LEDs
    led(f, 10, 15, LIME, on)
    led(f, 12, 15, LIME, on)
    led(f, 14, 15, AMBER, False)
    f.rect(18, 15, 21, 16, DARK)
    if on:
        f.hline(18, 20, 16, LIME[1])
        f.put(18, 15, LIME[0])
    # louvres and door seam
    for y in range(18, 27, 2):
        f.hline(10, 21, y, CAB[4])
        f.hline(10, 21, y + 1, CAB[1])
    f.vline(22, 9, 27, CAB[3])
    f.put(21, 17, CAST[2])
    f.outline()
    f.shadow(6, 31, 26, 31)
    return f


def inverter(on=False):
    """Low wide cabinet, an orange stripe down the left, a lit display, a fan
    grille and a "DC > AC" plate."""
    f = Canvas()
    f.rect(5, 29, 26, 30, CAB[4])
    # cable glands on the top
    for x in (9, 20):
        f.rect(x, 6, x + 2, 8, CAST[1])
        f.hline(x, x + 2, 6, CAST[0])
    f.rect(4, 9, 27, 10, CAB[0])
    f.hline(4, 27, 10, CAB[1])
    box(f, 4, 11, 27, 28, CAB)
    f.rect(5, 12, 7, 27, ORANGE[1])
    f.vline(5, 12, 27, ORANGE[0])
    f.vline(7, 12, 27, ORANGE[2])
    # label plate: = > ~
    f.rect(9, 12, 23, 16, DARK)
    glyph_dc(f, 10, 13, WHITE)
    glyph_arrow(f, 14, 13, ORANGE[0])
    glyph_ac(f, 19, 13, WHITE)
    # display
    f.rect(9, 18, 16, 21, DARK)
    if on:
        f.rect(10, 19, 15, 20, (60, 120, 70, 255))
        f.pts(LIME[0], (10, 20), (11, 19), (12, 20), (13, 19), (14, 20), (15, 19))
    else:
        f.rect(10, 19, 15, 20, (40, 52, 48, 255))
    led(f, 10, 23, LIME, on)
    led(f, 12, 23, AMBER, False)
    led(f, 14, 23, RED, False)
    f.hline(9, 16, 25, CAB[3])
    f.hline(9, 16, 26, CAB[1])
    # fan grille
    for y in range(18, 27):
        for x in range(18, 27):
            dist = math.hypot(x - 22, y - 22)
            if dist <= 3.6:
                f.put(x, y, CAB[4] if (x + y) % 2 else DARK)
            elif dist <= 4.4:
                f.put(x, y, CAB[3])
    f.put(22, 22, CAB[1])
    f.put(24, 13, CAST[2])
    f.outline()
    f.shadow(5, 31, 28, 31)
    return f


def hvdc_station(step=0, on=False):
    """A valve hall module: a corrugated hall with its bay open on three
    hanging thyristor valve towers, two wall bushings with corona rings
    leaving the side wall, and a cooler on the ground."""
    f = Canvas()
    wall = [(186, 192, 196, 255), (166, 172, 178, 255)]
    # hall: roof seen from above, corrugated front
    f.rect(1, 4, 22, 6, CAB[0])
    f.hline(1, 22, 6, CAB[2])
    f.hline(1, 22, 4, WHITE)
    for x in range(1, 23):
        f.vline(x, 7, 29, wall[x % 2])
    f.vline(22, 7, 29, CAB[3])
    f.hline(1, 22, 29, CAB[4])
    f.hline(1, 22, 8, BLUE[1])
    # the open bay
    dark = (34, 40, 62, 255) if on else (26, 28, 40, 255)
    f.rect(3, 10, 20, 27, dark)
    f.hline(3, 20, 10, (16, 16, 24, 255))
    f.rect(3, 28, 20, 28, CONC[3])
    for x0 in (4, 10, 16):
        # suspension insulators
        f.pts(PORC[2], (x0 + 1, 11), (x0 + 2, 11))
        for y in range(12, 25):
            mod = (y - 12) % 3
            if mod == 2:
                f.hline(x0 + 1, x0 + 2, y, CAB[4])
                continue
            f.put(x0, y, CAB[1])
            f.put(x0 + 1, y, CAB[0] if mod == 0 else CAB[2])
            f.put(x0 + 2, y, CAB[2])
            f.put(x0 + 3, y, CAB[3])
            if mod == 0:
                lit = on and ((y // 3 + x0 + step) % 2 == 0 or step == 0)
                f.put(x0 + 3, y, (CYAN[0] if lit else CYAN[1]) if on else BLUE[2])
        # corona shield under the stack
        f.hline(x0, x0 + 3, 25, STEEL[0])
        f.put(x0 + 3, 25, STEEL[2])
    # status beacon on the roof
    f.rect(19, 2, 20, 3, LIME[0] if on else RED[2])
    if on:
        f.put(20, 3, LIME[1])
    # two wall bushings, ribbed, each ending in a corona ring
    for (x0, y0), (x1, y1) in (((23, 13), (28, 6)), ((23, 21), (28, 14))):
        pts = f.line(x0, y0, x1, y1, PORC[1])
        for i, (x, y) in enumerate(pts):
            f.put(x, y, GLAZE[0] if i % 2 else PORC[1])
            f.put(x + 1, y, GLAZE[2] if i % 2 else PORC[2])
        f.rect(x1, y1 - 2, x1 + 2, y1 - 1, STEEL[1])
        f.hline(x1, x1 + 2, y1 - 2, STEEL[0])
        f.put(x1 + 3, y1 - 2, WIRE)
        f.put(x1 + 3, y1 - 1, WIRE)
    # valve cooler
    box(f, 24, 24, 30, 29, CAB)
    f.rect(25, 25, 29, 27, DARK)
    f.pts(CAB[3], (26, 26), (28, 26), (27, 25), (27, 27))
    f.put(27, 26, CAB[1] if not on or step else WHITE)
    f.outline()
    if on:
        for x in range(3, 21):
            f.blend(x, 28, (120, 200, 255, 60 if step else 90))
    f.shadow(2, 31, 31, 31)
    return f


def grid_panel(on=False):
    """A control desk under a mimic board: a bus bar across the top, four
    feeders down through breaker squares to their loads."""
    f = Canvas()
    board = [(70, 86, 80, 255), (44, 60, 56, 255), (32, 46, 44, 255), (24, 34, 34, 255)]
    # mimic board in a grey frame
    box(f, 2, 1, 29, 15, CAB)
    f.rect(3, 2, 28, 14, board[1])
    f.hline(3, 28, 2, board[3])
    f.vline(3, 2, 14, board[3])
    line = (250, 214, 90, 255) if on else (110, 118, 104, 255)
    f.hline(5, 26, 5, line)
    f.hline(5, 26, 4, (255, 240, 170, 255) if on else board[0])
    # the infeed: a generator ring and its breaker
    f.vline(5, 6, 8, line)
    for i, x in enumerate((9, 14, 19, 24)):
        f.vline(x, 6, 12, line if (on and i != 2) or not on else (110, 118, 104, 255))
        closed = i != 2
        if on:
            c = RED[0] if closed else LIME[0]
        else:
            c = RED[2] if closed else LIME[2]
        f.rect(x - 1, 8, x, 9, c)
        f.put(x, 13, WHITE if on and closed else CAB[3])
    f.rect(4, 9, 6, 11, board[1])
    for x, y in ((5, 9), (4, 10), (6, 10), (5, 11)):
        f.put(x, y, WHITE if on else CAB[3])
    # sloped desk top, then the front and plinth
    for i, y in enumerate(range(16, 23)):
        inset = max(0, 2 - i // 2)
        f.hline(1 + inset, 30 - inset, y, CAB[1] if y > 16 else CAB[0])
        f.put(1 + inset, y, CAB[0])
        f.put(30 - inset, y, CAB[3])
    box(f, 1, 23, 30, 29, CAB)
    f.hline(1, 30, 23, CAB[3])
    f.rect(3, 30, 28, 30, CAB[4])
    f.vline(15, 24, 28, CAB[3])
    f.pts(CAST[2], (13, 26), (17, 26))
    # desk furniture: two meters, rows of lamps and keys, a handset
    for x in (5, 10):
        f.rect(x, 17, x + 2, 19, FACE[0] if on else FACE[1])
        f.put(x + 1, 18, DARK)
        f.put(x + 2 if on else x, 17, RED[1])
    lamps = (RED, LIME, AMBER, LIME, RED, AMBER)
    for i, pal in enumerate(lamps):
        f.put(15 + i * 2, 18, pal[0] if on and i != 4 else pal[2])
        f.put(15 + i * 2, 20, CAB[4])
    f.rect(4, 21, 12, 21, CAB[3])
    f.rect(27, 18, 28, 21, DARK)
    f.put(27, 18, CAST[0])
    f.outline()
    f.shadow(2, 31, 30, 31)
    return f


# --------------------------------------------------------- wireless power

BOARD = [(70, 92, 84, 255), (48, 68, 64, 255), (34, 50, 50, 255)]


def halo(f, cx, cy, c, r, skip=()):
    """A soft round glow laid over the frame (tile coords), fading with
    distance from (cx, cy); pixels in `skip` keep their colour."""
    for y in range(int(cy - r) - 1, int(cy + r) + 2):
        for x in range(int(cx - r) - 1, int(cx + r) + 2):
            dist = math.hypot(x - cx, y - cy)
            if dist <= r and (x, y) not in skip:
                f.blend(x, y, c[:3] + (round(c[3] * (1 - dist / (r + 1))),))


def inductive_pad(step=0, on=False):
    """A doormat-sized charging pad flat on the floor: dark casing, a two-turn
    coil marking on top, the supply cable in at the back."""
    f = Canvas()
    # supply cable from the back tile edge into a gland
    f.rect(15, 5, 16, 8, CABLE[1])
    f.vline(15, 5, 8, CABLE[0])
    f.rect(13, 9, 18, 10, CAST[1])
    f.hline(13, 18, 9, CAST[0])
    # casing: top face, then the front lip
    for y in range(11, 25):
        inset = 2 if y == 11 else 1 if y == 12 else 0
        f.hline(4 + inset, 27 - inset, y, SLATE[1])
        f.put(4 + inset, y, SLATE[0])
        f.put(27 - inset, y, SLATE[2])
    f.hline(6, 25, 11, SLATE[0])
    f.hline(4, 27, 25, SLATE[2])
    f.hline(4, 27, 26, SLATE[3])
    f.hline(5, 26, 27, SLATE[3])
    f.put(4, 25, SLATE[1])
    # coil marking: two turns and a centre mark
    cx, cy = 15.5, 17.5
    lit = set()
    for y in range(12, 24):
        for x in range(5, 27):
            r = math.hypot((x - cx) / 9.6, (y - cy) / 5.6)
            ring = 0 if 0.8 <= r <= 1.0 else 1 if 0.4 <= r <= 0.6 else 2 if r <= 0.2 else None
            if ring is None:
                continue
            upper = (x - cx) / 9.6 + (y - cy) / 5.6 < 0
            if not on:
                c = SLATE[0] if ring == 2 else COPPER[1] if upper else COPPER[2]
            elif ring == 2:
                c = WHITE
            else:
                c = CYAN[0] if (ring + step) % 2 else CYAN[1]
            f.put(x, y, c)
            lit.add((x, y))
    # status lamp on the lip
    f.put(7, 26, LIME[0] if on else LIME[2])
    f.outline()
    if on:
        for y in range(11, 25):
            for x in range(4, 28):
                r = math.hypot((x - cx) / 9.6, (y - cy) / 5.6)
                if (x, y) not in lit and (x, y) in f.px and r <= 1.15:
                    f.blend(x, y, (80, 190, 236, (70, 46)[step] if r <= 0.8 else (40, 26)[step]))
    f.shadow(6, 29, 28, 29)
    return f


def beam_cabinet(f, x0, y0, x1, y1, on, stripe=True):
    """The transmitter's grey cabinet front: hazard stripe, lamp, louvres."""
    box(f, x0, y0, x1, y1, CAB)
    if stripe:
        f.hline(x0 + 1, x1 - 1, y0 + 1, YELLOW[0])
        f.hline(x0 + 1, x1 - 1, y0 + 2, YELLOW[1])
        for x in range(x0 + 2, x1 - 1, 3):
            f.put(x, y0 + 1, DARK)
            f.put(x + 1, y0 + 2, DARK)
    led(f, x0 + 2, y0 + 4, LIME, on)
    led(f, x0 + 4, y0 + 4, AMBER, False)
    for y in range(y0 + 6, y1, 2):
        f.hline(x0 + 2, x1 - 2, y, CAB[4])


def power_beam_transmitter(d, on=False):
    """A microwave power transmitter: a dish on a short pedestal with its
    cabinet behind it. d: 0 south, 1 north, 2 east, 3 west (the way the dish
    points). East and west are side views; south looks into the dish, north
    shows its back with the cabinet in front."""
    beam = (255, 196, 90, 120)
    if d >= 2:
        f = Canvas(flipx=(d == 3))
        f.rect(1, 28, 22, 29, CAST[1])
        f.hline(1, 22, 28, CAST[0])
        f.hline(1, 22, 29, CAST[3])
        # cabinet at the back, its top seen from above
        f.rect(1, 13, 9, 14, CAB[0])
        f.hline(1, 9, 14, CAB[1])
        beam_cabinet(f, 1, 15, 9, 27, on)
        f.hline(10, 13, 25, CABLE[1])
        f.put(10, 25, CABLE[0])
        # pedestal and tilt yoke
        vcyl(f, 14, 15, 17, 27, BLACK, rounded=False)
        f.hline(12, 19, 27, CAST[2])
        f.rect(13, 10, 17, 14, CAST[1])
        f.hline(13, 17, 10, CAST[0])
        f.vline(17, 11, 14, CAST[2])
        f.put(15, 12, BRASS[0])
        # the dish from the side: the convex back, the rim on the right
        for y in range(2, 23):
            t = (y - 12) / 10.0
            for x in range(18 + round(6 * t * t), 25):
                f.put(x, y, CAB[ramp_index((y - 2) / 20.0)])
            f.put(24, y, CAB[0] if y < 12 else CAB[2])
        f.hline(18, 23, 12, CAB[3])
        # feed horn on its struts, mouth toward the dish
        f.line(25, 3, 28, 10, STEEL[2])
        f.line(25, 21, 28, 14, STEEL[2])
        f.rect(28, 11, 30, 13, BRASS[1])
        f.hline(28, 30, 11, BRASS[0])
        f.hline(28, 30, 13, BRASS[2])
        f.pts(COPPER[1], (27, 11), (27, 13))
        f.put(27, 12, AMBER[0] if on else DARK)
        f.outline()
        if on:
            hx = 27 if d == 2 else 4
            halo(f, hx, 12, beam, 3.2, skip={(hx, 12)})
        f.shadow(2, 31, 24, 31)
        return f
    f = Canvas()
    cx, cy, rad = 15.5, 10.5, 9.6
    f.rect(8, 28, 23, 29, CAST[1])
    f.hline(8, 23, 28, CAST[0])
    f.hline(8, 23, 29, CAST[3])
    if d == 0:
        # cabinet behind the pedestal, showing either side of it
        box(f, 9, 17, 22, 27, CAB)
        f.hline(10, 21, 20, YELLOW[0])
        f.hline(10, 21, 21, YELLOW[1])
        led(f, 11, 23, LIME, on)
        led(f, 20, 23, AMBER, False)
        for y in (25,):
            f.hline(10, 12, y, CAB[4])
            f.hline(19, 21, y, CAB[4])
        vcyl(f, 14, 19, 17, 27, BLACK, rounded=False)
        # looking into the bowl: the lower right wall catches the light
        for y in range(0, 21):
            for x in range(5, 27):
                dist = math.hypot(x - cx, y - cy)
                if dist > rad:
                    continue
                n = ((x - cx) + (y - cy)) / rad
                if dist > rad - 1.2:
                    c = WHITE if n < 0.2 else CAB[3]
                else:
                    c = CAB[4] if n < -0.75 else CAB[3] if n < -0.35 else CAB[2] if n < 0.25 else CAB[1] if n < 0.8 else CAB[0]
                f.put(x, y, c)
        # four struts to the feed horn in the middle
        f.line(13, 8, 9, 4, STEEL[2])
        f.line(18, 8, 22, 4, STEEL[2])
        f.line(13, 13, 9, 17, STEEL[2])
        f.line(18, 13, 22, 17, STEEL[2])
        f.rect(14, 9, 17, 12, BRASS[1])
        f.hline(14, 17, 9, BRASS[0])
        f.vline(14, 9, 12, BRASS[0])
        f.hline(15, 17, 12, BRASS[2])
        f.vline(17, 10, 12, BRASS[2])
        f.rect(15, 10, 16, 11, DARK)
        if on:
            f.rect(15, 10, 16, 11, AMBER[1])
            f.put(15, 10, AMBER[0])
        f.outline()
        if on:
            halo(f, 15.5, 10.5, beam, 4.2,
                 skip={(x, y) for x in range(14, 18) for y in range(9, 13)})
        f.shadow(9, 31, 24, 31)
        return f
    # north: the back of the bowl, lit from the upper left
    for y in range(0, 21):
        for x in range(5, 27):
            dist = math.hypot(x - cx, y - cy)
            if dist > rad:
                continue
            n = ((x - cx) + (y - cy)) / rad
            if dist > rad - 1.2:
                c = CAB[1] if n < 0.2 else CAB[4]
            else:
                c = CAB[0] if n < -0.6 else CAB[1] if n < -0.1 else CAB[2] if n < 0.5 else CAB[3]
            f.put(x, y, c)
    for (x0, y0), (x1, y1) in (((12, 7), (9, 4)), ((19, 7), (22, 4)), ((12, 14), (9, 17)), ((19, 14), (22, 17))):
        f.line(x0, y0, x1, y1, CAB[3])
    box(f, 13, 8, 18, 13, CAST)
    f.pts(BRASS[1], (14, 9), (17, 12))
    vcyl(f, 14, 14, 17, 17, BLACK, rounded=False)
    # cabinet in front, its top seen from above
    f.rect(9, 16, 22, 17, CAB[0])
    f.hline(9, 22, 17, CAB[1])
    beam_cabinet(f, 9, 18, 22, 27, on)
    f.vline(15, 23, 26, CAB[3])
    f.pts(CAST[2], (14, 24), (17, 24))
    f.outline()
    if on:
        f.glow((255, 196, 90, 60), only=lambda x, y: y < 5)
    f.shadow(9, 31, 24, 31)
    return f


def rectenna(d, on=False):
    """A rectifying antenna: rows of small dipoles over a mesh ground plane
    in a steel frame, leaning back so its face looks up and toward d, with a
    junction box behind. d: 0 south, 1 north, 2 east, 3 west."""
    if d >= 2:
        f = Canvas(flipx=(d == 3))
        f.rect(3, 28, 26, 28, STEEL[1])
        f.hline(3, 26, 29, STEEL[2])
        f.pts(CAST[2], (4, 29), (25, 29))
        # back strut and prop
        f.line(11, 5, 6, 27, STEEL[2])
        f.line(17, 16, 12, 27, STEEL[2])
        f.vline(24, 26, 27, STEEL[2])
        # the panel on edge: frame, ground plane, dipoles standing off its face
        for y in range(3, 26):
            xc = round(24 - 12 * (25 - y) / 22.0)
            f.put(xc - 1, y, STEEL[1])
            f.put(xc, y, BOARD[1] if y % 2 else BOARD[2])
            if (y - 4) % 3 == 0:
                f.put(xc + 1, y, COPPER[0])
            if y in (3, 25):
                f.put(xc - 1, y, STEEL[0])
                f.put(xc, y, STEEL[0] if y == 3 else STEEL[2])
        # junction box on the strut, conduit to the panel, cable to ground
        f.line(9, 20, 19, 21, CABLE[1])
        box(f, 2, 17, 8, 24, CAB)
        led(f, 4, 19, LIME, on)
        led(f, 6, 19, LIME, on)
        f.hline(4, 6, 22, CAB[4])
        f.vline(5, 25, 27, CABLE[1])
        f.outline()
        f.shadow(4, 31, 27, 31)
        return f
    f = Canvas()
    if d == 0:
        # front legs, rail and feet
        for x in (6, 25):
            f.vline(x, 21, 28, STEEL[1])
            f.vline(x + 1, 21, 28, STEEL[2])
            f.hline(x - 1, x + 2, 29, CAST[2])
        f.hline(8, 24, 25, STEEL[2])
        # frame and mesh ground plane
        f.rect(4, 3, 28, 20, STEEL[1])
        f.hline(4, 28, 3, STEEL[0])
        f.vline(4, 3, 20, STEEL[0])
        f.vline(28, 4, 20, STEEL[2])
        f.hline(5, 28, 20, STEEL[2])
        for y in range(4, 20):
            for x in range(5, 28):
                f.put(x, y, BOARD[1] if (x + y) % 2 else BOARD[2])
        # staggered rows of dipoles, a diode at the middle of each
        for i, y in enumerate((5, 8, 11, 14, 17)):
            for k in range(5):
                x0 = (6, 8)[i % 2] + 4 * k
                f.put(x0, y, COPPER[0])
                f.put(x0 + 1, y, DARK)
                f.put(x0 + 2, y, COPPER[1])
        # junction box under the panel
        f.put(16, 21, CABLE[1])
        box(f, 12, 22, 20, 28, CAB)
        led(f, 14, 24, LIME, on)
        led(f, 16, 24, LIME, on)
        led(f, 18, 24, AMBER, False)
        f.hline(14, 18, 26, CAB[4])
        f.hline(21, 23, 27, CABLE[1])
        f.put(21, 27, CABLE[0])
        f.outline()
        f.shadow(6, 31, 29, 31)
        return f
    # north: the back of the frame, struts and the junction box toward us
    f.rect(4, 3, 28, 18, STEEL[1])
    f.hline(4, 28, 3, STEEL[0])
    f.vline(4, 3, 18, STEEL[0])
    f.vline(28, 4, 18, STEEL[2])
    f.hline(5, 28, 18, STEEL[2])
    for y in range(4, 18):
        for x in range(5, 28):
            f.put(x, y, CAST[2] if (x + y) % 2 else CAST[3])
    f.hline(5, 27, 6, STEEL[2])
    f.hline(5, 27, 15, STEEL[2])
    for x0, x1 in ((8, 6), (24, 26)):
        for x, y in f.line(x0, 6, x1, 28, STEEL[1]):
            f.put(x + 1, y, STEEL[2])
        f.hline(x1 - 1, x1 + 2, 29, CAST[2])
    f.hline(8, 24, 24, STEEL[2])
    f.vline(16, 16, 28, CABLE[1])
    f.vline(15, 16, 23, CABLE[0])
    box(f, 12, 8, 20, 14, CAB)
    led(f, 14, 10, LIME, on)
    led(f, 16, 10, LIME, on)
    led(f, 18, 10, AMBER, False)
    f.hline(14, 18, 12, CAB[4])
    f.outline()
    f.shadow(6, 31, 29, 31)
    return f


# ----------------------------------------------------------------- sheet

def states():
    """[(name, dirs, delay or None, frames)]. Frames of a multi-direction
    animation run south, north, east, west for frame 1, then frame 2, ..."""
    st = [
        ('mg_set', 4, None, [mg_set(d) for d in range(4)]),
        ('mg_set_on', 4, 1, [mg_set(d, i, True) for i in range(4) for d in range(4)]),
        ('rotary_converter', 4, None, [rotary_converter(d) for d in range(4)]),
        ('rotary_converter_on', 4, 1, [rotary_converter(d, i, True) for i in range(4) for d in range(4)]),
        ('alternator', 1, None, [alternator()]),
        ('alternator_on', 1, 1, [alternator(i, True) for i in range(4)]),
        ('step_up_transformer', 1, None, [step_up_transformer()]),
        ('substation', 1, None, [substation()]),
        ('concrete_pole', 1, None, [concrete_pole()]),
        ('fuse_box', 1, None, [fuse_box()]),
        ('fuse_box_blown', 1, None, [fuse_box(True)]),
        ('breaker', 1, None, [breaker('closed')]),
        ('breaker_open', 1, None, [breaker('open')]),
        ('breaker_tripped', 1, None, [breaker('tripped')]),
        ('isolator', 1, None, [isolator()]),
        ('isolator_open', 1, None, [isolator(True)]),
        ('mercury_arc_rectifier', 1, None, [mercury_arc_rectifier()]),
        ('mercury_arc_rectifier_on', 1, 2, [mercury_arc_rectifier(i, True) for i in range(4)]),
        ('synchroscope', 1, None, [synchroscope()]),
        ('synchroscope_on', 1, 3, [synchroscope_on(i) for i in range(8)]),
        ('synchroscope_sync', 1, None, [synchroscope(-90, 0, True)]),
        ('solid_state_rectifier', 1, None, [solid_state_rectifier()]),
        ('solid_state_rectifier_on', 1, None, [solid_state_rectifier(True)]),
        ('inverter', 1, None, [inverter()]),
        ('inverter_on', 1, None, [inverter(True)]),
        ('hvdc_station', 1, None, [hvdc_station()]),
        ('hvdc_station_on', 1, 5, [hvdc_station(i, True) for i in range(2)]),
        ('grid_panel', 1, None, [grid_panel()]),
        ('grid_panel_on', 1, None, [grid_panel(True)]),
        ('inductive_pad', 1, None, [inductive_pad()]),
        ('inductive_pad_on', 1, 5, [inductive_pad(i, True) for i in range(2)]),
        ('power_beam_transmitter', 4, None, [power_beam_transmitter(d) for d in range(4)]),
        ('power_beam_transmitter_on', 4, None, [power_beam_transmitter(d, True) for d in range(4)]),
        ('rectenna', 4, None, [rectenna(d) for d in range(4)]),
        ('rectenna_on', 4, None, [rectenna(d, True) for d in range(4)]),
        # wall-hung protection devices; appended so no earlier frame moves
        ('fuse_box_flush', 1, None, [fuse_box(flush=True)]),
        ('fuse_box_flush_blown', 1, None, [fuse_box(True, flush=True)]),
        ('breaker_flush', 1, None, [breaker('closed', flush=True)]),
        ('breaker_flush_open', 1, None, [breaker('open', flush=True)]),
        ('breaker_flush_tripped', 1, None, [breaker('tripped', flush=True)]),
        ('isolator_flush', 1, None, [isolator(flush=True)]),
        ('isolator_flush_open', 1, None, [isolator(True, flush=True)]),
        # cable-run switches (on = closed); appended so no earlier frame moves
        ('line_switch', 1, None, [line_switch()]),
        ('line_switch_off', 1, None, [line_switch(False)]),
        ('line_switch_flush', 1, None, [line_switch(flush=True)]),
        ('line_switch_flush_off', 1, None, [line_switch(False, flush=True)]),
        ('time_switch', 1, None, [time_switch()]),
        ('time_switch_off', 1, None, [time_switch(False)]),
        ('time_switch_flush', 1, None, [time_switch(flush=True)]),
        ('time_switch_flush_off', 1, None, [time_switch(False, flush=True)]),
        ('daylight_switch', 1, None, [daylight_switch()]),
        ('daylight_switch_off', 1, None, [daylight_switch(False)]),
        ('daylight_switch_flush', 1, None, [daylight_switch(flush=True)]),
        ('daylight_switch_flush_off', 1, None, [daylight_switch(False, flush=True)]),
    ]
    return st


def build_sheet(st, w=32, h=32, cols=COLS):
    frames = [fr for _, _, _, group in st for fr in group]
    cols = min(cols, len(frames))
    rows = -(-len(frames) // cols)
    sheet = Image.new('RGBA', (w * cols, h * rows), (0, 0, 0, 0))
    for i, fr in enumerate(frames):
        sheet.paste(fr.image(), ((i % cols) * w, (i // cols) * h))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = %d\n\theight = %d\n' % (w, h)
    for name, dirs, delay, group in st:
        count = len(group) // dirs
        assert count * dirs == len(group), name
        text += 'state = "%s"\n\tdirs = %d\n\tframes = %d\n' % (name, dirs, count)
        if count > 1:
            text += '\tdelay = %s\n' % ','.join([str(delay)] * count)
    text += '# END DMI\n'
    return sheet, text


def write_dmi(path, st, w=32, h=32):
    sheet, text = build_sheet(st, w, h)
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    sheet.save(path, format='PNG', pnginfo=meta)


def check(path, st, w=32, h=32):
    sheet, text = build_sheet(st, w, h)
    old = Image.open(path)
    if old.info.get('Description') != text:
        sys.exit('%s: state list differs from the generator' % path)
    if old.size != sheet.size or ImageChops.difference(old.convert('RGBA'), sheet).getbbox():
        sys.exit('%s: pixels differ from the generator' % path)
    print('%s matches the generator' % path)


def floor_tile(w=32, h=32):
    """A neutral grey paving tile for the review sheet."""
    tile = Image.new('RGBA', (w, h), (122, 124, 120, 255))
    for y in range(h):
        for x in range(w):
            if x % 32 == 0 or y % 32 == 0:
                tile.putpixel((x, y), (134, 136, 132, 255))
            elif x % 32 == 31 or y % 32 == 31:
                tile.putpixel((x, y), (108, 110, 106, 255))
            elif grain(x, y, 9) == 0:
                tile.putpixel((x, y), (117, 119, 115, 255))
    return tile


def preview(path, groups, scale=4, width=1720):
    """Every state at 4x on floor tiles with its name, directions (south,
    north, east, west, left to right) and frame count; an animation shows
    its first frame. `groups` is [(states, w, h)]."""
    pad, label = 8, 24
    items = []
    for st, w, h in groups:
        for name, dirs, delay, group in st:
            strip = Image.new('RGBA', (w * dirs, h))
            for d in range(dirs):
                strip.paste(floor_tile(w, h), (d * w, 0))
                strip.alpha_composite(group[d].image(), (d * w, 0))
            note = '%d dir%s' % (dirs, 's' if dirs > 1 else '')
            if len(group) > dirs:
                note += ', %d frames' % (len(group) // dirs)
            items.append((name, note, strip.resize((strip.width * scale, strip.height * scale), Image.NEAREST)))
    rows, row, x = [], [], pad
    for it in items:
        cell = max(it[2].width, 6 * max(len(it[0]), len(it[1])) + 4)
        if row and x + cell + pad > width:
            rows.append(row)
            row, x = [], pad
        row.append((x, cell, it))
        x += cell + pad
    rows.append(row)
    height = pad + sum(max(it[2].height for _, _, it in r) + label + pad for r in rows)
    sheet = Image.new('RGBA', (width, height), (52, 54, 58, 255))
    draw = ImageDraw.Draw(sheet)
    y = pad
    for r in rows:
        tall = max(it[2].height for _, _, it in r)
        for x, cell, (name, note, im) in r:
            sheet.paste(im, (x, y + tall - im.height))
            draw.text((x, y + tall + 1), name, fill=(240, 240, 236, 255))
            draw.text((x, y + tall + 12), note, fill=(170, 174, 180, 255))
        y += tall + label + pad
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    sheet.save(path)


if __name__ == '__main__':
    st = states()
    if '--check' in sys.argv:
        check(SHEET, st)
    else:
        write_dmi(SHEET, st)
    if '--preview' in sys.argv:
        import create_power_pylon
        preview(sys.argv[sys.argv.index('--preview') + 1],
                [(st, 32, 32), (create_power_pylon.states(), 32, 64)])
