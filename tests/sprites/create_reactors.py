"""Hand-placed sprites for the nuclear fuel cycle: the graphite pile, Magnox,
CANDU and light water reactors, the uranium mill, the fuel bench, the spent
fuel pool, the dry cask, the heavy water plant, the steam generator, the
conversion plant, the centrifuge cascade, the pool-type research reactor, the
compact sealed reactor module, the naval propulsion plant and their items:

  icons/obj/reactors.dmi (32x32, one direction per state).

  Structures
      graphite_pile           a 1940s graphite pile: a cube of thick grey
                              concrete shield, its steel-framed loading face a
                              grid of small square fuel-channel mouths, three
                              control rod ends standing out of the right side,
                              a charging catwalk and ladder, a lamp box. Idle.
      graphite_pile_on        3 frames, delay 3: a faint blue-white glow deep
                              in a few channels, the lamp lit green, warm air
                              shimmering over the top.
      graphite_pile_melted    the shield cracked, a corner fallen away, soot,
                              glowing orange-red slag oozing out of the
                              channels and pooling at the foot, the catwalk
                              broken, the rods bent, a wisp of smoke.
      graphite_pile_entombed  the pile buried under a stepped grey concrete
                              sarcophagus with a yellow-black trefoil sign.
      uranium_mill            a small ore mill on a concrete plinth: a hopper
                              over a jaw crusher, a round leach tank with its
                              stirrer, a brick drying kiln with a short iron
                              chimney; yellow dust on everything.
      fuel_bench              a steel workbench carrying a glovebox (a glass
                              box with two black glove ports), a small hand
                              press and slug cans.
      fuel_pool               seen from above, floor level: a sunken pool of
                              deep blue water inside a steel rim at the cell
                              edges, an empty fuel rack on the bottom.
      fuel_pool_full          the same with fuel elements in the rack glowing
                              a faint Cherenkov blue.
      dry_cask                a squat upright concrete cask with a bolted steel
                              lid, two lifting lugs and a trefoil sign.
      dry_cask_open           the same with the lid lying beside it and the
                              dark steel liner showing.
      debris                  floor level: scattered scorched rubble with a few
                              glowing specks; most of the tile is clear.
      magnox_reactor          a 1950s gas-cooled graphite reactor: a squat steel
                              pressure vessel standing in a square concrete
                              biological shield, the charge face on top a grid
                              of standpipe caps, two fat CO2 ducts running out
                              to the tile edges, a refuelling gantry stub. Idle.
      magnox_reactor_on       3 frames, delay 3: standpipe lamps lit amber, the
                              status lamp green, warm air over the ducts.
      magnox_reactor_melted   the vessel split and the shield cracked, slag
                              running down from the charge face and pooling,
                              a duct burst, the gantry torn away, smoke.
      magnox_reactor_entombed a tall concrete block on a slab, the duct stubs
                              plugged as buttresses, a trefoil sign.
      candu_reactor           a 1960s heavy water reactor: a steel calandria
                              drum lying in a concrete vault, its round end
                              face a grid of fuel channel end-fittings, a
                              yellow fuelling machine on a rail across the
                              mouth, a blue-grey heavy-water header. Idle.
      candu_reactor_on        3 frames, delay 3: a faint Cherenkov blue at a few
                              channel ends, the lamps lit.
      candu_reactor_melted    the drum split, slag oozing from the channels and
                              pooling on the vault floor, the header torn out,
                              the vault cracked, soot and smoke.
      candu_reactor_entombed  the vault poured full: a concrete barrel on a
                              slab with a trefoil sign.
      heavy_water_plant       two slim steel exchange towers with ladders, pipe
                              bridges and a catwalk between them, a feed tank
                              and a brick pump house, on a concrete plinth.
      heavy_water_plant_on    3 frames, delay 4: a wisp of steam at the short
                              tower's vent, the beacon and door lamp lit.
      lwr_reactor             a 1970s pressurised light water reactor: a pale
                              grey-white concrete containment, a round dome on
                              a buttressed cylinder, a round steel equipment
                              hatch with a lamp box beside it, a personnel
                              door, a red aircraft warning lamp on the crown.
                              Idle.
      lwr_reactor_on          3 frames, delay 3: the warning lamp blinking, the
                              status lamp by the hatch green, warm air
                              shimmering over the dome.
      lwr_reactor_melted      the crown of the dome broken open and blackened,
                              an orange glow inside, a plume of smoke and
                              steam, the hatch blown in, the wall cracked,
                              pieces of the dome lying at the foot.
      lwr_reactor_entombed    a stepped sarcophagus climbing to one side: a
                              slab, a block with a trefoil sign and raking
                              props, a taller block with a buttress wall.
      steam_generator         a tall slim upright steel vessel on a concrete
                              pad: the steam drum over a narrower tube shell,
                              the outlet nozzle on top, a fat hot-leg pipe stub
                              at its base, a sight glass, a dial gauge and a
                              lamp box on a stand. Idle.
      steam_generator_on      3 frames, delay 3: a wisp of steam at the top
                              outlet, the gauge lamp lit.
      conversion_plant        a chemical plant on a plinth striped yellow and
                              white: a flanged fluorination reactor with a
                              hopper of green salt, a cold trap white with
                              frost, the off-gas line and a vent stack, a row
                              of small product cylinders under a manifold.
                              Idle.
      conversion_plant_on     3 frames, delay 4: the green and amber lamps lit,
                              a faint wisp at the vent stack.
      centrifuge_cascade      seen from above, floor level: four rows of tall
                              slim silver centrifuges (round pale caps in dark
                              rims) on a grey floor, a pipe header along each
                              row, a control box in the last place. Idle.
      centrifuge_cascade_on   3 frames, delay 2: a glint going round each
                              rotor cap, the control box lamp lit.
      research_reactor        a pool-type research reactor: a round open pool
                              of deep blue water in a raised square concrete
                              surround with a steel railing, a bridge across
                              it carrying three control rod drives and a lamp
                              box, the core a small dark grid deep in the
                              water, a beam port plug in the front face. Idle.
      research_reactor_on     3 frames, delay 3: the core glowing Cherenkov
                              blue, pulsing gently brighter and dimmer, the
                              bridge lamp lit.
      research_reactor_melted the water murky and steaming, an orange glow at
                              the core, the bridge broken and a drive gone,
                              the surround cracked and sooty, rails torn off.
      research_reactor_entombed  the pool poured full under a low round cap of
                              two shallow steps with a steel plug, standing
                              on the old square surround, a trefoil sign.
      compact_reactor         a compact sealed reactor module for remote bases:
                              a squat, heavily shielded steel cylinder lying in
                              a skid striped yellow and black, a lifting eye in
                              the plate at each end of the skid, a thick bolted
                              hatch plate on top over the sealed core, the hot
                              (red band) and cold (blue band) leg stubs out of
                              the right head, a control box with a lamp. Idle.
      compact_reactor_on      3 frames, delay 3: the status lamp green and
                              blinking, a faint heat shimmer over the hatch.
      compact_reactor_melted  the hatch plate thrown aside and the core glowing
                              in the opening, the barrel cracked and sooty,
                              slag running down it and pooling on the skid,
                              the hot leg burst, smoke.
      compact_reactor_entombed  the module cast solid in its own skid: a long
                              low concrete block with raked ends and two
                              cast-in lifting hoops, the striped skid still
                              showing under it, a trefoil sign.
      naval_reactor           a ship's propulsion plant in its engine room: a
                              naval grey bulkhead box (the reactor compartment)
                              with a round shielded hatch and a trefoil sign,
                              a lagged steam main to a dark green geared
                              turbine set - the turbine casing, the reduction
                              gear box, a propeller shaft stub running off the
                              right edge of the tile. Idle.
      naval_reactor_on        3 frames, delay 2: highlight bands sliding along
                              the turning shaft, the turbine casing lamp lit,
                              a faint shimmer over the machinery.

  Items
      fuel_slug               a short uranium slug in its aluminium can.
      fuel_slug_spent         the same, discoloured, with a faint blue-white
                              glow round it.
      yellowcake              a small open drum heaped with yellow powder.
      waste                   a lumpy grey sack with a trefoil, a faint orange
                              glow at its tied mouth.
      magnox_element          a long thin magnesium-alloy can with spiral fins.
      magnox_element_spent    the same, darkened and heat-stained, with a faint
                              blue-white glow round it.
      candu_bundle            a short fat bundle of thin zirconium rods between
                              two end plates, the near plate showing.
      candu_bundle_spent      the same, darkened, with the faint glow.
      heavy_water             a blue steel drum with a white band and a mark.
      uf6_cylinder            a stubby steel transport cylinder lying on its
                              side, grey-white, a yellow painted band, a valve
                              cover on the near end.
      enriched_uranium        a small open steel tray heaped with black-brown
                              uranium oxide pellets.
      lwr_assembly            a long square fuel assembly: thin zircaloy rods
                              held by three spacer grids between a bottom
                              nozzle on feet and a top nozzle, pale silver.
      lwr_assembly_spent      the same, darkened and heat-stained, with the
                              faint blue-white glow round it.
      triga_element           a slim steel-clad research reactor fuel rod, a
                              single rod with a bottom pin and a grapple knob;
                              shorter and slimmer than the LWR assembly.
      triga_element_spent     the same, darkened and heat-stained, with the
                              faint blue-white glow round it.
      irradiation_capsule     a small sealed aluminium capsule standing on
                              end: a rounded cylinder with a knurled screw cap
                              and a hook eye for lowering it into a pool.
      isotope_heat_source     a small squat heat source in a ribbed lead-grey
                              shielded casing, a faint warm orange glow at the
                              seams between its ribs, a trefoil dot.
      sealed_core             a sealed reactor core cartridge: a fat stubby
                              steel canister standing on end, heavy bolted end
                              caps, a lifting bail on top, a yellow trefoil
                              band round the middle.
      sealed_core_spent       the same, darkened and heat-stained, with the
                              faint blue-white glow round it.

Every pixel is placed by this script from the fixed palettes below (Pillow
only); no external or generated artwork. The iron, plate, brick and concrete
ramps are those of tests/sprites/create_steam_power.py (the furnace iron of
icons/obj/engines32.dmi, the concrete halfwall of icons/obj/structures.dmi), so
the reactor stands beside the boilers and turbines it feeds. Light comes from
the upper left; each object gets the same near-black outline. The pool and the
debris lie under people: the pool keeps its rim at the cell edges. The
centrifuge cascade fills its cell edge to edge with its own kerb.

Run with Pillow to reproduce the sheet:

    python3 tests/sprites/create_reactors.py [--out icons/obj/reactors.dmi]
        [--check] [--preview <png> [--preview-states <prefix,prefix,...>]]

`--check` verifies the sheet at --out matches. Released under Civ13 AGPL-3.0.
"""
import io
import math
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_OUT = ROOT / 'icons/obj/reactors.dmi'

SIZE = 32
FRAMES = 3
DELAY = 3
PLANT_DELAY = 4                                      # the heavy water plant turns over more slowly
SPIN_DELAY = 2                                       # the centrifuges spin fast

# furnace / pipe iron, light to dark
IRON = [(112, 112, 112), (95, 95, 95), (81, 81, 81), (69, 69, 69), (60, 60, 60), (49, 49, 49), (40, 40, 40),
        (28, 28, 28)]
OUTLINE = (21, 21, 21)
PLATE = [(98, 91, 80), (81, 75, 66), (72, 67, 60), (56, 54, 54), (40, 37, 34)]
BRICK = [(124, 60, 40), (98, 44, 28), (80, 34, 21), (66, 27, 17), (49, 20, 13)]
MORTAR = (58, 44, 38)
BRASS = [(214, 182, 96), (160, 128, 58), (104, 84, 44)]
HOLE = (14, 12, 12)
FIRE = [(255, 226, 110), (250, 160, 40), (214, 86, 22), (132, 40, 14)]
GLOW = (246, 132, 36)
SOOT = (12, 11, 11)
# poured concrete: the greys of the concrete halfwall in icons/obj/structures.dmi
CONC = [(172, 171, 169), (160, 160, 160), (142, 139, 138), (126, 124, 122), (109, 108, 107), (86, 84, 79),
        (64, 62, 59)]
# bright machined / stainless steel
STEEL = [(206, 210, 214), (176, 182, 188), (146, 152, 160), (118, 124, 132), (92, 98, 106), (68, 72, 80),
         (46, 50, 56)]
# the aluminium fuel can
ALU = [(232, 234, 236), (204, 208, 212), (174, 178, 184), (142, 146, 154), (110, 114, 122), (80, 84, 92),
       (56, 58, 66)]
# a spent can: heat-stained, dull
SPENT = [(150, 146, 150), (124, 118, 122), (100, 94, 100), (80, 74, 82), (62, 58, 66), (46, 42, 50),
         (32, 30, 36)]
GRAPHITE = [(74, 76, 80), (58, 60, 64), (44, 46, 50), (32, 33, 37)]
GLASS = [(196, 226, 232), (150, 196, 208), (112, 160, 176), (84, 128, 146)]
RUBBER = [(48, 46, 46), (26, 25, 25), (12, 12, 12)]
# pool water, shallow to deep
WATER = [(70, 140, 206), (44, 108, 184), (30, 84, 160), (22, 64, 134), (16, 48, 106), (11, 34, 80),
         (8, 24, 58)]
CHERENKOV = [(214, 246, 255), (130, 214, 255), (72, 170, 250), (44, 124, 226)]
YELLOW = [(255, 232, 92), (240, 204, 40), (206, 164, 22), (160, 122, 16), (112, 84, 14)]
SIGN_Y = (238, 200, 36)
SIGN_K = (22, 20, 16)
SACK = [(158, 158, 152), (134, 134, 130), (112, 112, 110), (92, 92, 92), (72, 72, 74), (54, 54, 58)]
RED = [(196, 56, 42), (146, 36, 28), (94, 24, 20)]
LIQUOR = [(214, 206, 70), (170, 160, 44), (122, 116, 36)]
TANK = [(132, 150, 140), (106, 124, 116), (84, 100, 94), (66, 80, 76), (50, 62, 60), (38, 46, 46)]
# the steam engine's dark machine green (engines32.dmi)
GREEN = [(66, 98, 74), (51, 77, 58), (43, 66, 49), (37, 56, 44), (32, 47, 35), (24, 35, 27)]
LAMP_ON = (96, 236, 104)
LAMP_OFF = (28, 60, 34)
SMOKE = (70, 68, 68)


def noise(x, y, seed=0):
    """A fixed pseudo-random number 0..255, the same on every run."""
    v = ((x * 73856093) ^ (y * 19349663) ^ (seed * 2654435761)) & 0xffffffff
    v = ((v ^ (v >> 13)) * 1274126177) & 0xffffffff
    return ((v ^ (v >> 16)) >> 4) & 255


def step(ramp, i):
    return ramp[max(0, min(len(ramp) - 1, int(i)))]


def mix(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


class Tile(object):
    """A 32x32 canvas of opaque pixels; soft effects are laid on afterwards."""

    def __init__(self):
        self.im = Image.new('RGBA', (SIZE, SIZE))
        self.px = self.im.load()

    def put(self, x, y, col, alpha=255):
        if 0 <= x < SIZE and 0 <= y < SIZE:
            self.px[x, y] = tuple(col) + (alpha,)

    def clear(self, x, y):
        if 0 <= x < SIZE and 0 <= y < SIZE:
            self.px[x, y] = (0, 0, 0, 0)

    def get(self, x, y):
        if 0 <= x < SIZE and 0 <= y < SIZE and self.px[x, y][3]:
            return self.px[x, y][:3]
        return None

    def rect(self, x0, y0, x1, y1, col):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.put(x, y, col)

    def tint(self, x, y, col, t):
        """Shift an existing pixel toward a colour; clear pixels stay clear."""
        old = self.get(x, y)
        if old is not None:
            self.put(x, y, mix(old, col, t))

    def outline(self, col=OUTLINE):
        """Ring the drawn shape with the near-black edge the other machines have."""
        edge = []
        for y in range(SIZE):
            for x in range(SIZE):
                if self.px[x, y][3]:
                    continue
                if any(self.get(x + dx, y + dy) is not None for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                    edge.append((x, y))
        for x, y in edge:
            self.put(x, y, col)
        return edge

    def veil(self, x, y, col, alpha):
        """Lay a translucent pixel over whatever is there (steam, glow)."""
        if not (0 <= x < SIZE and 0 <= y < SIZE):
            return
        old = self.px[x, y]
        if old[3] == 255:
            self.put(x, y, mix(old[:3], col, alpha / 255.0))
        elif alpha > old[3]:
            self.put(x, y, col, alpha)


# ------------------------------------------------------------ shared parts --

def concrete(t, x0, y0, x1, y1, base, seed, lifts=0):
    """A cast concrete face: weathered, lit on its left arris, lift lines of the pour."""
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            s = base
            if x == x0:
                s -= 1
            elif x == x1:
                s += 1
            col = step(CONC, s)
            n = noise(x, y, seed)
            if n < 40:
                col = mix(col, CONC[6], 0.16)
            elif n > 222:
                col = mix(col, CONC[0], 0.22)
            if lifts and (y - y0) % lifts == lifts - 1:
                col = mix(col, CONC[6], 0.18)
            t.put(x, y, col)


def bricks(t, x0, y0, x1, y1, seed=0):
    """Courses two pixels high, joints staggered, lit on the top edge."""
    for y in range(y0, y1 + 1):
        course = (y - y0) // 2
        upper = (y - y0) % 2 == 0
        for x in range(x0, x1 + 1):
            joint = (x - x0 + course * 3) % 5 == 0
            tone = 2 + (noise((x - x0 + course * 3) // 5, course, 20 + seed) % 3 == 0)
            t.put(x, y, MORTAR if joint else step(BRICK, tone - 1 if upper else tone + 1))


def round_shade(nx):
    """Shade index across an upright round body, -1 at its left edge to 1 at its right."""
    for limit, s in ((-0.84, 3), (-0.60, 1), (-0.28, 0), (0.02, 1), (0.34, 2), (0.62, 3), (0.84, 4)):
        if nx < limit:
            return s
    return 5


def roll(f):
    """Shade index down a horizontal round body, 0 at its top edge to 1 underneath."""
    for limit, s in ((0.10, 3), (0.22, 1), (0.40, 0), (0.54, 1), (0.66, 2), (0.78, 3), (0.90, 5)):
        if f < limit:
            return s
    return 6


def drum(t, cx, rx, top, bot, ry, shade):
    """An upright cylinder wall; shade(nx, w, x) gives the colour w pixels below the top."""
    for x in range(int(math.floor(cx - rx)), int(math.ceil(cx + rx))):
        nx = (x + 0.5 - cx) / rx
        if abs(nx) > 1:
            continue
        e = ry * math.sqrt(max(0.0, 1 - nx * nx))
        for y in range(SIZE):
            d = y + 0.5 - e
            if top <= d < bot:
                t.put(x, y, shade(nx, d - top, x))


def disc(t, cx, cy, rx, ry, colour):
    """A filled ellipse; colour(fx, fy, r) with fx, fy in -1..1."""
    for y in range(int(math.floor(cy - ry)) - 1, int(math.ceil(cy + ry)) + 1):
        for x in range(int(math.floor(cx - rx)) - 1, int(math.ceil(cx + rx)) + 1):
            fx, fy = (x + 0.5 - cx) / rx, (y + 0.5 - cy) / ry
            r = math.hypot(fx, fy)
            if r <= 1.0:
                col = colour(fx, fy, r)
                if col is not None:
                    t.put(x, y, col)


def column(t, x0, x1, y0, y1, ramp):
    """An upright pipe, lit from the left."""
    table = {1: (1,), 2: (0, 3), 3: (1, 0, 4), 4: (1, 0, 2, 5)}[x1 - x0 + 1]
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            t.put(x, y, step(ramp, table[x - x0]))


TREFOIL_7 = ('.YYYYY.',
             'YKKYKKY',
             'YYKYKYY',
             'YYYKYYY',
             'YYYYYYY',
             'YYYKYYY',
             '.YKKKY.')
TREFOIL_5 = ('KKYKK',
             'YKYKY',
             'YYYYY',
             'YYKYY',
             'YKKKY')


def trefoil(t, x, y, big=True):
    """The yellow-black radiation sign: a hub and three blades."""
    for dy, row in enumerate(TREFOIL_7 if big else TREFOIL_5):
        for dx, c in enumerate(row):
            if c != '.':
                t.put(x + dx, y + dy, SIGN_Y if c == 'Y' else SIGN_K)


def glow(t, cx, cy, radius, strength, col=GLOW, skip=()):
    """Light thrown on the surfaces around a bright spot."""
    for y in range(SIZE):
        for x in range(SIZE):
            if (x, y) in skip:
                continue
            r = math.hypot(x + 0.5 - cx, y + 0.5 - cy)
            if r < radius and t.get(x, y) not in (None, OUTLINE):
                t.tint(x, y, col, strength * (1.0 - r / radius))


def soot(t, cx, cy, radius, seed, strength=0.5):
    for y in range(SIZE):
        for x in range(SIZE):
            r = math.hypot((x + 0.5 - cx), (y + 0.5 - cy) * 0.8)
            if r < radius and t.get(x, y) is not None:
                k = (1.0 - r / radius) * (0.6 + noise(x, y, seed) / 255.0 * 0.7)
                t.tint(x, y, SOOT, min(0.85, strength * k * 1.6))


def crack(t, points, wide=False):
    """A jagged dark crack with a pale broken lip on its lit side."""
    cells = []
    for (xa, ya), (xb, yb) in zip(points, points[1:]):
        n = max(abs(xb - xa), abs(yb - ya), 1)
        for i in range(n + 1):
            cells.append((int(round(xa + (xb - xa) * i / float(n))), int(round(ya + (yb - ya) * i / float(n)))))
    cells = list(dict.fromkeys(cells))
    for i, (x, y) in enumerate(cells):
        if (x - 1, y) not in cells and t.get(x - 1, y) is not None and i % 3 == 0:
            t.tint(x - 1, y, CONC[0], 0.5)
    for i, (x, y) in enumerate(cells):
        if t.get(x, y) is not None:
            t.put(x, y, HOLE)
            if wide and 1 < i < len(cells) - 2 and i % 2 == 0 and t.get(x + 1, y) is not None:
                t.put(x + 1, y, HOLE)


def smoke(t, x, y, height, seed):
    """A grey wisp drifting up and to the right from (x, y)."""
    for dy in range(height):
        drift = (dy * dy) // 14 + (noise(dy, 0, seed) > 150)
        spread = 1 if 1 < dy < height - 2 else 0
        for dx in range(-spread, spread + 1):
            n = noise(x + dx, dy, seed)
            if spread and n < 70:
                continue
            a = 200 - dy * (150 // max(1, height)) - abs(dx) * 50 + n // 8
            t.veil(x + drift + dx, y - dy, SMOKE if dy < height // 2 else (104, 102, 100), max(40, min(215, a)))


# ------------------------------------------------------------ graphite pile --

GP_X0, GP_X1 = 2, 25                                  # the shield block
GP_TOP, GP_FRONT, GP_BOT = 4, 9, 29
GP_COLS = (9, 12, 15, 18, 21)                         # channel mouths, two pixels square
GP_ROWS = (12, 15, 18, 21)
GP_RODS = (12, 16, 20)
GP_LAMP = (4, 12)
GP_LIT = ((1, 1), (3, 2), (2, 0), (0, 3))             # (col, row) of the channels seen glowing
GP_SLAG = ((1, 1, 5), (2, 2, 4), (3, 0, 9), (0, 3, 2), (4, 2, 3), (3, 3, 2))   # (col, row, run of the ooze)


def graphite_pile(mode='idle', frame=0):
    t = Tile()
    melted = mode == 'melted'
    # the shield: a lit top face and the front face below it
    concrete(t, GP_X0, GP_TOP, GP_X1, GP_FRONT - 1, 1, 11)
    for x in range(GP_X0, GP_X1 + 1):
        t.tint(x, GP_TOP, CONC[0], 0.6)
        t.tint(x, GP_FRONT - 1, CONC[3], 0.25)
    for x, y in ((8, 6), (13, 6), (18, 6)):          # plugged safety-rod ports in the top
        t.put(x, y, CONC[5])
        t.put(x + 1, y, CONC[3])
    concrete(t, GP_X0, GP_FRONT, GP_X1, GP_BOT, 3, 12, lifts=7)
    for x in range(GP_X0, GP_X1 + 1):
        t.put(x, GP_FRONT, CONC[0] if x < 20 else CONC[1])    # the top arris catches the light
    for y in range(GP_TOP, GP_BOT + 1):                       # the block turns away at the right
        t.tint(GP_X1, y, CONC[6], 0.35)
        t.tint(GP_X1 - 1, y, CONC[6], 0.15)
    # the loading face: graphite behind a steel frame, sunk into the shield
    t.rect(7, 10, 24, 24, IRON[2])
    for x in range(7, 25):
        t.put(x, 10, IRON[0])
        t.put(x, 24, IRON[5])
    for y in range(11, 24):
        t.put(7, y, IRON[1])
        t.put(24, y, IRON[5])
    t.rect(8, 11, 23, 23, GRAPHITE[1])
    for x in range(8, 24):
        t.put(x, 11, GRAPHITE[3])                    # the frame's shadow on the sunk face
    for y in range(11, 24):
        t.put(8, y, GRAPHITE[3])
    for ry in GP_ROWS:
        for cx in GP_COLS:
            t.rect(cx, ry, cx + 1, ry + 1, HOLE)
            t.put(cx, ry + 2, GRAPHITE[0])           # the lower lip of each mouth
            t.put(cx + 1, ry + 2, GRAPHITE[0])
            t.put(cx + 2, ry + 1, GRAPHITE[2])
    # control rod ends out of the right side, in their sleeves
    for i, y in enumerate(GP_RODS):
        t.put(26, y - 1, IRON[1])
        t.put(26, y, IRON[2])
        t.put(26, y + 1, IRON[5])
        if melted and i == 1:
            continue                                 # this one has gone
        droop = 1 if melted and i == 2 else 0
        for x in range(27, 30):
            d = droop * (x - 27)
            t.put(x, y + d, STEEL[0])
            t.put(x, y + 1 + d, STEEL[4])
        if not (melted and i == 0):
            t.put(30, y + droop * 3, RED[0])
            t.put(30, y + 1 + droop * 3, RED[2])
    # the lamp box
    t.rect(3, 11, 5, 14, PLATE[2])
    for x in range(3, 6):
        t.put(x, 11, PLATE[0])
        t.put(x, 14, PLATE[4])
    t.put(GP_LAMP[0], GP_LAMP[1], LAMP_ON if mode == 'on' else LAMP_OFF)
    if mode == 'on' and frame == 1:
        t.put(GP_LAMP[0], GP_LAMP[1], mix(LAMP_ON, (255, 255, 255), 0.3))
    t.put(GP_LAMP[0], GP_LAMP[1] + 1, BRASS[1])
    # the foot of the shield in the catwalk's shade, then the catwalk and ladder
    for y in range(27, GP_BOT + 1):
        for x in range(GP_X0, GP_X1 + 1):
            t.tint(x, y, CONC[6], 0.4)
    gap = range(13, 20) if melted else ()
    for x in range(1, 27):
        if x in gap:
            continue
        t.put(x, 25, STEEL[1] if x % 2 else STEEL[2])
        t.put(x, 26, IRON[6])
    for x in (7, 15, 23):                            # brackets under it
        if x not in gap:
            t.put(x, 27, IRON[6])
            t.put(x + 1, 27, IRON[7])
    for x in (1, 26):                                # the stubs of a handrail
        if not (melted and x == 26):
            for y in range(22, 25):
                t.put(x, y, STEEL[2] if y > 22 else STEEL[0])
    for y in range(26, 31):
        t.put(3, y, STEEL[1])
        t.put(5, y, STEEL[4])
        if y % 2 == 0:
            t.put(4, y, STEEL[2])
        else:
            t.put(4, y, CONC[6] if y < 30 else IRON[7])
    if mode == 'on':
        for i, (c, r) in enumerate(GP_LIT):
            x, y = GP_COLS[c], GP_ROWS[r]
            k = (i + frame) % 3                      # each channel breathes in its own time
            if i == 3 and frame == 2:
                continue                             # the faintest one drops out for a frame
            t.put(x, y, step(CHERENKOV, 1 + k))
            t.put(x + 1, y, step(CHERENKOV, 2 + (k == 2)))
            t.put(x, y + 1, step(CHERENKOV, 2 + (k > 0)))
            t.put(x + 1, y + 1, mix(CHERENKOV[3], HOLE, 0.3 + 0.2 * k))
    if melted:
        soot(t, 15.0, 17.0, 11.0, 91, 0.3)
        soot(t, 19.0, 6.0, 5.0, 92, 0.14)
        for x, y0, n in ((9, 9, 3), (12, 8, 4), (15, 9, 2), (18, 7, 5), (21, 9, 3)):
            for y in range(y0 - n + 2, y0 + 2):      # scorch licking up over the loading face
                t.tint(x, y, SOOT, 0.45)
                t.tint(x + 1, y + 1, SOOT, 0.3)
        pool = {}
        for c, r, run in GP_SLAG:
            x, y = GP_COLS[c], GP_ROWS[r]
            t.put(x, y, FIRE[0])
            t.put(x + 1, y, FIRE[1])
            t.put(x, y + 1, FIRE[1])
            t.put(x + 1, y + 1, FIRE[2])
            for d in range(run):                     # the ooze running down the face
                yy = y + 2 + d
                if yy > 29:
                    break
                t.put(x + (d % 5 == 4), yy, step(FIRE, 1 + (d * 3) // max(1, run)))
                if d < run // 2:
                    t.put(x + 1, yy, step(FIRE, 2 + (d > 1)))
            pool[x] = True
        for x in range(9, 23):                       # slag pooled at the foot
            h = 1 + (noise(x, 3, 93) > 90) + (11 < x < 20)
            for y in range(30 - h, 31):
                k = (30 - y) + (noise(x, y, 94) > 150)
                t.put(x, y, step(FIRE, 3 - min(3, k)) if y > 30 - h else FIRE[3])
        t.put(13, 26, FIRE[2])                       # the catwalk's sagging, glowing ends
        t.put(13, 27, FIRE[3])
        t.put(19, 26, FIRE[3])
        crack(t, ((5, 4), (6, 7), (4, 10), (6, 13), (5, 17), (7, 20)), wide=True)
        crack(t, ((16, 4), (17, 6), (15, 8), (16, 10)))
        crack(t, ((25, 12), (23, 14), (24, 17), (22, 20), (24, 24), (23, 28)), wide=True)
        crack(t, ((2, 22), (4, 23), (5, 26)))
        for x, y in ((25, 4), (24, 4), (25, 5), (23, 4), (25, 6), (24, 5), (25, 7), (22, 4)):
            t.clear(x, y)                            # a corner of the shield has fallen away
        t.put(24, 6, CONC[5])
        t.put(23, 5, CONC[5])
        t.put(GP_LAMP[0], GP_LAMP[1], HOLE)
    t.outline()
    if mode == 'on':
        for i, (c, r) in enumerate(GP_LIT):
            if i == 3 and frame == 2:
                continue
            x, y = GP_COLS[c], GP_ROWS[r]
            mouth = set((x + dx, y + dy) for dx in (0, 1) for dy in (0, 1))
            glow(t, x + 1.0, y + 1.0, 2.9, 0.42 - 0.08 * ((i + frame) % 3), CHERENKOV[2], skip=mouth)
        for dx, dy in ((1, 0), (-1, 0), (0, -1)):
            t.tint(GP_LAMP[0] + dx, GP_LAMP[1] + dy, LAMP_ON, 0.3)
        for x in range(4, 24):                       # warm air shimmering off the top
            for y in range(0, 3):
                n = noise(x + frame * 3, y * 5 + frame, 95)
                wave = math.sin((x + frame * 2.1) * 0.9 + y * 1.3)
                if wave > 0.25 and n > 60:
                    t.veil(x, y, (255, 214, 160), int((34 + 24 * y) * (0.6 + 0.4 * wave)))
    if melted:
        glow(t, 15.5, 29.0, 7.0, 0.4)
        smoke(t, 16, 3, 4, 96)
        smoke(t, 21, 5, 6, 97)
    return t.im


def entombed_pile():
    t = Tile()
    tiers = ((8, 23, 2, 4, 8, 21), (4, 27, 9, 11, 19, 22), (1, 30, 20, 22, 30, 23))
    for x0, x1, top, front, bot, seed in tiers:      # each step: a lit tread and a riser
        concrete(t, x0, top, x1, front - 1, 1, seed)
        for x in range(x0, x1 + 1):
            t.tint(x, top, CONC[0], 0.55)
        concrete(t, x0, front, x1, bot, 3, seed + 3, lifts=4)
        for x in range(x0, x1 + 1):
            t.put(x, front, CONC[0] if x < x0 + (x1 - x0) * 3 // 4 else CONC[1])
        for y in range(top, bot + 1):
            t.tint(x1, y, CONC[6], 0.35)
            t.tint(x1 - 1, y, CONC[6], 0.15)
        for x in range(x0 + 5, x1, 6):               # shutter joints between the pours
            for y in range(front + 1, bot + 1):
                t.tint(x, y, CONC[6], 0.22)
    for x0, x1, y in ((8, 23, 9), (4, 27, 20)):      # the step above shades the tread behind it
        for x in range(x0, x1 + 1):
            t.tint(x, y, CONC[6], 0.3)
    for x, y0, y1 in ((10, 5, 8), (20, 4, 7), (7, 12, 17), (24, 12, 19), (5, 23, 28), (16, 23, 26), (26, 23, 29)):
        for y in range(y0, y1):                      # rain streaks
            t.tint(x, y, CONC[6], 0.2)
    trefoil(t, 12, 12)
    for x in range(12, 20):                          # the sign's shadow
        t.tint(x, 19, CONC[6], 0.3)
    t.outline()
    return t.im


# ------------------------------------------------------------- uranium mill --

def dust(t, x, y, strength=0.6):
    t.tint(x, y, YELLOW[1], strength)


def uranium_mill():
    t = Tile()
    # concrete plinth
    for x in range(1, 31):
        t.put(x, 27, step(CONC, 1 if x < 20 else 2))
        t.put(x, 28, step(CONC, 3 if noise(x, 0, 31) > 60 else 4))
        t.put(x, 29, CONC[5])
    # the hopper over the jaw crusher
    for y in range(6, 12):
        inset = (0, 0, 1, 2, 2, 3)[y - 6]
        for x in range(1 + inset, 11 - inset):
            f = (x - 1 - inset) / float(9 - 2 * inset)
            t.put(x, y, step(STEEL, 1 if f < 0.15 else 2 if f < 0.5 else 3 if f < 0.8 else 5))
    for x in range(1, 11):
        t.put(x, 4, STEEL[0] if x < 8 else STEEL[1])  # the rim
        t.put(x, 5, IRON[7])                          # looking down into it
        t.put(x, 6, STEEL[1] if x < 8 else STEEL[3])
    t.put(1, 5, STEEL[1])
    t.put(10, 5, STEEL[4])
    for x, col in ((3, (120, 110, 92)), (4, (150, 134, 54)), (5, (96, 90, 76)), (6, (128, 118, 96)),
                   (7, (86, 80, 68)), (8, (150, 134, 54))):
        t.put(x, 5, col)                             # ore in the hopper
    for x, col in ((4, (128, 118, 96)), (5, (150, 140, 110)), (6, (104, 96, 80)), (7, (150, 134, 54))):
        t.put(x, 4 if x in (5, 6) else 5, col)
    t.put(5, 3, (120, 110, 92))
    t.rect(3, 12, 9, 21, GREEN[2])                   # crusher frame, machine green
    for y in range(12, 22):
        t.put(3, y, GREEN[0])
        t.put(9, y, GREEN[5])
    for x in range(3, 10):
        t.put(x, 12, GREEN[0])
        t.put(x, 21, GREEN[5])
    disc(t, 6.0, 16.5, 3.0, 3.0, lambda fx, fy, r: (                     # its flywheel
        step(IRON, 0 if fx + fy < -0.5 else 5 if fx + fy > 0.6 else 1) if r > 0.6
        else BRASS[0] if r < 0.3 else HOLE))
    t.put(6, 15, IRON[1])                            # two spokes
    t.put(5, 17, IRON[1])
    for x in (3, 4, 8, 9):                           # legs
        for y in range(22, 27):
            t.put(x, y, IRON[4] if x in (3, 8) else IRON[6])
    for i, (x, y) in enumerate(((5, 22), (6, 22), (5, 23), (6, 23), (7, 24), (6, 24), (5, 25), (6, 25), (7, 25),
                                (5, 26), (6, 26), (7, 26), (4, 26))):     # crushed ore under the jaws
        t.put(x, y, (150, 134, 54) if i % 3 == 0 else (96, 90, 72) if i % 3 == 1 else (70, 66, 56))
    # the leach tank: an upright drum, liquor showing in its open top
    cx, rx, top, ry = 16.0, 5.5, 13.5, 2.5

    def wall(nx, w, x):
        s = round_shade(nx)
        if 3 <= w < 4 or 9 <= w < 10:
            s = max(0, s - 1)                        # hoops
        elif 4 <= w < 5 or 10 <= w < 11:
            s += 2
        return step(TANK, s)

    drum(t, cx, rx, top, 24.5, ry, wall)
    disc(t, cx, top, rx, ry, lambda fx, fy, r: (
        step(TANK, 0 if fy < 0 else 1) if r > 0.78
        else step(LIQUOR, 0 if fx + fy < -0.3 else 2 if fx + fy > 0.6 else 1)))
    for y in range(7, 14):                           # stirrer shaft from its motor on a bridge
        t.put(16, y, STEEL[1] if y < 12 else STEEL[4])
    t.rect(14, 5, 18, 7, PLATE[2])
    for x in range(14, 19):
        t.put(x, 5, PLATE[0])
        t.put(x, 7, PLATE[4])
    t.put(15, 6, BRASS[0])
    for x in range(10, 23):                          # the bridge beam
        if t.get(x, 9) is None or x in (11, 12, 13, 14, 15, 17, 18, 19, 20, 21):
            t.put(x, 9, IRON[1] if x < 17 else IRON[3])
    for x in (11, 21):                               # its posts
        for y in range(10, 14):
            t.put(x, y, IRON[4])
    t.put(10, 9, IRON[1])
    for x, y in ((12, 15), (12, 16), (12, 17), (13, 16), (19, 17), (19, 18)):   # liquor slopped over the lip
        dust(t, x, y, 0.55)
    # the drying kiln and its chimney
    bricks(t, 22, 16, 30, 26, seed=4)
    for x in range(22, 31):
        t.put(x, 15, PLATE[0] if x < 28 else PLATE[1])    # iron top plate
        t.tint(x, 16, BRICK[0], 0.3)
    for y in range(16, 27):
        t.tint(30, y, BRICK[4], 0.4)
    t.rect(24, 20, 27, 24, PLATE[4])                 # the kiln mouth
    for x in range(24, 28):
        t.put(x, 19, PLATE[0])
    t.rect(25, 21, 26, 23, HOLE)
    t.put(25, 23, FIRE[2])                           # embers
    t.put(26, 23, FIRE[3])
    t.put(25, 22, YELLOW[2])                         # a tray of cake drying
    t.put(26, 22, YELLOW[3])
    column(t, 26, 28, 4, 14, IRON)
    for x in range(25, 30):
        t.put(x, 4, IRON[0] if x < 28 else IRON[2])   # the cap ring
        t.put(x, 14, IRON[1] if x < 28 else IRON[4])
    t.put(26, 3, HOLE)
    t.put(27, 3, HOLE)
    t.put(28, 3, IRON[5])
    for x in (22, 23, 24):                           # cake cooling on the top plate
        t.put(x, 14, YELLOW[0] if x < 24 else YELLOW[2])
    t.put(23, 13, YELLOW[1])
    # yellow dust over everything
    for x in range(1, 31):
        n = noise(x, 7, 33)
        if n > 96:
            dust(t, x, 27, 0.7 if n > 170 else 0.45)
        if n > 200:
            dust(t, x, 28, 0.4)
    for x, y in ((3, 8), (7, 10), (4, 20), (8, 13), (23, 17), (28, 18), (29, 24), (23, 25), (14, 20), (17, 22)):
        dust(t, x, y, 0.45)
    t.outline()
    return t.im


# --------------------------------------------------------------- fuel bench --

def can(t, x, y, h=4):
    """A small slug can standing on end, three pixels wide."""
    for dy in range(h):
        t.put(x, y + dy, ALU[1])
        t.put(x + 1, y + dy, ALU[0] if dy else ALU[3])
        t.put(x + 2, y + dy, ALU[4])
    t.put(x, y, ALU[2])
    t.put(x + 2, y, ALU[3])


def fuel_bench():
    t = Tile()
    # the bench: a steel top seen a little from above, an apron, four legs and a shelf
    for x in range(1, 31):
        t.put(x, 17, STEEL[0] if x < 22 else STEEL[1])
        t.put(x, 18, STEEL[1] if x < 22 else STEEL[2])
        t.put(x, 19, STEEL[4])
        t.put(x, 20, IRON[3] if x % 6 else IRON[1])
        t.put(x, 21, IRON[6])
    for x0 in (2, 27):
        for y in range(22, 30):
            t.put(x0, y, IRON[1])
            t.put(x0 + 1, y, IRON[3])
            t.put(x0 + 2, y, IRON[6])
    for x in range(5, 27):
        t.put(x, 26, STEEL[3] if x < 20 else STEEL[4])
        t.put(x, 27, IRON[6])
    for x in (7, 11, 20):                            # cans stored on the shelf
        can(t, x, 22)
    t.rect(14, 23, 18, 25, PLATE[2])                 # a tool box beside them
    for x in range(14, 19):
        t.put(x, 23, PLATE[0])
    t.put(16, 24, BRASS[1])
    # the glovebox: a steel frame round glass, two glove ports, an airlock on the side
    t.rect(2, 4, 17, 16, IRON[3])
    for x in range(2, 18):
        t.put(x, 4, STEEL[1])                        # its top, seen from above
        t.put(x, 5, STEEL[2] if x < 14 else STEEL[3])
        t.put(x, 6, IRON[0])
        t.put(x, 16, IRON[5])
    for y in range(6, 17):
        t.put(2, y, IRON[0])
        t.put(17, y, IRON[5])
    for y in range(7, 16):
        for x in range(3, 17):
            k = (x - 3) + (y - 7)
            s = 1 if k < 5 else 2 if k < 13 else 3
            if k in (6, 7) or k == 10:
                s = 0                                # the light across the pane
            t.put(x, y, step(GLASS, s))
    for x in range(3, 17):
        t.tint(x, 7, (40, 60, 70), 0.3)              # the frame's shadow on the glass
    for cx in (6, 13):                               # glove ports: a steel ring round black rubber
        for dy in range(-2, 3):
            for dx in range(-2, 3):
                r = math.hypot(dx, dy)
                if r > 2.3:
                    continue
                if r > 1.5:
                    col = step(STEEL, 0 if dx + dy < -1 else 4 if dx + dy > 1 else 2)
                else:
                    col = RUBBER[1] if dx + dy > -1 else RUBBER[0]
                t.put(cx + dx, 11 + dy, col)
    t.put(9, 9, ALU[1])                              # a slug on the work tray inside
    t.put(10, 9, ALU[3])
    t.rect(18, 9, 19, 14, IRON[2])                   # the airlock drum
    for y in range(9, 15):
        t.put(19, y, IRON[5])
    t.put(18, 9, IRON[0])
    t.put(19, 11, BRASS[1])
    # the hand press: a C frame, a ram and a long lever
    for x in range(21, 27):
        t.put(x, 16, IRON[5])                        # base
        t.put(x, 15, IRON[2] if x < 25 else IRON[3])
    column(t, 25, 26, 7, 14, IRON)
    t.rect(21, 6, 26, 8, IRON[2])
    for x in range(21, 27):
        t.put(x, 6, IRON[0])
        t.put(x, 8, IRON[5])
    for y in range(9, 12):                           # the ram
        t.put(22, y, STEEL[0])
        t.put(23, y, STEEL[3])
    t.put(22, 13, ALU[0])                            # the slug being pressed
    t.put(23, 13, ALU[3])
    t.put(22, 14, ALU[2])
    t.put(23, 14, ALU[5])
    for i, (x, y) in enumerate(((23, 5), (24, 4), (25, 4), (26, 3), (27, 3), (28, 2))):   # the lever
        t.put(x, y, STEEL[1] if i % 2 == 0 else STEEL[2])
    t.put(29, 1, RED[0])
    t.put(29, 2, RED[1])
    t.put(30, 1, RED[1])
    t.put(30, 2, RED[2])
    can(t, 28, 13)                                   # a can standing ready
    t.outline()
    return t.im


# ---------------------------------------------------------------- fuel pool --

FP_RACK = (6, 10, 14, 18, 22, 26)                    # rack bars; the cells between are 3x3
FP_EMPTY = ((0, 4), (3, 1), (4, 3), (1, 0))          # (col, row) cells with no element in the full pool


def fuel_pool(full=False):
    t = Tile()
    # the steel rim round the cell edge
    for y in range(SIZE):
        for x in range(SIZE):
            d = min(x, y, 31 - x, 31 - y)
            if d > 2:
                continue
            lit = (x <= 2 and x <= 31 - y) or (y <= 2 and y <= 31 - x)     # top and left runs
            if d == 0:
                col = IRON[6]
            elif d == 1:
                col = STEEL[1] if lit else STEEL[3]
            else:
                col = STEEL[3] if lit else STEEL[5]
            t.put(x, y, col)
    for x, y in ((1, 1), (30, 1), (1, 30), (30, 30), (16, 1), (16, 30), (1, 16), (30, 16)):
        t.put(x, y, STEEL[0] if x + y < 32 else STEEL[2])                 # bolts
        # water: the walls shade it on the top and left, the far walls show pale below the surface
    for y in range(3, 29):
        for x in range(3, 29):
            depth = min(x - 3, y - 3, 28 - x, 28 - y)
            s = 2 + min(depth, 2)                    # deepens away from the walls
            if x < 5 or y < 5:
                s += 2                               # the wall's shadow
            if (x == 28 or y == 28) and x > 4 and y > 4:
                s = 1                                # the lit far walls through the water
            col = step(WATER, s)
            n = noise(x, y, 41)
            if n < 30:
                col = mix(col, WATER[6], 0.2)
            t.put(x, y, col)
    # the rack on the bottom
    x0, x1 = FP_RACK[0], FP_RACK[-1]
    for y in range(x0, x1 + 1):
        for x in range(x0, x1 + 1):
            bar = x in FP_RACK or y in FP_RACK
            if bar:
                lit = (x in FP_RACK and y not in FP_RACK and x < 20) or (y in FP_RACK and y < 20)
                t.put(x, y, (58, 104, 150) if lit else (44, 84, 130))
            else:
                t.put(x, y, WATER[6] if not full else WATER[5])
    if full:
        for r in range(5):
            for c in range(5):
                if (c, r) in FP_EMPTY:
                    continue
                cx, cy = FP_RACK[c] + 2, FP_RACK[r] + 2
                for dy in (-1, 0, 1):
                    for dx in (-1, 0, 1):
                        k = abs(dx) + abs(dy)
                        t.put(cx + dx, cy + dy, step(CHERENKOV, 3 if k == 2 else 2))
                t.put(cx, cy, CHERENKOV[0] if noise(c, r, 42) > 110 else CHERENKOV[1])
                t.put(cx - 1, cy - 1, CHERENKOV[2])
        for y in range(x0, x1 + 1):                  # the glow lights the bars and the water round the rack
            for x in range(x0, x1 + 1):
                if x in FP_RACK or y in FP_RACK:
                    t.tint(x, y, CHERENKOV[2], 0.38)
        for y in range(3, 29):
            for x in range(3, 29):
                if not (x0 <= x <= x1 and x0 <= y <= x1):
                    t.tint(x, y, CHERENKOV[3], 0.3)
    # ripples on the surface
    for x, y, n in ((8, 5, 3), (20, 8, 4), (5, 13, 2), (15, 16, 3), (23, 20, 3), (9, 24, 4), (19, 27, 2),
                    (25, 12, 2), (12, 9, 2)):
        for i in range(n):
            t.tint(x + i, y, (190, 226, 250), 0.34 if 0 < i < n - 1 or n < 3 else 0.2)
    return t.im


# ----------------------------------------------------------------- dry cask --

DC_CX, DC_RX, DC_TOP, DC_BOT, DC_RY = 15.0, 9.0, 8.5, 27.0, 3.0


def lid_disc(t, cx, cy, rx, ry, thick, bolts=True):
    """The steel lid: a bolted disc with a rim `thick` pixels deep."""
    def side(nx, w, x):
        return step(STEEL, round_shade(nx) + 1 + (w >= thick - 1))

    drum(t, cx, rx, cy, cy + thick, ry, side)
    disc(t, cx, cy, rx, ry, lambda fx, fy, r: (
        step(STEEL, 0 if fx + fy < -0.5 else 3 if fx + fy > 0.7 else 1) if r > 0.72
        else step(STEEL, 1 if fx + fy < -0.2 else 2)))
    for a in range(0, 360 if bolts else 0, 45):      # bolt heads round the rim
        bx = int(cx + math.cos(math.radians(a + 22)) * (rx - 1.4))
        by = int(cy + math.sin(math.radians(a + 22)) * (ry - 0.9))
        t.put(bx, by, STEEL[5])


def lug(t, x, y):
    """A lifting lug: a small steel eye."""
    t.put(x, y, STEEL[0])
    t.put(x + 1, y, STEEL[2])
    t.put(x, y + 1, STEEL[1])
    t.put(x + 1, y + 1, STEEL[5])


def dry_cask(open_=False):
    t = Tile()

    def wall(nx, w, x):
        s = round_shade(nx) + 1
        if 2 <= w < 3 or 15 <= w < 16:
            return step(STEEL, round_shade(nx) + 1)  # steel bands
        if 3 <= w < 4 or 16 <= w < 17:
            s += 1
        col = step(CONC, s)
        n = noise(x, int(w), 51)
        if n < 40:
            col = mix(col, CONC[6], 0.16)
        elif n > 224:
            col = mix(col, CONC[0], 0.2)
        if w >= 17.5:
            col = mix(col, CONC[6], 0.25)
        return col

    drum(t, DC_CX, DC_RX, DC_TOP, DC_BOT, DC_RY, wall)
    for x in (9, 10, 15, 16, 20, 21):                # air vents round the foot
        e = DC_RY * math.sqrt(max(0.0, 1 - ((x + 0.5 - DC_CX) / DC_RX) ** 2))
        t.put(x, int(DC_BOT - 2 + e), HOLE)
    # the top of the concrete body
    disc(t, DC_CX, DC_TOP, DC_RX, DC_RY, lambda fx, fy, r: step(CONC, 0 if fy < 0.1 and fx < 0.5 else 1))
    if open_:
        disc(t, DC_CX, DC_TOP, DC_RX - 2.0, DC_RY - 0.8, lambda fx, fy, r: (
            step(STEEL, 3 if fy < 0 else 1) if r > 0.74             # the liner's lip
            else (30, 32, 38) if fy < -0.1 else HOLE))              # and the dark inside
        t.put(13, 8, (52, 56, 64))                                  # a glint down the liner wall
        t.put(14, 7, (44, 48, 56))
        lid_disc(t, 24.0, 26.5, 6.0, 2.4, 2, bolts=False)                        # the lid lying beside it
        lug(t, 21, 24)
        lug(t, 26, 24)
    else:
        lid_disc(t, DC_CX, DC_TOP - 2.0, DC_RX - 1.0, DC_RY - 0.4, 2)
        lug(t, 10, 4)
        lug(t, 19, 4)
    trefoil(t, 12, 15)
    t.outline()
    return t.im


# ------------------------------------------------------------------- debris --

DEBRIS = (
    # (x, y, rows of a chunk: G light grey, g grey, d dark, k charred)
    (4, 6, ('.Gg', 'ggd', '.dk')),
    (13, 3, ('gd', 'dk')),
    (22, 5, ('.Ggg.', 'Ggddk', '.dkk.')),
    (8, 13, ('.GGgg.', 'Gggddk', 'gddkkk', '.dkk..')),
    (18, 12, ('gd', 'kk')),
    (25, 15, ('.gd', 'gdk')),
    (3, 20, ('gg.', 'gdk', '.kk')),
    (14, 20, ('..Gg...', '.Gggdd.', 'Gggddkk', 'gddkkk.', '.kk....')),
    (24, 24, ('Gg', 'gd', 'dk')),
    (8, 27, ('gdd', '.kk')),
    (19, 28, ('gd.', 'dkk')),
    (28, 8, ('g', 'k')),
    (1, 13, ('gd',)),
)
DEBRIS_TONE = {'G': CONC[2], 'g': CONC[4], 'd': CONC[6], 'k': (30, 28, 27)}
DEBRIS_EMBERS = ((11, 15, 0), (16, 23, 1), (23, 6, 1), (5, 21, 2), (25, 25, 2), (19, 13, 0), (12, 29, 2))
DEBRIS_SOOT = ((7, 9), (8, 10), (15, 7), (20, 9), (21, 16), (22, 17), (6, 17), (12, 19), (13, 18), (22, 21),
               (10, 24), (17, 26), (27, 20), (28, 21), (3, 26), (15, 15), (16, 16), (26, 11), (5, 12))


def debris():
    t = Tile()
    for x, y, rows in DEBRIS:
        for dy, row in enumerate(rows):
            for dx, c in enumerate(row):
                if c != '.':
                    t.put(x + dx, y + dy, DEBRIS_TONE[c])
    t.outline()
    for x, y, k in DEBRIS_EMBERS:                    # still-glowing specks
        t.put(x, y, FIRE[k])
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            t.tint(x + dx, y + dy, GLOW, 0.35)
    for i, (x, y) in enumerate(DEBRIS_SOOT):         # scorch and grit on the floor between
        if t.get(x, y) is None:
            t.put(x, y, SOOT if i % 3 else (52, 50, 48), 150 if i % 2 else 105)
    return t.im


# -------------------------------------------------------------------- items --

def fuel_slug(spent=False):
    t = Tile()
    ramp = SPENT if spent else ALU
    x0, x1, y0, y1 = 9, 21, 13, 18
    h = y1 - y0 + 1
    for y in range(y0, y1 + 1):
        s = roll((y - y0 + 0.5) / h)
        for x in range(x0, x1 + 1):
            if x == x0 and y in (y0, y1):
                continue                             # the rounded far end
            k = s
            if x in (x0 + 2, x1 - 1):
                k += 2                               # the crimped seams of the can
            elif x in (x0 + 3,):
                k = max(0, k - 1)
            col = step(ramp, k)
            if spent:
                n = noise(x, y, 61)
                if n > 190:
                    col = mix(col, (112, 78, 52), 0.5)       # heat stain
                elif n < 50:
                    col = mix(col, (52, 62, 96), 0.45)       # oxide bloom
            t.put(x, y, col)
    # the near end: the dark slug showing in the can's mouth
    disc(t, x1 + 1.0, (y0 + y1 + 1) / 2.0, 1.6, h / 2.0, lambda fx, fy, r: (
        step(ramp, 2 if fy < 0 else 4) if r > 0.8 else (62, 62, 66) if fx + fy < 0 else (44, 44, 48)))
    edge = t.outline()
    if spent:                                        # a faint blue-white glow hugging it
        halo = set()
        for x, y in edge:
            t.put(x, y, mix(OUTLINE, CHERENKOV[3], 0.3))
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, -1), (1, -1), (-1, 1)):
                if t.get(x + dx, y + dy) is None:
                    halo.add((x + dx, y + dy, abs(dx) + abs(dy)))
        for x, y, k in sorted(halo, key=lambda h_: -h_[2]):
            t.put(x, y, CHERENKOV[0] if k == 1 else CHERENKOV[1], 150 if k == 1 else 80)
    return t.im


def yellowcake():
    t = Tile()
    cx, rx, top, ry = 16.0, 5.5, 13.5, 2.0

    def wall(nx, w, x):
        s = round_shade(nx) + 1
        if 3 <= w < 4 or 7 <= w < 8:
            s = max(0, s - 2)                        # rolled ribs
        elif 4 <= w < 5 or 8 <= w < 9:
            s += 1
        return step(IRON, s)

    drum(t, cx, rx, top, 24.5, ry, wall)
    disc(t, cx, top, rx, ry, lambda fx, fy, r: step(STEEL, 1 if fy < 0 else 2) if r > 0.8 else YELLOW[2])
    for x in range(11, 21):                          # the powder heaped above the rim
        nx = (x + 0.5 - cx) / 5.0
        hgt = int(round(4.6 * (1 - nx * nx)))
        for i in range(hgt):
            y = 13 - i
            k = 1 + (nx > 0.1) + (i < 1) - (nx < -0.2 and i >= hgt - 2)
            if noise(x, y, 71) > 215:
                k += 1
            t.put(x, y, step(YELLOW, k))
    for x, y in ((14, 10), (15, 9), (13, 11)):
        t.put(x, y, YELLOW[0])
    for x, y, k in ((21, 25, 1), (22, 26, 2), (20, 26, 1), (23, 26, 3), (21, 26, 2), (10, 26, 2), (9, 26, 3),
                    (12, 17, 1), (12, 18, 2), (19, 16, 2)):
        t.put(x, y, YELLOW[k])                       # powder spilled down the side and on the floor
    t.outline()
    return t.im


WASTE_ROWS = ((8, 14, 17), (9, 14, 18), (10, 15, 17), (11, 13, 19), (12, 11, 21), (13, 10, 22), (14, 9, 23),
              (15, 9, 23), (16, 8, 23), (17, 8, 23), (18, 9, 24), (19, 9, 24), (20, 9, 23), (21, 8, 23),
              (22, 8, 23), (23, 9, 24), (24, 9, 23), (25, 10, 22), (26, 12, 21))
WASTE_FOLDS = ((12, 13, 17), (20, 12, 16), (11, 21, 25), (21, 20, 25), (16, 22, 26))


def waste():
    t = Tile()
    for y, x0, x1 in WASTE_ROWS:
        for x in range(x0, x1 + 1):
            fx = (x - x0) / float(max(1, x1 - x0))
            fy = (y - 8) / 18.0
            s = 0.4 + fx * 3.2 + fy * 1.6
            if x == x0:
                s = 1
            n = noise(x, y, 81)
            if n > 215:
                s -= 1
            elif n < 36:
                s += 1
            t.put(x, y, step(SACK, s))
    for x, y0, y1 in WASTE_FOLDS:                    # creases in the cloth
        for y in range(y0, y1):
            t.tint(x, y, SACK[5], 0.45)
            t.tint(x - 1, y, SACK[0], 0.3)
    for x in range(15, 18):                          # the tie
        t.put(x, 10, (122, 96, 58) if x < 17 else (84, 64, 38))
    t.put(18, 11, (122, 96, 58))
    t.put(15, 8, FIRE[1])                            # what is inside, glowing in the mouth
    t.put(16, 8, FIRE[0])
    t.put(15, 9, FIRE[2])
    t.put(16, 9, FIRE[1])
    t.put(17, 9, FIRE[3])
    trefoil(t, 14, 16, big=False)
    t.outline()
    for x, y, a in ((15, 7, 110), (16, 7, 130), (14, 7, 55), (17, 7, 70), (15, 6, 45), (16, 6, 55),
                    (13, 8, 60), (18, 8, 60)):
        t.veil(x, y, GLOW, a)
    for x, y in ((14, 9), (18, 9), (14, 11), (16, 11), (17, 11), (15, 11)):
        t.tint(x, y, GLOW, 0.35)
    return t.im


# ---------------------------------------------------------- later reactors --

# heavy-water pipework: a blue-grey painted steel
HW = [(156, 176, 200), (122, 144, 174), (94, 116, 148), (72, 90, 122), (52, 68, 96), (38, 48, 72)]
# zirconium alloy: a pale, slightly warm silver
ZIRC = [(240, 238, 230), (216, 214, 206), (188, 186, 180), (156, 154, 152), (122, 122, 122), (90, 90, 94),
        (62, 62, 68)]
# the heavy water drum's blue paint
BLUE = [(104, 158, 220), (70, 126, 196), (50, 100, 168), (38, 78, 140), (28, 60, 110), (20, 44, 84),
        (13, 30, 60)]
WHITE = [(238, 240, 240), (206, 210, 214), (166, 172, 180)]
AMBER = (255, 196, 64)
AMBER_OFF = (92, 66, 30)
BEACON_ON = (255, 70, 52)
BEACON_OFF = (96, 30, 26)
STEAM = (236, 240, 244)


def conc_px(t, x, y, s, seed):
    """One weathered concrete pixel, as concrete() lays them."""
    col = step(CONC, s)
    n = noise(x, y, seed)
    if n < 40:
        col = mix(col, CONC[6], 0.16)
    elif n > 222:
        col = mix(col, CONC[0], 0.22)
    t.put(x, y, col)


def lamp_box(t, x, y, lit, bright=False):
    """The pile's lamp box: three wide, four high, the lamp over a brass switch."""
    t.rect(x, y, x + 2, y + 3, PLATE[2])
    for dx in range(3):
        t.put(x + dx, y, PLATE[0])
        t.put(x + dx, y + 3, PLATE[4])
    col = LAMP_ON if lit else LAMP_OFF
    if lit and bright:
        col = mix(LAMP_ON, (255, 255, 255), 0.3)
    t.put(x + 1, y + 1, col)
    t.put(x + 1, y + 2, BRASS[1])


def lamp_shine(t, x, y, col=LAMP_ON):
    for dx, dy in ((1, 0), (-1, 0), (0, -1)):
        t.tint(x + dx, y + dy, col, 0.3)


def shimmer(t, xs, ys, frame, seed):
    """Warm air wavering over hot metal, as over the pile's top."""
    ys = list(ys)
    for x in xs:
        for i, y in enumerate(ys):
            n = noise(x + frame * 3, y * 5 + frame, seed)
            wave = math.sin((x + frame * 2.1) * 0.9 + y * 1.3)
            if wave > 0.25 and n > 60 and t.get(x, y) is None:
                t.veil(x, y, (255, 214, 160), int((30 + 16 * i) * (0.6 + 0.4 * wave)))


def ooze(t, x, y, run, stop=30):
    """Slag running down from (x, y): bright at its head, cooling as it goes."""
    for d in range(run):
        yy = y + d
        if yy > stop:
            break
        t.put(x + (d % 5 == 4), yy, step(FIRE, 1 + (d * 3) // max(1, run)))
        if d < run // 2 and d % 3 != 2:
            t.put(x + 1, yy, step(FIRE, 2 + (d > 1)))


def slag_pool(t, x0, x1, base, seed, deep=()):
    """Slag pooled along the foot of a machine."""
    for x in range(x0, x1 + 1):
        h = 1 + (noise(x, 3, seed) > 90) + (x in deep)
        for y in range(base - h, base + 1):
            k = (base - y) + (noise(x, y, seed + 1) > 150)
            t.put(x, y, step(FIRE, 3 - min(3, k)) if y > base - h else FIRE[3])


# ----------------------------------------------------------- magnox reactor --

MX_CX, MX_RX, MX_CY, MX_RY, MX_BOT = 16.0, 8.0, 7.5, 3.5, 15.0     # the pressure vessel and its charge face
MX_X0, MX_X1, MX_TOP, MX_FRONT, MX_FOOT = 3, 28, 14, 19, 29        # the biological shield
MX_DUCT = (9, 13)                                                  # rows of the gas ducts
MX_LAMP = (5, 21)
MX_LIT = (1, 4, 8, 11, 13)                           # standpipe caps whose lamps show
MX_SLAG = ((2, 0), (6, 0), (8, 0), (10, 6), (11, 17), (13, 9))            # (cap, run of the ooze)


def mx_caps():
    """Standpipe caps on the charge face, back row first."""
    caps = []
    for y in (5, 7, 9):
        for x in range(10, 22, 2):
            if math.hypot((x + 0.5 - MX_CX) / MX_RX, (y + 0.5 - MX_CY) / MX_RY) < 0.8:
                caps.append((x, y))
    return caps


def magnox_reactor(mode='idle', frame=0):
    t = Tile()
    melted = mode == 'melted'
    lo, hi = MX_DUCT
    # the shield: the top face the vessel stands in, and the front face
    concrete(t, MX_X0, MX_TOP, MX_X1, MX_FRONT - 1, 1, 101)
    for x in range(MX_X0, MX_X1 + 1):
        t.tint(x, MX_TOP, CONC[0], 0.6)
        t.tint(x, MX_FRONT - 1, CONC[3], 0.25)
    concrete(t, MX_X0, MX_FRONT, MX_X1, MX_FOOT, 3, 102, lifts=6)
    for x in range(MX_X0, MX_X1 + 1):
        t.put(x, MX_FRONT, CONC[0] if x < 22 else CONC[1])
    for y in range(MX_TOP, MX_FOOT + 1):
        t.tint(MX_X1, y, CONC[6], 0.35)
        t.tint(MX_X1 - 1, y, CONC[6], 0.15)
    for x in range(18, 27):                          # the vessel's shadow on the shield top
        t.tint(x, 17 if x < 24 else 16, CONC[6], 0.3)
    # the two gas ducts, out to the tile edges
    for x in list(range(0, 9)) + list(range(24, 32)):
        if melted and x in (27, 28):
            continue                                 # the right duct has burst
        for y in range(lo, hi + 1):
            s = (1, 0, 1, 3, 5)[y - lo]
            if x in (5, 7, 24, 26):
                s += 1                               # the bellows by the vessel
            t.put(x, y, step(TANK, s))
        t.tint(x, MX_TOP, CONC[6], 0.4)              # and their shade on the shield
    for x in (2, 29):                                # bolted flanges
        if melted and x == 29:
            continue
        for y in range(lo - 1, hi + 2):
            t.put(x, y, step(STEEL, (1, 0, 1, 2, 3, 4, 5)[y - lo + 1]))
    # the refuelling gantry behind the vessel
    for x in (9, 22):
        if melted and x == 22:
            continue
        for y in range(0, 7):
            t.put(x, y, STEEL[2] if x == 9 else STEEL[3])
    for x in range(8, 13 if melted else 24):
        t.put(x, 0, STEEL[1] if x < 18 else STEEL[2])
        t.put(x, 1, IRON[5])
    if melted:
        t.put(13, 1, STEEL[3])                       # the beam's torn end hanging
        t.put(14, 2, STEEL[4])

    # the steel pressure vessel
    def wall(nx, w, x):
        s = round_shade(nx) + 1
        if 1 <= w < 2:
            s = max(0, s - 1)                        # the top flange
        elif 2 <= w < 3:
            s += 1
        elif 5 <= w < 6:
            s += 1                                   # a weld seam
        return step(STEEL, s)

    drum(t, MX_CX, MX_RX, MX_CY, MX_BOT, MX_RY, wall)
    for x in (10, 13, 16, 19, 22):                   # flange bolts
        e = MX_RY * math.sqrt(max(0.0, 1 - ((x + 0.5 - MX_CX) / MX_RX) ** 2))
        t.put(x, int(MX_CY + 1 + e), STEEL[5])
    # the charge face: a plate floor with the standpipe caps standing on it
    disc(t, MX_CX, MX_CY, MX_RX, MX_RY, lambda fx, fy, r: step(STEEL, 0 if fy < -0.1 else 1 if fx < 0.3 else 3))
    disc(t, MX_CX, MX_CY, MX_RX - 1.3, MX_RY - 0.9, lambda fx, fy, r: (
        step(PLATE, 2 if fx + fy < -0.2 else 3 if fx + fy < 0.7 else 4)))
    caps = mx_caps()
    for x, y in caps:
        t.put(x, y, STEEL[0] if x < 17 else STEEL[1])
    if not melted:                                   # the refuelling machine on the gantry
        t.rect(14, 0, 18, 3, PLATE[2])
        for x in range(14, 19):
            t.put(x, 0, PLATE[0])
            t.put(x, 3, PLATE[4])
        t.put(18, 1, PLATE[3])
        t.put(18, 2, PLATE[3])
        t.put(15, 1, BRASS[0])
        t.put(17, 2, RED[0])
        t.put(16, 4, STEEL[0])                       # its grab over a standpipe
    # the shield front: lamp box, a steel plug door, an instrument panel
    lamp_box(t, MX_LAMP[0], MX_LAMP[1], mode == 'on', frame == 1)
    t.rect(13, 22, 18, MX_FOOT, IRON[2])
    for x in range(13, 19):
        t.put(x, 22, IRON[0])
    for y in range(23, MX_FOOT + 1):
        t.put(13, y, IRON[1])
        t.put(18, y, IRON[5])
    t.rect(14, 23, 17, MX_FOOT, STEEL[4])
    for y in range(23, MX_FOOT + 1):
        t.put(14, y, STEEL[3])
        t.put(17, y, STEEL[5])
    t.put(15, 25, BRASS[0])                          # its hand wheel
    t.put(16, 25, BRASS[1])
    t.put(15, 26, BRASS[1])
    t.put(16, 26, BRASS[2])
    t.rect(21, 21, 25, 24, PLATE[2])
    for x in range(21, 26):
        t.put(x, 21, PLATE[0])
        t.put(x, 24, PLATE[4])
    t.put(22, 22, STEEL[0])                          # two dials and a stop button
    t.put(24, 22, STEEL[0])
    t.put(23, 23, RED[0])
    for y in range(28, MX_FOOT + 1):                 # the foot in shade
        for x in range(MX_X0, MX_X1 + 1):
            t.tint(x, y, CONC[6], 0.3)
    if mode == 'on':
        for i, c in enumerate(MX_LIT):
            x, y = caps[c]
            k = (i + frame) % 3
            t.put(x, y, AMBER if k == 0 else mix(AMBER, FIRE[1], 0.6) if k == 1 else mix(FIRE[2], PLATE[3], 0.35))
    if melted:
        soot(t, 16.0, 8.0, 8.5, 111, 0.3)
        soot(t, 16.0, 22.0, 9.0, 112, 0.22)
        for c, run in MX_SLAG:
            x, y = caps[c]
            t.put(x, y, FIRE[0])
            t.put(x, y + 1, FIRE[1])
            if y == 9:
                ooze(t, x, y + 2, run)
            elif y == 7:
                t.put(x + 1, y + 1, FIRE[2])
        for x, y in ((11, 8), (12, 9), (19, 8), (17, 6), (13, 6)):
            t.put(x, y, FIRE[2] if (x + y) % 2 else FIRE[3])       # slag welling between the standpipes
        crack(t, ((21, 9), (20, 11), (21, 13), (20, 16)))          # the vessel split
        t.put(21, 12, FIRE[1])
        t.put(20, 14, FIRE[2])
        t.put(26, 10, FIRE[2])                       # the burst duct's glowing lip
        t.put(26, 11, FIRE[3])
        t.put(26, 9, IRON[6])
        t.put(29, 12, TANK[4])
        slag_pool(t, 8, 23, 30, 113, deep=range(12, 20))
        crack(t, ((6, 14), (7, 17), (5, 20), (7, 23), (6, 26), (8, 29)), wide=True)
        crack(t, ((24, 19), (22, 21), (23, 25), (21, 28)), wide=True)
        crack(t, ((10, 19), (11, 21), (10, 23)))
        for x, y in ((28, 29), (28, 28), (27, 29), (28, 27), (26, 29), (28, 26), (27, 28), (28, 25)):
            t.clear(x, y)                            # a corner of the shield has fallen away
        t.put(27, 27, CONC[5])
        t.put(26, 28, CONC[5])
        t.put(MX_LAMP[0] + 1, MX_LAMP[1] + 1, HOLE)
    t.outline()
    if mode == 'on':
        lamp_shine(t, MX_LAMP[0] + 1, MX_LAMP[1] + 1)
        for i, c in enumerate(MX_LIT):
            if (i + frame) % 3 == 0:
                x, y = caps[c]
                for dx, dy in ((1, 0), (-1, 0), (0, -1)):
                    t.tint(x + dx, y + dy, AMBER, 0.28)
        shimmer(t, range(0, 8), range(4, 8), frame, 114)       # warm air over the ducts
        shimmer(t, range(24, 32), range(4, 8), frame, 115)
    if melted:
        glow(t, 16.0, 29.5, 7.0, 0.4)
        glow(t, 16.0, 8.5, 5.0, 0.25)
        smoke(t, 15, 4, 5, 116)
        smoke(t, 20, 6, 7, 117)
    return t.im


def magnox_entombed():
    """A tall concrete block over the vessel, its duct stubs plugged, on a wide slab."""
    t = Tile()
    for x0, x1, top, front, bot, seed in ((3, 6, 9, 11, 19, 124), (25, 28, 9, 11, 19, 125)):
        concrete(t, x0, top, x1, front - 1, 1, seed)             # the plugged ducts: two buttresses
        concrete(t, x0, front, x1, bot, 3, seed + 3, lifts=4)
        for x in range(x0, x1 + 1):
            t.tint(x, top, CONC[0], 0.55)
            t.put(x, front, CONC[0])
        for y in range(top, bot + 1):
            t.tint(x1, y, CONC[6], 0.35)
    for x0, x1, top, front, bot, seed in ((7, 24, 1, 4, 19, 121), (1, 30, 20, 23, 30, 122)):
        concrete(t, x0, top, x1, front - 1, 1, seed)
        for x in range(x0, x1 + 1):
            t.tint(x, top, CONC[0], 0.55)
        concrete(t, x0, front, x1, bot, 3, seed + 3, lifts=5)
        for x in range(x0, x1 + 1):
            t.put(x, front, CONC[0] if x < x0 + (x1 - x0) * 3 // 4 else CONC[1])
        for y in range(top, bot + 1):
            t.tint(x1, y, CONC[6], 0.35)
            t.tint(x1 - 1, y, CONC[6], 0.15)
        for x in range(x0 + 5, x1, 6):               # shutter joints between the pours
            for y in range(front + 1, bot + 1):
                t.tint(x, y, CONC[6], 0.22)
    for x in range(3, 29):                           # the block shades the slab behind it
        t.tint(x, 20, CONC[6], 0.3)
    for y in range(11, 20):                          # and the buttress beside it
        t.tint(25, y, CONC[6], 0.25)
    for x, y0, y1 in ((9, 5, 10), (22, 5, 13), (4, 12, 16), (27, 12, 17), (5, 24, 29), (17, 24, 27), (26, 24, 30)):
        for y in range(y0, y1):                      # rain streaks
            t.tint(x, y, CONC[6], 0.2)
    trefoil(t, 12, 8)
    for x in range(12, 20):
        t.tint(x, 15, CONC[6], 0.3)
    t.outline()
    return t.im


# ------------------------------------------------------------ candu reactor --

CD_CX, CD_CY, CD_R, CD_DEEP = 16.5, 17.5, 8.5, 5     # the calandria's end face, and how far the drum runs back
CD_LAMP = (2, 12)
CD_LIT = ((2, 1), (5, 2), (1, 4), (3, 3), (4, 0))    # (col, row) of the channels seen glowing
CD_SLAG = ((1, 2, 7), (3, 1, 12), (4, 3, 9), (2, 4, 6), (5, 2, 5), (3, 5, 4), (0, 3, 3))   # (col, row, run)
CD_FM = (19, 21, 26, 26)                             # the fuelling machine's body


def cd_channel(c, r):
    return 10 + 2 * c, 11 + 2 * r


def cd_has(c, r):
    x, y = cd_channel(c, r)
    return math.hypot(x + 0.5 - CD_CX, y + 0.5 - CD_CY) < CD_R * 0.86


def candu_reactor(mode='idle', frame=0):
    t = Tile()
    melted = mode == 'melted'
    # the vault: a back wall and floor in shade between two side walls
    for y in range(5, 26):
        for x in range(7, 26):
            conc_px(t, x, y, 5 if y < 7 else 6, 131)
            if y >= 7:
                t.tint(x, y, SOOT, 0.3)
    for y in range(26, 30):
        for x in range(7, 26):
            conc_px(t, x, y, 5 if y == 26 else 4 if y < 29 else 5, 132)
    for x0, x1, seed in ((1, 6, 133), (26, 30, 134)):
        concrete(t, x0, 5, x1, 8, 1, seed)
        for x in range(x0, x1 + 1):
            t.tint(x, 5, CONC[0], 0.6)
        concrete(t, x0, 9, x1, 29, 3, seed + 3, lifts=7)
        for x in range(x0, x1 + 1):
            t.put(x, 9, CONC[0] if x0 < 10 else CONC[1])
        for y in range(5, 30):
            t.tint(x1, y, CONC[6], 0.35)
    for y in range(28, 30):
        for x in (1, 2, 3, 4, 5, 6, 26, 27, 28, 29, 30):
            t.tint(x, y, CONC[6], 0.25)
    # the heavy-water header over the vault and its drops
    for x in range(2, 30):
        if melted and 13 <= x <= 19:
            continue                                 # torn out
        for i, s in enumerate((0, 2, 4)):
            t.put(x, 1 + i, STEEL[s] if x in (9, 23) else HW[s])
    for x in (3, 4, 27, 28):
        t.put(x, 4, HW[1] if x in (3, 27) else HW[4])
    for x in (11, 12, 21, 22):                       # feeders down to the drum
        for y in (4, 5):
            t.put(x, y, HW[1] if x in (11, 21) else HW[4])
    if melted:
        for x, y in ((13, 3), (13, 4), (14, 5), (19, 2)):
            t.put(x, y, HW[3])                       # a bent end hanging down
    # the calandria: the top of the drum running back, then its end face
    for x in range(8, 25):
        nx = (x + 0.5 - CD_CX) / CD_R
        e = CD_R * math.sqrt(max(0.0, 1 - nx * nx))
        for y in range(SIZE):
            w = y + 0.5 - (CD_CY - e - CD_DEEP)
            if 0 <= w < CD_DEEP + e:
                s = round_shade(nx) + 1
                if 2 <= w < 3:
                    s = max(0, s - 1)                # a stiffening ring
                elif 3 <= w < 4:
                    s += 1
                t.put(x, y, step(STEEL, s))
    disc(t, CD_CX, CD_CY, CD_R, CD_R, lambda fx, fy, r: (
        step(STEEL, 0 if fx + fy < -0.5 else 4 if fx + fy > 0.7 else 1) if r > 0.86
        else step(STEEL, 4 if fx + fy < 0.5 else 5)))
    for r in range(7):                               # the fuel channel end-fittings
        for c in range(7):
            if not cd_has(c, r):
                continue
            x, y = cd_channel(c, r)
            t.put(x, y, STEEL[0] if c + r < 7 else STEEL[1])
    for x in range(9, 24):                           # the drum's shadow on the floor
        t.tint(x, 26, SOOT, 0.35)
    # the fuelling machine on its rail across the vault mouth
    for x in range(1, 31):
        t.put(x, 28, STEEL[1] if x % 3 else STEEL[3])
    x0, y0, x1, y1 = CD_FM
    t.rect(x0, y0, x1, y1, YELLOW[2])
    for x in range(x0, x1 + 1):
        t.put(x, y0, YELLOW[0])
        t.put(x, y1, YELLOW[4])
    for y in range(y0 + 1, y1 + 1):
        t.put(x0, y, YELLOW[1])
        t.put(x1, y, YELLOW[4])
    for x, y in ((21, 25), (23, 25), (22, 24), (24, 24)):
        t.put(x, y, SIGN_K)                          # hazard chevrons
    t.put(24, 22, GLASS[1])                          # the sight glass
    t.put(25, 22, GLASS[3])
    t.put(20, 22, AMBER_OFF)
    for x in (20, 21):                               # its snout latched on a channel
        t.put(x, 19, STEEL[0] if x == 20 else STEEL[2])
        t.put(x, 20, STEEL[1] if x == 20 else STEEL[4])
    for x in (20, 25):                               # wheels
        t.put(x, 27, IRON[6])
    lamp_box(t, CD_LAMP[0], CD_LAMP[1], mode == 'on', frame == 1)
    if mode == 'on':
        t.put(20, 22, AMBER if frame != 2 else mix(AMBER, AMBER_OFF, 0.6))
        for i, (c, r) in enumerate(CD_LIT):
            if i == 4 and frame == 1:
                continue                             # the faintest drops out for a frame
            x, y = cd_channel(c, r)
            k = (i + frame) % 3
            t.put(x, y, step(CHERENKOV, k))
    if melted:
        soot(t, 16.0, 16.0, 10.0, 141, 0.34)
        soot(t, 16.0, 6.0, 6.0, 142, 0.3)
        soot(t, 23.0, 23.0, 5.0, 143, 0.3)
        for c, r, run in CD_SLAG:
            x, y = cd_channel(c, r)
            t.put(x, y, FIRE[0])
            t.put(x + 1, y, FIRE[1])
            t.put(x, y + 1, FIRE[1])
            t.put(x + 1, y + 1, FIRE[2])
            ooze(t, x, y + 2, run, stop=29)
        slag_pool(t, 8, 22, 30, 144, deep=range(11, 18))
        crack(t, ((12, 5), (13, 8), (11, 11), (13, 14)), wide=True)        # the drum split
        t.put(12, 9, FIRE[2])
        crack(t, ((3, 5), (4, 8), (2, 12), (4, 16), (3, 21), (5, 25)), wide=True)
        crack(t, ((29, 12), (27, 15), (28, 19), (27, 23), (28, 28)), wide=True)
        for x, y in ((30, 5), (29, 5), (30, 6), (30, 7), (28, 5), (29, 6), (30, 8), (27, 5)):
            t.clear(x, y)                            # a corner of the vault has fallen away
        t.put(29, 7, CONC[5])
        t.put(28, 6, CONC[5])
        t.put(CD_LAMP[0] + 1, CD_LAMP[1] + 1, HOLE)
        t.put(24, 22, HOLE)
    t.outline()
    if mode == 'on':
        lamp_shine(t, CD_LAMP[0] + 1, CD_LAMP[1] + 1)
        for i, (c, r) in enumerate(CD_LIT):
            if i == 4 and frame == 1:
                continue
            x, y = cd_channel(c, r)
            glow(t, x + 0.5, y + 0.5, 2.2, 0.6 - 0.12 * ((i + frame) % 3), CHERENKOV[2], skip=((x, y),))
    if melted:
        glow(t, 15.5, 29.0, 7.0, 0.4)
        smoke(t, 14, 3, 4, 145)
        smoke(t, 20, 6, 7, 146)
    return t.im


def candu_entombed():
    """The vault poured full: a concrete barrel over the drum on a slab, a trefoil on its end."""
    t = Tile()
    cx, rx, ry, spring, deep = 16.0, 13.0, 13.0, 23.0, 4
    for x in range(3, 29):
        nx = (x + 0.5 - cx) / rx
        e = ry * math.sqrt(max(0.0, 1 - nx * nx))
        front = int(round(spring - e))
        for y in range(front - deep, front):         # the barrel's top running back
            conc_px(t, x, y, 0 if y == front - deep and nx < 0.3 else 1 if nx < 0.5 else 2, 151)
        for y in range(front, 24):                   # its end wall
            s = 3 + (nx > 0.75) - (nx < -0.8)
            conc_px(t, x, y, s, 152)
            if (y - 6) % 5 == 4:
                t.tint(x, y, CONC[6], 0.18)
        t.put(x, front, CONC[0] if nx < 0.45 else CONC[1])
    concrete(t, 1, 22, 30, 24, 1, 153)               # the slab
    for x in range(1, 31):
        t.tint(x, 22, CONC[0], 0.55)
    for x in range(3, 29):
        t.tint(x, 23, CONC[6], 0.22)                 # the barrel's shade on it
        conc_px(t, x, 22, 3, 152)
    concrete(t, 1, 25, 30, 30, 3, 154, lifts=4)
    for x in range(1, 31):
        t.put(x, 25, CONC[0] if x < 23 else CONC[1])
    for y in range(22, 31):
        t.tint(30, y, CONC[6], 0.35)
        t.tint(29, y, CONC[6], 0.15)
    for x in range(6, 30, 6):
        for y in range(26, 31):
            t.tint(x, y, CONC[6], 0.22)
    for x, y0, y1 in ((8, 12, 19), (23, 11, 21), (5, 26, 30), (19, 26, 29), (27, 26, 30), (13, 7, 11)):
        for y in range(y0, y1):                      # rain streaks
            t.tint(x, y, CONC[6], 0.2)
    trefoil(t, 13, 13)
    for x in range(13, 21):
        t.tint(x, 20, CONC[6], 0.3)
    t.outline()
    return t.im


# -------------------------------------------------------- heavy water plant --

HP_A, HP_B = (6, 4), (17, 10)                        # (left edge, top row) of the two towers
HP_BEACON = (8, 1)
HP_VENT = (19, 6)
HP_LAMP = (26, 20)


def hp_tower(t, x0, top, bot=26):
    for y in range(top, bot + 1):
        w = (y - top) % 6
        for i, s in enumerate((2, 0, 1, 3, 5)):
            if w == 4:
                s = max(0, s - 1)                    # a flange between the sections
            elif w == 5:
                s += 2
            t.put(x0 + i, y, step(STEEL, s))
    for i, s in enumerate((1, 0, 1, 2, 4)):          # the domed head
        t.put(x0 + i, top - 1, step(STEEL, s))
    for i, s in enumerate((0, 1, 3)):
        t.put(x0 + 1 + i, top - 2, step(STEEL, s))


def hp_ladder(t, rail, rung, y0, y1):
    for y in range(y0, y1 + 1):
        t.put(rail, y, IRON[3])
        t.put(rung, y, STEEL[1] if y % 2 else IRON[7])


def hp_pipe(t, x0, x1, y):
    for x in range(x0, x1 + 1):
        t.put(x, y, HW[0] if x < x1 else HW[1])
        t.put(x, y + 1, HW[3] if x < x1 else HW[4])


def steam(t, x, y, frame):
    """A wisp of steam rising from (x, y) and leaning right."""
    for dy in range(6):
        lean = (dy + frame) // 3 + (dy * dy) // 12
        wide = 1 if 1 <= dy <= 4 else 0
        for dx in range(-wide, wide + 1):
            n = noise(dx + 4, dy + frame * 7, 165)
            if dx and n < 110:
                continue
            a = 215 - dy * 30 - abs(dx) * 55 + n // 6 - (30 if (dy + frame) % 3 == 0 else 0)
            t.veil(x + lean + dx, y - dy, STEAM, max(36, min(225, a)))


def heavy_water_plant(on=False, frame=0):
    t = Tile()
    for x in range(1, 31):                           # concrete plinth
        t.put(x, 27, step(CONC, 1 if x < 20 else 2))
        t.put(x, 28, step(CONC, 3 if noise(x, 0, 161) > 60 else 4))
        t.put(x, 29, CONC[5])
    (ax, atop), (bx, btop) = HP_A, HP_B
    # pipe bridges and a catwalk between the towers, drawn first so the towers stand in front
    hp_pipe(t, ax + 5, bx - 1, 12)
    hp_pipe(t, ax + 5, bx - 1, 22)
    for x in range(ax + 5, bx):
        t.put(x, 16, STEEL[1] if x % 2 else STEEL[2])            # the catwalk's grating
        t.put(x, 17, IRON[6])
    for x in (ax + 6, bx - 2):
        t.put(x, 14, STEEL[0])                       # handrail posts
        t.put(x, 15, STEEL[3])
    for x in range(ax + 5, bx - 1):                  # the overhead line from the tall tower's head
        t.put(x, 6, HW[0])
        t.put(x, 7, HW[3])
    t.put(bx - 2, 8, HW[1])
    t.put(bx - 1, 8, HW[3])
    t.put(bx - 1, 9, HW[2])
    t.put(14, 12, RED[0])                            # a valve wheel on the upper bridge
    t.put(14, 11, RED[1])
    hp_tower(t, ax, atop)
    hp_tower(t, bx, btop)
    hp_ladder(t, ax - 2, ax - 1, atop + 1, 26)
    hp_ladder(t, bx + 6, bx + 5, btop + 1, 26)
    t.put(HP_BEACON[0], HP_BEACON[1], BEACON_ON if on and frame != 2 else BEACON_OFF)
    t.put(HP_VENT[0], HP_VENT[1] + 1, IRON[2])       # the vent pipe on the short tower
    t.put(HP_VENT[0], HP_VENT[1], IRON[0])
    # a feed tank and its valve at the foot of the tall tower
    t.rect(1, 22, 3, 26, TANK[2])
    for y in range(22, 27):
        t.put(1, y, TANK[0])
        t.put(3, y, TANK[4])
    t.put(1, 21, TANK[1])
    t.put(2, 21, TANK[0])
    t.put(3, 21, TANK[3])
    t.put(2, 24, BRASS[0])
    # the pump house: brick under an iron roof, a door, a lamp, the delivery pipe
    bricks(t, 25, 19, 29, 26, seed=6)
    for y in range(19, 27):
        t.tint(29, y, BRICK[4], 0.4)
    for x in range(24, 31):
        t.put(x, 18, PLATE[1] if x < 29 else PLATE[3])
        if 25 <= x <= 29:
            t.put(x, 17, PLATE[0] if x < 28 else PLATE[1])
    t.rect(27, 22, 28, 26, PLATE[4])
    t.put(27, 22, PLATE[2])
    t.put(28, 24, BRASS[1])
    t.put(HP_LAMP[0], HP_LAMP[1], LAMP_ON if on else LAMP_OFF)
    if on and frame == 1:
        t.put(HP_LAMP[0], HP_LAMP[1], mix(LAMP_ON, (255, 255, 255), 0.3))
    for x in (22, 23, 24):
        t.put(x, 24, HW[0])
        t.put(x, 25, HW[3])
    t.outline()
    if on:
        lamp_shine(t, HP_LAMP[0], HP_LAMP[1])
        if frame != 2:
            for dx, dy in ((1, 1), (-1, 1), (0, 1)):
                t.tint(HP_BEACON[0] + dx, HP_BEACON[1] + dy, BEACON_ON, 0.3)
        steam(t, HP_VENT[0], HP_VENT[1] - 1, frame)
    return t.im


# -------------------------------------------------------------- later items --

def decay_halo(t, edge):
    """The faint blue-white glow that hugs a spent element, as round the spent slug."""
    halo = set()
    for x, y in edge:
        t.put(x, y, mix(OUTLINE, CHERENKOV[3], 0.3))
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, -1), (1, -1), (-1, 1)):
            if t.get(x + dx, y + dy) is None:
                halo.add((x + dx, y + dy, abs(dx) + abs(dy)))
    for x, y, k in sorted(halo, key=lambda h_: -h_[2]):
        t.put(x, y, CHERENKOV[0] if k == 1 else CHERENKOV[1], 150 if k == 1 else 80)


def stain(col, x, y, seed):
    """Heat stain and oxide bloom on a spent can."""
    n = noise(x, y, seed)
    if n > 185:
        return mix(col, (112, 78, 52), 0.5)
    if n < 56:
        return mix(col, (52, 62, 96), 0.5)
    return col


def magnox_element(spent=False):
    t = Tile()
    ramp = SPENT if spent else ALU
    x0, x1, y0, y1 = 5, 26, 14, 18
    for y in range(y0, y1 + 1):
        s = (2, 0, 1, 3, 5)[y - y0]
        for x in range(x0, x1 + 1):
            k = s
            turn = (x + (y - y0)) % 4                # the spiral fins, wound along the can
            if turn == 0:
                k += 3
            elif turn == 1:
                k = max(0, k - 1)
            if x in (15, 16):
                k = s + 1                            # the plain band at mid length
            col = step(ramp, k)
            t.put(x, y, stain(col, x, y, 171) if spent else col)
    for x, col in ((x0 - 1, 2), (x0 - 2, 3), (x1 + 1, 2), (x1 + 2, 3)):       # the plain end fittings
        for y in range(y0 + 1, y1):
            t.put(x, y, step(ramp, col + (y - y0 - 1) * 1 - (y == y0 + 1)))
    t.put(x0 - 3, y0 + 2, step(ramp, 4))             # the end cone and the lifting button
    t.put(x1 + 3, y0 + 2, step(ramp, 1))
    t.put(x1 + 4, y0 + 2, step(ramp, 4))
    edge = t.outline()
    if spent:
        decay_halo(t, edge)
    return t.im


def candu_bundle(spent=False):
    t = Tile()
    ramp = SPENT if spent else ZIRC
    x0, x1, y0, y1 = 8, 19, 11, 20
    h = y1 - y0 + 1
    for y in range(y0, y1 + 1):
        s = roll((y - y0 + 0.5) / h)
        between = (y - y0) % 2 == 1                  # the dark line between two rods
        for x in range(x0, x1 + 1):
            if x == x0 and y in (y0, y1):
                continue
            k = s + (3 if between else 0)
            if x == x0:
                k = s + 2                            # the far end plate
            elif x in (13, 14) and not between:
                k = max(0, s - 1) if x == 13 else s + 1          # bearing pads at mid length
            col = step(ramp, min(k, 6))
            t.put(x, y, stain(col, x, y, 181) if spent else col)

    def end(fx, fy, r):                              # the near end plate, the rod ends showing through its web
        return step(ramp, 1 if fx + fy < -0.3 else 3 if fx + fy > 0.6 else 2)

    disc(t, 20.5, (y0 + y1 + 1) / 2.0, 3.5, h / 2.0, end)
    for x, y in ((19, 13), (21, 13), (18, 15), (20, 15), (22, 15), (19, 17), (21, 17), (20, 19), (20, 12),
                 (22, 17), (18, 17), (19, 19)):
        t.put(x, y, step(ramp, 5 if (x, y) != (20, 15) else 6))
        if t.get(x, y - 1) is not None and (x, y - 1) not in ((20, 12),):
            t.put(x, y - 1, step(ramp, 0))
    edge = t.outline()
    if spent:
        decay_halo(t, edge)
    return t.im


def heavy_water():
    t = Tile()
    cx, rx, top, ry = 16.0, 5.5, 10.5, 2.0

    def wall(nx, w, x):
        s = round_shade(nx) + 1
        if 5 <= w < 9:                               # the white band and its stencilled mark
            if 6 <= w < 8 and x in (13, 15, 16, 18):
                return BLUE[4]
            if 6 <= w < 7 and x == 14:
                return BLUE[4]
            return step(WHITE, 0 if s < 3 else 1 if s < 5 else 2)
        if 2 <= w < 3 or 11 <= w < 12:
            s = max(0, s - 2)                        # rolled ribs
        elif 3 <= w < 4 or 12 <= w < 13:
            s += 1
        return step(BLUE, s)

    drum(t, cx, rx, top, 24.5, ry, wall)
    disc(t, cx, top, rx, ry, lambda fx, fy, r: (
        step(BLUE, 0 if fy < 0 else 2) if r > 0.8 else step(BLUE, 1 if fx + fy < 0.2 else 2)))
    t.put(13, 10, STEEL[0])                          # the bung and the vent plug
    t.put(14, 10, STEEL[4])
    t.put(18, 11, BLUE[5])
    t.outline()
    return t.im


# ------------------------------------------------------ light water reactor --

# the containment's pale painted concrete, light to dark
SHELL = [(242, 242, 236), (226, 226, 220), (206, 206, 202), (182, 182, 180), (156, 156, 156), (128, 128, 130),
         (98, 98, 102)]
# frost on the cold trap
FROST = [(246, 251, 255), (220, 236, 250), (184, 210, 236), (140, 172, 206)]
# uranium oxide pellets: black-brown ceramic
PELLET = [(122, 104, 90), (88, 73, 64), (56, 47, 43), (34, 29, 28)]
SALT = (92, 158, 104)                                # uranium tetrafluoride, "green salt"

LW_CX, LW_RX, LW_RY = 16.0, 12.5, 2.5                # the containment cylinder
LW_SPRING, LW_FOOT = 13.0, 27.0                      # where the dome springs from it, and its foot
LW_APEX, LW_RISE = 14.5, 11.5                        # the dome's centre row and its rise
LW_HATCH = (9.5, 21.5)
LW_LAMP = (13, 19)
LW_BEACON = (15, 1)
LW_RIBS = (6, 19, 25)                                # buttresses down the wall
# the melted dome's broken rim, x 9..23: (far lip, near lip)
LW_BREACH = ((8, 9), (6, 9), (5, 10), (5, 12), (4, 11), (5, 13), (4, 12), (4, 14), (5, 13), (4, 12), (5, 13),
             (6, 11), (6, 10), (7, 9), (8, 9))
LW_RUBBLE = ((0, 27, ('.Gg', 'Ggd', 'gdk')), (4, 29, ('Ggd', '.dk')), (25, 29, ('.Gg', 'gdk')),
             (28, 26, ('Gg.', 'ggd', '.dk')), (13, 30, ('Ggdk',)), (20, 30, ('gd',)))
LW_RUBBLE_TONE = {'G': SHELL[1], 'g': SHELL[3], 'd': SHELL[5], 'k': (38, 36, 36)}


def shell_px(t, x, y, s, seed):
    """One pixel of the containment's painted concrete."""
    col = step(SHELL, s)
    n = noise(x, y, seed)
    if n < 34:
        col = mix(col, SHELL[6], 0.12)
    elif n > 228:
        col = mix(col, SHELL[0], 0.3)
    t.put(x, y, col)


def lwr_reactor(mode='idle', frame=0):
    t = Tile()
    melted = mode == 'melted'

    def wall(nx, w, x):
        s = round_shade(nx) + 1
        if w < 1:
            s = max(0, s - 1)                        # the ring beam under the dome
        elif w < 2:
            s += 2
        elif w >= 12.5:
            s += 1                                   # the foot in shade
        if x in LW_RIBS and w >= 1:
            s += 1
        col = step(SHELL, s)
        n = noise(x, int(w), 201)
        if n < 34:
            col = mix(col, SHELL[6], 0.12)
        elif n > 228:
            col = mix(col, SHELL[0], 0.3)
        if int(w) in (5, 9):
            col = mix(col, SHELL[6], 0.1)            # lift lines of the pour
        return col

    drum(t, LW_CX, LW_RX, LW_SPRING, LW_FOOT, LW_RY, wall)
    for x in LW_RIBS:                                # each buttress's lit arris
        for y in range(16, 29):
            if t.get(x - 1, y) is not None and t.get(x, y) is not None:
                t.tint(x - 1, y, SHELL[0], 0.3)
    # the dome: a ball lit from the upper left
    for x in range(3, 29):
        nx = (x + 0.5 - LW_CX) / LW_RX
        c = math.sqrt(max(0.0, 1 - nx * nx))
        top = LW_APEX - LW_RISE * c
        ring = LW_SPRING + LW_RY * c
        for y in range(SIZE):
            if not (top <= y + 0.5 < ring):
                continue
            fy = (y + 0.5 - LW_APEX) / LW_RISE
            nz = math.sqrt(max(0.0, 1 - nx * nx - fy * fy))
            lit = -0.45 * nx - 0.55 * fy + 0.70 * nz
            s = 0 if lit > 0.95 else 1 if lit > 0.84 else 2 if lit > 0.66 else 3 if lit > 0.44 else 4 \
                if lit > 0.2 else 5
            if y + 1.5 >= ring:
                s += 1                               # the dome turns under to meet the ring beam
            shell_px(t, x, y, s, 202)
    # the equipment hatch: a round steel door in a collar
    hx, hy = LW_HATCH
    disc(t, hx, hy, 2.5, 2.5, lambda fx, fy, r: (
        step(IRON, 2 if fx + fy < -0.3 else 7 if fx + fy > 0.5 else 5) if r > 0.66
        else (HOLE if melted else step(STEEL, 1 if fx + fy < 0 else 3))))
    if not melted:
        t.put(9, 21, BRASS[0])                       # its hand wheel
    for x in range(8, 12):
        t.tint(x, 24, SHELL[6], 0.3)                 # the collar's shadow
    lamp_box(t, LW_LAMP[0], LW_LAMP[1], mode == 'on', frame == 1)
    # a personnel door at the foot, its step
    t.rect(21, 24, 23, 28, IRON[4])
    for y in range(24, 29):
        t.put(21, y, IRON[1])
        t.put(23, y, IRON[6])
    for x in range(21, 24):
        t.put(x, 23, STEEL[1])
    t.put(22, 26, BRASS[1])
    # the aircraft warning lamp on the crown
    bx, by = LW_BEACON
    if not melted:
        t.put(bx, by + 1, STEEL[2])
        t.put(bx + 1, by + 1, STEEL[4])
        lit = mode == 'on' and frame != 2
        t.put(bx, by, BEACON_ON if lit else RED[1])
        t.put(bx + 1, by, mix(BEACON_ON, RED[1], 0.4) if lit else RED[2])
        if mode == 'on' and frame == 0:
            t.put(bx, by, mix(BEACON_ON, (255, 255, 255), 0.35))
    if melted:
        for i, (far, near) in enumerate(LW_BREACH):  # the crown has gone: cut the far lip's line
            for y in range(0, far):
                t.clear(9 + i, y)
        soot(t, 16.0, 9.0, 12.5, 211, 0.62)
        soot(t, 16.0, 13.0, 7.5, 217, 0.5)
        soot(t, 9.5, 21.5, 5.0, 212, 0.3)
        for x, y0, n in ((8, 12, 5), (12, 14, 6), (17, 15, 4), (21, 12, 7), (24, 11, 4)):
            for y in range(y0, y0 + n):              # soot run down the wall
                t.tint(x, y, SOOT, 0.4 - 0.04 * (y - y0))
        for i, (far, near) in enumerate(LW_BREACH):
            x = 9 + i
            for y in range(far, near):               # looking in: the far wall, lit from below
                k = near - y
                mid = 12 <= x <= 20
                if k == 1:
                    col = FIRE[0] if mid and i % 2 else FIRE[1]
                elif k == 2:
                    col = FIRE[1] if mid else FIRE[2]
                elif k == 3:
                    col = FIRE[2] if mid else FIRE[3]
                elif k == 4:
                    col = FIRE[3] if mid else mix(HOLE, FIRE[3], 0.5)
                else:
                    col = mix(HOLE, FIRE[3], 0.3 if noise(x, y, 213) > 90 else 0.12)
                t.put(x, y, col)
            t.put(x, far, mix(SHELL[5], SOOT, 0.45))  # the far lip's broken edge
            t.put(x, near, mix(SHELL[4], SOOT, 0.5) if i % 3 else mix(SHELL[1], SOOT, 0.3))
        for x, y in ((11, 4), (19, 4), (22, 6)):     # bent reinforcing bars standing out of the lip
            t.put(x, y, IRON[5])
        t.put(12, 3, IRON[5])
        t.put(23, 5, IRON[5])
        t.put(10, 21, FIRE[2])                       # the hatch blown in, fire behind it
        t.put(9, 22, FIRE[3])
        crack(t, ((9, 10), (8, 13), (9, 17), (7, 20)), wide=True)
        crack(t, ((23, 10), (24, 14), (23, 18), (25, 22), (24, 27)), wide=True)
        crack(t, ((17, 16), (18, 19), (17, 22)))
        for x, y, rows in LW_RUBBLE:                 # fallen pieces of the dome at the foot
            for dy, row in enumerate(rows):
                for dx, ch in enumerate(row):
                    if ch != '.':
                        t.put(x + dx, y + dy, LW_RUBBLE_TONE[ch])
        t.put(LW_LAMP[0] + 1, LW_LAMP[1] + 1, HOLE)
    t.outline()
    if mode == 'on':
        lamp_shine(t, LW_LAMP[0] + 1, LW_LAMP[1] + 1)
        if frame != 2:
            for dx, dy in ((-1, 2), (0, 2), (1, 2), (2, 2)):
                t.tint(bx + dx, by + dy, BEACON_ON, 0.34 if frame == 0 else 0.2)
        shimmer(t, range(3, 29), range(0, 6), frame, 214)        # warm air over the dome
    if melted:
        glow(t, 16.0, 11.0, 7.0, 0.3)
        for dy in range(9):                          # the plume: smoke and steam rolling up out of the breach
            y = 8 - dy
            mid = 15 + dy // 2
            wide = 1 + (dy + 1) // 2
            for dx in range(-wide, wide + 1):
                n = noise(dx + 9, dy, 215)
                if abs(dx) == wide and n < 90:
                    continue
                pale = n > 190 or (dx < -1 and dy > 4)
                a = 240 - dy * 9 - abs(dx) * 22 + n // 8
                t.veil(mid + dx, y, (132, 130, 130) if pale else (46, 44, 44), max(70, min(240, a)))
        t.put(27, 29, FIRE[3])                       # embers in the rubble
        t.put(2, 28, FIRE[2])
    return t.im


def lwr_entombed():
    """A stepped sarcophagus climbing to one side, a buttress wall on its tall block, props on the low side."""
    t = Tile()
    for x0, x1, top, front, bot, seed in ((17, 29, 1, 4, 12, 221), (8, 30, 10, 13, 22, 222), (1, 30, 21, 24, 30, 223)):
        concrete(t, x0, top, x1, front - 1, 1, seed)
        for x in range(x0, x1 + 1):
            t.tint(x, top, CONC[0], 0.55)
        concrete(t, x0, front, x1, bot, 3, seed + 3, lifts=5)
        for x in range(x0, x1 + 1):
            t.put(x, front, CONC[0] if x < x0 + (x1 - x0) * 3 // 4 else CONC[1])
        for y in range(top, bot + 1):
            t.tint(x1, y, CONC[6], 0.35)
            t.tint(x1 - 1, y, CONC[6], 0.15)
    for x in range(18, 29, 3):                       # the buttress wall: steel-faced fins
        for y in range(5, 10):
            t.tint(x, y, CONC[6], 0.35)
            t.tint(x + 1, y, CONC[0], 0.3)
    for x0, x1, y in ((17, 29, 10), (8, 30, 21)):    # each block shades the step behind it
        for x in range(x0, x1 + 1):
            t.tint(x, y, CONC[6], 0.3)
    for x in range(7, 30, 6):                        # shutter joints in the slab
        for y in range(25, 31):
            t.tint(x, y, CONC[6], 0.22)
    for i in range(5):                               # two raking props against the low side
        for x0 in (3, 6):
            x, y = x0 + i, 20 - i * 2
            if x < 8:
                t.put(x, y, CONC[1])
                t.put(x, y + 1, CONC[4])
    for x, y0, y1 in ((21, 5, 9), (27, 5, 10), (20, 14, 20), (26, 14, 21), (4, 25, 29), (15, 25, 28), (25, 25, 30)):
        for y in range(y0, y1):                      # rain streaks
            t.tint(x, y, CONC[6], 0.2)
    trefoil(t, 10, 14)
    for x in range(10, 18):
        t.tint(x, 21, CONC[6], 0.3)
    t.outline()
    return t.im


# ---------------------------------------------------------- steam generator --

# (row, left, right) of the vessel: the outlet nozzle, the steam drum, the cone, the tube shell, the channel head
SG_ROWS = ((4, 13, 14), (5, 13, 14), (6, 11, 16), (7, 10, 17)) + tuple((y, 9, 18) for y in range(8, 16)) \
    + ((16, 10, 17),) + tuple((y, 11, 16) for y in range(17, 26)) + ((26, 12, 15),)
SG_LAMP = (4, 15)
SG_OUTLET = (13, 3)


def steam_generator(on=False, frame=0):
    t = Tile()
    for x in range(3, 28):                           # the concrete pad
        t.put(x, 28, step(CONC, 1 if x < 19 else 2))
        t.put(x, 29, step(CONC, 3 if noise(x, 0, 231) > 60 else 4))
        t.put(x, 30, CONC[5])
    # the hot leg: a fat pipe stub out of the channel head to a bolted flange
    for x in range(17, 26):
        for i, s in enumerate((1, 0, 1, 3, 5)):
            t.put(x, 21 + i, step(TANK, s + (x == 17)))
    for x in (25, 26):
        for i, s in enumerate((1, 0, 1, 2, 3, 4, 6)):
            t.put(x, 20 + i, step(STEEL, s + (x == 26)))
    t.put(27, 22, HOLE)                              # the open bore
    t.put(27, 23, HOLE)
    t.put(27, 24, HOLE)
    t.put(27, 21, STEEL[3])
    t.put(27, 25, STEEL[5])
    for x in (20, 21):                               # its saddle on the pad
        for y in range(26, 28):
            t.put(x, y, IRON[3] if x == 20 else IRON[6])
    # the vessel
    for y, x0, x1 in SG_ROWS:
        half = (x1 - x0 + 1) / 2.0
        for x in range(x0, x1 + 1):
            s = round_shade((x + 0.5 - (x0 + half)) / half)
            if y in (4, 6):
                s = max(0, s - 1)                    # the nozzle's lip, the top of the head
            elif y in (11, 20):
                s = max(0, s - 1)                    # girth welds and lagging bands
            elif y in (12, 21, 16):
                s += 1
            elif y == 26:
                s += 2
            t.put(x, y, step(STEEL, s))
    for x in (12, 13):                               # a manway on the steam drum
        t.put(x, 9, STEEL[4] if x == 12 else STEEL[5])
        t.put(x, 10, STEEL[5] if x == 12 else STEEL[6])
    t.put(12, 8, STEEL[0])
    for x in range(10, 18):                          # the support skirt
        t.put(x, 27, IRON[2] if x < 15 else IRON[5])
    t.put(10, 26, IRON[3])
    t.put(11, 26, IRON[4])
    t.put(16, 26, IRON[5])
    t.put(17, 26, IRON[6])
    # a sight glass up the steam drum
    for y in range(9, 15):
        t.put(20, y, GLASS[0] if y < 11 else WATER[1])
    t.put(20, 8, BRASS[0])
    t.put(20, 15, BRASS[1])
    t.put(19, 9, BRASS[1])
    t.put(19, 14, BRASS[2])
    # the instrument stand: a dial gauge, the lamp box, an impulse line to the drum
    for y in range(13, 28):
        t.put(5, y, IRON[2] if y % 4 else IRON[4])
    disc(t, 5.5, 10.5, 2.5, 2.5, lambda fx, fy, r: (
        step(BRASS, 0 if fx + fy < -0.3 else 2 if fx + fy > 0.4 else 1) if r > 0.62 else WHITE[0]))
    t.put(5, 10, SIGN_K)                             # the needle
    t.put(6, 9, RED[0])
    t.put(8, 10, BRASS[1])
    for x in (7, 8):
        t.put(x, 13, BRASS[1 if x == 7 else 2])
    t.put(8, 11, BRASS[1])
    t.put(8, 12, BRASS[2])
    lamp_box(t, SG_LAMP[0], SG_LAMP[1], on, frame == 1)
    t.put(4, 27, IRON[5])
    t.put(6, 27, IRON[6])
    t.outline()
    if on:
        lamp_shine(t, SG_LAMP[0] + 1, SG_LAMP[1] + 1)
        steam(t, SG_OUTLET[0], SG_OUTLET[1], frame)
    return t.im


# --------------------------------------------------------- conversion plant --

CV_LAMP = (5, 13)
CV_AMBER = (30, 16)
CV_VENT = (25, 6)
CV_CANS = (21, 24, 27)


def conversion_plant(on=False, frame=0):
    t = Tile()
    for x in range(1, 31):                           # concrete plinth, its edge striped yellow and white
        t.put(x, 27, step(CONC, 1 if x < 20 else 2))
        t.put(x, 28, YELLOW[1] if ((x + 1) // 3) % 2 == 0 else WHITE[0])
        t.put(x, 29, YELLOW[2] if (x // 3) % 2 == 0 else WHITE[1])
        t.put(x, 30, CONC[5])
    # the off-gas line over the top, from the reactor's head to the cold trap; the vent stack
    hp_pipe(t, 6, 17, 3)
    t.put(6, 5, HW[1])
    t.put(7, 5, HW[4])
    for y in range(5, 10):
        t.put(16, y, HW[0])
        t.put(17, y, HW[3])
    t.put(11, 2, RED[0])                             # a valve wheel
    t.put(12, 2, RED[1])
    t.put(11, 1, RED[1])
    column(t, 25, 26, 8, 15, IRON)
    t.put(25, 7, IRON[0])
    t.put(26, 7, IRON[3])
    hp_pipe(t, 11, 13, 21)                           # the transfer line at the foot
    hp_pipe(t, 20, 29, 16)                           # the filling manifold over the cylinders
    # the fluorination reactor: a flanged upright vessel on legs, a feed hopper of green salt
    for y in range(6, 24):
        x0, x1 = (4, 8) if y == 6 else (3, 9) if y == 7 else (2, 10)
        half = (x1 - x0 + 1) / 2.0
        for x in range(x0, x1 + 1):
            s = round_shade((x + 0.5 - (x0 + half)) / half)
            if y in (9, 19):
                t.put(x, y, step(STEEL, s))          # bolted flanges
                continue
            if y in (10, 20):
                s += 2
            elif y == 6:
                s = max(0, s - 1)
            elif y == 23:
                s += 1
            t.put(x, y, step(TANK, s))
    for x in (3, 5, 7, 9):
        t.put(x, 9, STEEL[5])                        # flange bolts
    for x in (2, 3, 9, 10):
        for y in range(24, 27):
            t.put(x, y, IRON[3] if x in (2, 9) else IRON[6])
    t.put(6, 24, TANK[3])                            # the ash outlet
    t.put(6, 25, TANK[5])
    for x in (1, 2, 3):                              # the hopper
        t.put(x, 4, STEEL[0] if x < 3 else STEEL[3])
        t.put(x, 5, STEEL[1] if x < 3 else STEEL[4])
    t.put(2, 4, SALT)
    t.put(2, 3, SALT)
    t.put(3, 6, STEEL[3])
    t.put(2, 6, STEEL[2])
    t.put(8, 15, RED[0])                             # a heater switch under the lamp box's side
    lamp_box(t, CV_LAMP[0], CV_LAMP[1], on, frame == 1)
    # the cold trap: a jacketed vessel white with frost, icicles under the jacket
    for y in range(10, 26):
        x0, x1 = (15, 18) if y in (10, 25) else (14, 19)
        half = (x1 - x0 + 1) / 2.0
        for x in range(x0, x1 + 1):
            s = round_shade((x + 0.5 - (x0 + half)) / half)
            n = noise(x, y, 241)
            if y in (13, 21):
                col = step(HW, s)                    # the coolant jacket's rings
            elif y >= 22:
                col = step(STEEL, s + 1)
                if n > 150:
                    col = mix(col, FROST[1], 0.6)
            else:
                col = step(FROST, 0 if s < 2 else 1 if s < 4 else 2 if s < 5 else 3)
                if n > 222:
                    col = FROST[0]
                elif n < 30:
                    col = mix(col, STEEL[3], 0.5)
            t.put(x, y, col)
    for x, y in ((14, 22), (16, 22), (16, 23), (19, 22), (18, 22), (18, 23), (18, 24)):
        t.put(x, y, FROST[0] if (x + y) % 2 else FROST[1])       # icicles
    for x in (14, 19):
        t.put(x, 26, IRON[4] if x == 14 else IRON[6])
    t.put(15, 26, FROST[1])                          # rime dripped on the plinth
    t.put(16, 27, FROST[0])
    t.put(17, 27, FROST[1])
    # the row of small product cylinders under the manifold
    for i, x in enumerate(CV_CANS):
        can(t, x, 20, 7)
        for dx in range(3):
            t.put(x + dx, 23, step(YELLOW, (1, 0, 3)[dx]))        # each one's painted band
        t.put(x + 1, 18, HW[2])                      # its filling pigtail and valve
        t.put(x + 1, 19, BRASS[0])
    t.put(CV_AMBER[0], CV_AMBER[1], AMBER_OFF)
    t.put(CV_AMBER[0], CV_AMBER[1] + 1, PLATE[3])
    if on:
        t.put(CV_AMBER[0], CV_AMBER[1], AMBER if frame != 2 else mix(AMBER, AMBER_OFF, 0.55))
    t.outline()
    if on:
        lamp_shine(t, CV_LAMP[0] + 1, CV_LAMP[1] + 1)
        if frame != 2:
            for dx, dy in ((-1, 0), (0, -1)):
                t.tint(CV_AMBER[0] + dx, CV_AMBER[1] + dy, AMBER, 0.3)
        steam(t, CV_VENT[0], CV_VENT[1], frame)
    return t.im


# ------------------------------------------------------- centrifuge cascade --

CF_COLS = tuple(2 + 6 * i for i in range(5))         # left edge of each rotor, four pixels wide
CF_ROWS = tuple(2 + 7 * i for i in range(4))         # top row of each rotor's cap
CF_PANEL = (4, 3)                                    # (col, row) of the place the control box takes
CF_GLINT = ((1, 0), (2, 1), (1, 1))                  # where the cap's highlight sits, frame by frame
CF_FLOOR = [(120, 122, 126), (102, 104, 108), (84, 86, 90), (62, 64, 68), (44, 46, 50)]
CF_CAP = ((None, 1, 2, None), (1, 0, 1, 4), (6, 3, 4, 6))         # the round cap: a pale top in a dark rim
CF_BODY = ((4, 3, 5, 6), (5, 4, 5, 6))               # the casing's side below it, in the cap's shade


def centrifuge_cascade(on=False, frame=0):
    t = Tile()
    for y in range(SIZE):                            # the hall floor: sealed grey, a kerb round the cell
        for x in range(SIZE):
            d = min(x, y, 31 - x, 31 - y)
            col = CF_FLOOR[4] if d == 0 else CF_FLOOR[2]
            if d and noise(x, y, 251) < 30:
                col = mix(col, CF_FLOOR[3], 0.3)
            t.put(x, y, col)
    for y in CF_ROWS:                                # pipe headers between the rows
        for x in range(1, 31):
            t.put(x, y + 5, HW[1] if x % 6 else HW[0])
            t.put(x, y + 6, HW[4] if x % 6 else HW[3])
            t.tint(x, y + 7, CF_FLOOR[4], 0.45)      # and the shade under each
    for r, y in enumerate(CF_ROWS):
        for c, x in enumerate(CF_COLS):
            if (c, r) == CF_PANEL:
                continue
            for dy, row in enumerate(CF_CAP):
                for dx, k in enumerate(row):
                    if k is not None:
                        t.put(x + dx, y + dy, step(STEEL, k))
            t.put(x, y, CF_FLOOR[4])                 # the rim's dark corners
            t.put(x + 3, y, CF_FLOOR[4])
            for dy, row in enumerate(CF_BODY):
                for dx, k in enumerate(row):
                    t.put(x + dx, y + 3 + dy, step(STEEL, k))
            for dy in range(1, 5):                   # the shadow each throws on the floor
                t.put(x + 4, y + dy, CF_FLOOR[4])
            t.put(x - 1, y + 2, CF_FLOOR[3])
            t.put(x + 1, y + 5, STEEL[1])            # its feed and take-off pigtails on the header
            t.put(x + 2, y + 5, STEEL[4])
            gx, gy = CF_GLINT[(frame + c + r * 2) % 3] if on else CF_GLINT[0]
            if on:
                t.put(x + gx, y + gy, (252, 254, 255))
                t.put(x + 3 - gx, y + 1 - gy, STEEL[3])          # the dark of the spin opposite the glint
    c, r = CF_PANEL                                  # the control box at the end of the last row
    x, y = CF_COLS[c], CF_ROWS[r]
    t.rect(x, y, x + 3, y + 4, PLATE[2])
    for dx in range(4):
        t.put(x + dx, y, PLATE[0])
        t.put(x + dx, y + 4, PLATE[4])
    for dy in range(1, 5):
        t.put(x + 3, y + dy, PLATE[4])
        t.put(x + 4, y + dy, CF_FLOOR[4])
    t.put(x + 1, y + 1, LAMP_ON if on else LAMP_OFF)
    if on and frame == 1:
        t.put(x + 1, y + 1, mix(LAMP_ON, (255, 255, 255), 0.3))
    t.put(x + 2, y + 1, AMBER_OFF)
    t.put(x + 1, y + 3, BRASS[1])
    t.put(x + 2, y + 3, RED[0])
    if on:
        lamp_shine(t, x + 1, y + 1)
    return t.im


# -------------------------------------------------------- enrichment items --

def uf6_cylinder():
    t = Tile()
    x0, x1, y0, y1 = 8, 22, 11, 20
    h = y1 - y0 + 1
    for y in range(y0, y1 + 1):
        s = roll((y - y0 + 0.5) / h)
        for x in range(x0 - 1, x1 + 2):
            if x in (x0 - 1, x1 + 1) and not (y0 + 2 <= y <= y1 - 2):
                continue                             # the dished heads
            if x in (x0, x1) and y in (y0, y1):
                continue
            k = s
            if x in (x0 - 1, x1 + 1):
                k = s + 1
            if x in (x0 + 2, x1 - 2):
                k = max(0, s - 1)                    # stiffening rings
            elif x in (x0 + 3, x1 - 1):
                k = s + 2
            if 14 <= x <= 16:
                col = step(YELLOW, min(4, (k * 2 + 1) // 3))     # the painted band
            else:
                col = step(ALU, k)
            t.put(x, y, col)
    t.put(14, 15, SIGN_K)                            # a stencilled mark on the band
    t.put(15, 16, SIGN_K)
    t.put(16, 15, SIGN_K)
    for y in range(14, 18):                          # the valve cover on the near end
        t.put(24, y, step(PLATE, (0, 1, 2, 4)[y - 14]))
        t.put(25, y, step(PLATE, (1, 2, 3, 4)[y - 14]))
    t.put(25, 15, BRASS[0])
    t.put(x0 + 1, y0 - 1, ALU[2])                    # lifting lugs along the top
    t.put(x1 - 3, y0 - 1, ALU[2])
    t.outline()
    return t.im


EU_PELLETS = ((10, 16), (13, 16), (16, 16), (19, 16), (11, 18), (14, 18), (17, 18), (20, 18), (10, 20), (13, 20),
              (16, 20), (19, 20), (14, 14), (17, 14))


def enriched_uranium():
    t = Tile()
    # a shallow steel tray seen from above and in front
    for x in range(9, 23):
        t.put(x, 15, STEEL[1] if x < 19 else STEEL[2])           # the far rim
        t.put(x, 22, STEEL[0] if x < 19 else STEEL[1])           # the near rim, then the wall under it
        t.put(x, 23, STEEL[3])
        t.put(x, 24, STEEL[5])
    for y in range(15, 25):
        t.put(8, y, STEEL[1] if y < 23 else STEEL[3])
        t.put(23, y, STEEL[4] if y < 23 else STEEL[6])
    t.rect(9, 16, 22, 21, (24, 21, 21))
    for x in range(9, 23):
        t.put(x, 16, (40, 38, 40))                   # the rim's shadow inside
    for i, (x, y) in enumerate(EU_PELLETS):          # pellets standing on end: a round top over a short side
        t.put(x, y, PELLET[0])
        t.put(x + 1, y, PELLET[1])
        t.put(x, y + 1, PELLET[2])
        t.put(x + 1, y + 1, PELLET[3])
    for x, y in ((12, 14), (19, 14)):                # two lying on their sides on the heap
        t.put(x, y, PELLET[1])
        t.put(x + 1, y, PELLET[0] if x == 12 else PELLET[2])
        t.put(x, y + 1, PELLET[3])
        t.put(x + 1, y + 1, PELLET[2])
    t.put(15, 13, PELLET[0])
    t.put(16, 13, PELLET[2])
    t.put(13, 22, STEEL[0])
    t.outline()
    return t.im


LA_GRIDS = (9, 15, 21)                               # left column of each spacer grid


def lwr_assembly(spent=False):
    t = Tile()
    ramp = SPENT if spent else ZIRC
    steel = SPENT if spent else STEEL
    x0, x1, y0, y1 = 6, 25, 13, 19
    for y in range(y0, y1 + 1):                      # the rods: thin bright tubes, dark between them
        s = (1, 5, 0, 5, 2, 6, 3)[y - y0]
        for x in range(x0, x1 + 1):
            col = step(ramp, s)
            t.put(x, y, stain(col, x, y, 261) if spent else col)
    for gx in LA_GRIDS:                              # spacer grids: straps round the bundle
        for y in range(y0 - 1, y1 + 2):
            s = roll((y - y0 + 1.5) / 9.0)
            col_a, col_b = step(ramp, min(6, s + 1)), step(ramp, min(6, s + 3))
            if spent:
                col_a, col_b = stain(col_a, gx, y, 262), stain(col_b, gx + 1, y, 262)
            t.put(gx, y, col_a)
            t.put(gx + 1, y, col_b)
    for y in range(y0 - 1, y1 + 2):                  # the bottom nozzle on its feet, the top nozzle and its handle
        s = roll((y - y0 + 1.5) / 9.0)
        foot = y in (y0 - 1, y0, y1, y1 + 1)
        if foot:
            t.put(x0 - 4, y, step(steel, s + 2))
        t.put(x0 - 3, y, step(steel, s + 1))
        t.put(x0 - 2, y, step(steel, s))
        t.put(x0 - 1, y, step(steel, s + 2))
        t.put(x1 + 1, y, step(steel, s))
        t.put(x1 + 2, y, step(steel, s + 1))
        t.put(x1 + 3, y, step(steel, s + 3))
        if y in (y0 - 1, y1 + 1) or y == y0 + 3:
            t.put(x1 + 4, y, step(steel, s + 2))     # hold-down springs and the grapple post
    t.put(x1 + 5, y0 + 3, step(steel, 2))
    edge = t.outline()
    if spent:
        decay_halo(t, edge)
    return t.im


# --------------------------------------------------------- research reactor --

# lead shielding: a dull blue-grey
LEAD = [(138, 142, 152), (112, 116, 126), (90, 94, 104), (70, 73, 82), (52, 55, 63), (38, 40, 47), (27, 28, 34)]
MURK = (104, 104, 62)                                  # the pool's water once the core has gone

RR_X0, RR_X1 = 2, 29                                 # the concrete surround
RR_TOP, RR_FRONT, RR_BOT = 4, 23, 30
RR_CX, RR_CY, RR_RX, RR_RY = 15.5, 13.0, 11.5, 7.0   # the pool's mouth in the top face
RR_DROP = 1                                          # the water stands this far below the rim
RR_CORE = (11, 14, 19, 18)                           # the core grid on the bottom
RR_BRIDGE = (11, 12)                                   # rows of the bridge deck
RR_DRIVES = (11, 15, 19)                             # left column of each control rod drive
RR_LAMP = (4, 9)
RR_POSTS = (2, 9, 16, 22, 29)
RR_RAIL = (2, 21)                                    # rows of the back and front rails


def rr_cells():
    """The core's fuel positions: (x, y) of each cell between the grid bars."""
    x0, y0, x1, y1 = RR_CORE
    return [(x, y) for y in range(y0 + 1, y1, 2) for x in range(x0 + 1, x1, 2)]


def rr_water(x, y):
    """How far inside the water surface (x, y) lies: None outside it, 0 at the edge to 1 at the middle."""
    fx = (x + 0.5 - RR_CX) / (RR_RX - 1.2)
    fy = (y + 0.5 - RR_CY - RR_DROP) / (RR_RY - 1.9)
    r = math.hypot(fx, fy)
    return None if r > 1.0 else 1.0 - r


def research_reactor(mode='idle', frame=0):
    t = Tile()
    melted = mode == 'melted'
    # the surround: a lit top face round the pool and the front face below it
    concrete(t, RR_X0, RR_TOP, RR_X1, RR_FRONT - 1, 1, 301)
    for x in range(RR_X0, RR_X1 + 1):
        t.tint(x, RR_TOP, CONC[0], 0.6)
    concrete(t, RR_X0, RR_FRONT, RR_X1, RR_BOT, 3, 302, lifts=4)
    for x in range(RR_X0, RR_X1 + 1):
        t.put(x, RR_FRONT, CONC[0] if x < 22 else CONC[1])
    for y in range(RR_TOP, RR_BOT + 1):
        t.tint(RR_X1, y, CONC[6], 0.35)
        t.tint(RR_X1 - 1, y, CONC[6], 0.15)
    # a beam port in the front face: a round steel plug in its collar
    for x, y, col in ((15, 25, STEEL[2]), (16, 25, STEEL[3]), (14, 26, STEEL[1]), (15, 26, STEEL[0]),
                      (16, 26, STEEL[2]), (17, 26, STEEL[4]), (14, 27, STEEL[2]), (15, 27, STEEL[2]),
                      (16, 27, STEEL[4]), (17, 27, STEEL[5]), (15, 28, STEEL[4]), (16, 28, STEEL[5])):
        t.put(x, y, col)
    # the pool: a steel rim, the liner wall on the far side, the water deepening to the middle
    core = set()
    for y in range(RR_TOP, RR_FRONT):
        for x in range(RR_X0, RR_X1 + 1):
            fx, fy = (x + 0.5 - RR_CX) / RR_RX, (y + 0.5 - RR_CY) / RR_RY
            r = math.hypot(fx, fy)
            if r > 1.0:
                continue
            if math.hypot((x + 0.5 - RR_CX) / (RR_RX - 1.2), (y + 0.5 - RR_CY) / (RR_RY - 1.0)) > 1.0:
                t.put(x, y, step(STEEL, 0 if fx + fy < -0.3 else 2 if fx + fy > 0.9 else 1))      # the rim
                continue
            w = rr_water(x, y)
            if w is None:                            # the liner wall above the water: pale, in the rim's shade
                t.put(x, y, mix(STEEL[4], WATER[4], 0.6 if fx > -0.3 else 0.8) if fy < 0.2 else WATER[2])
                continue
            s = 1 + int(w * 5.5)                     # shallow blue at the wall, near black over the core
            if fx + fy < -0.45:
                s += 1                               # the wall's shadow
            col = step(WATER, min(s, 5))
            if noise(x, y, 303) < 30:
                col = mix(col, WATER[6], 0.2)
            t.put(x, y, col)
    x0, y0, x1, y1 = RR_CORE
    for y in range(y0, y1 + 1):                      # the core: a small dark grid deep in the water
        for x in range(x0, x1 + 1):
            if (x in (x0, x1)) and (y in (y0, y1)):
                continue
            bar = (x - x0) % 2 == 0 or (y - y0) % 2 == 0
            t.put(x, y, (26, 52, 92) if bar and (x - x0) % 2 == 0 and x < 16 else (18, 38, 72) if bar else WATER[6])
            core.add((x, y))
    for x, y, n in ((8, 8, 3), (20, 8, 4), (6, 15, 3), (22, 15, 3), (7, 17, 2), (14, 20, 3)):          # ripples
        for i in range(n):
            t.tint(x + i, y, (190, 226, 250), 0.3 if 0 < i < n - 1 or n < 3 else 0.18)
    if mode == 'on':
        k = (0, 1, 2)[frame]                         # the pulse: steady, brighter, dimmer
        lift = (0.0, 0.22, -0.2)[frame]
        for i, (x, y) in enumerate(rr_cells()):
            hot = 1 < i % 4 + (i // 4) * 0 < 3 or i in (5, 6)
            col = CHERENKOV[1] if hot else CHERENKOV[2]
            if lift > 0:
                col = mix(col, CHERENKOV[0], lift * (2.2 if hot else 1.2))
            elif lift < 0:
                col = mix(col, CHERENKOV[3], -lift * 2.5)
            t.put(x, y, col)
        for x, y in core:
            if (x, y) not in rr_cells():
                t.put(x, y, mix((18, 38, 72), CHERENKOV[3], 0.55 + lift))
        for y in range(RR_TOP, RR_FRONT):            # the blue light fills the water round it
            for x in range(RR_X0, RR_X1 + 1):
                if (x, y) in core or rr_water(x, y) is None:
                    continue
                d = math.hypot((x + 0.5 - 15.5), (y + 0.5 - 16.5) * 1.4)
                reach = 9.0 + 6.0 * lift
                if d < reach:
                    t.tint(x, y, CHERENKOV[2], (0.62 + lift) * (1.0 - d / reach))
    if melted:
        for y in range(RR_TOP, RR_FRONT):            # the water gone murky
            for x in range(RR_X0, RR_X1 + 1):
                if rr_water(x, y) is not None:
                    t.tint(x, y, MURK, 0.55 + (noise(x, y, 304) % 5) * 0.05)
        for i, (x, y) in enumerate(rr_cells()):      # what is left of the core, glowing through it
            if i in (0, 7, 11):
                continue
            t.put(x, y, step(FIRE, (0, 1, 1, 2)[noise(x, y, 305) % 4]))
        for x, y in core:
            if (x, y) not in rr_cells():
                t.put(x, y, mix((40, 30, 22), FIRE[3], 0.5 if noise(x, y, 306) > 110 else 0.15))
        for y in range(RR_TOP, RR_FRONT):
            for x in range(RR_X0, RR_X1 + 1):
                if (x, y) in core or rr_water(x, y) is None:
                    continue
                d = math.hypot((x + 0.5 - 15.5), (y + 0.5 - 16.5) * 1.4)
                if d < 8.0:
                    t.tint(x, y, GLOW, 0.6 * (1.0 - d / 8.0))
    # control rods: thin lines from the bridge down to the core
    for dx in RR_DRIVES:
        if melted and dx == RR_DRIVES[1]:
            continue
        for y in range(RR_BRIDGE[1] + 1, RR_CORE[1]):
            t.tint(dx + (dx < 15), y, STEEL[1], 0.4)
    # the bridge across the pool, its shadow on the water, the drives standing on it
    gap = range(14, 19) if melted else ()
    for x in range(RR_X0 + 1, RR_X1):
        if x in gap:
            continue
        sag = 0
        if melted and x in (12, 13):
            sag = x - 11                             # the broken end hangs into the pool
        if melted and x == 19:
            sag = 1
        t.put(x, RR_BRIDGE[0] + sag, STEEL[0] if x % 4 else STEEL[1])
        t.put(x, RR_BRIDGE[1] + sag, STEEL[4])
        if not sag:
            t.tint(x, RR_BRIDGE[1] + 1, WATER[6] if rr_water(x, RR_BRIDGE[1] + 1) is not None else CONC[6], 0.45)
    for i, dx in enumerate(RR_DRIVES):
        if melted and i == 1:
            continue                                 # this one went down with the deck
        t.put(dx, 8, STEEL[1])
        t.put(dx + 1, 8, IRON[0])
        t.put(dx, 9, IRON[0])
        t.put(dx + 1, 9, IRON[3])
        t.put(dx, 10, IRON[3])
        t.put(dx + 1, 10, IRON[6])
        t.put(dx, 7, STEEL[0] if not melted else IRON[5])        # the drive shaft's top
    lx, ly = RR_LAMP
    t.rect(lx - 1, ly, lx + 1, ly + 1, PLATE[2])     # the lamp box at the bridge's end
    t.put(lx - 1, ly, PLATE[0])
    t.put(lx + 1, ly + 1, PLATE[4])
    lamp = HOLE if melted else LAMP_ON if mode == 'on' else LAMP_OFF
    if mode == 'on' and frame == 1:
        lamp = mix(LAMP_ON, (255, 255, 255), 0.3)
    t.put(lx, ly, lamp)
    t.put(lx, ly + 1, BRASS[1])
    # the railing round the surround
    lost = set(range(18, 27)) if melted else set()
    for x in range(RR_X0, RR_X1 + 1):
        if x not in lost:
            t.put(x, RR_RAIL[0], STEEL[1] if x % 2 else STEEL[2])
        if not (melted and 6 <= x <= 12):
            t.put(x, RR_RAIL[1], STEEL[0] if x % 2 else STEEL[1])
            t.tint(x, RR_RAIL[1] + 1, CONC[6], 0.3)
    for x in RR_POSTS:
        if x not in lost:
            t.put(x, RR_RAIL[0] + 1, STEEL[3])
        if not (melted and 6 <= x <= 12):
            t.put(x, RR_RAIL[1] + 1, STEEL[2])
            t.put(x, RR_RAIL[1] + 2, STEEL[4])
    for y in range(RR_RAIL[0] + 2, RR_RAIL[1]):      # the side rails, seen from above
        if not (melted and 10 <= y <= 15):
            t.put(RR_X0, y, STEEL[1] if y % 4 else STEEL[3])
        t.put(RR_X1, y, STEEL[3] if y % 4 else STEEL[5])
    if melted:
        soot(t, 15.5, 13.0, 15.0, 307, 0.12)
        soot(t, 8.0, 25.0, 6.0, 308, 0.3)
        soot(t, 24.0, 6.0, 5.0, 309, 0.3)
        crack(t, ((3, 5), (5, 7), (4, 9), (6, 11)))
        crack(t, ((27, 16), (25, 18), (26, 21), (24, 23), (25, 26), (23, 30)), wide=True)
        crack(t, ((6, 20), (8, 22), (7, 25), (9, 27), (8, 30)), wide=True)
        crack(t, ((20, 4), (21, 6), (23, 7)))
        crack(t, ((18, 23), (19, 25), (18, 27)))
    t.outline()
    if mode == 'on':
        for dx, dy in ((1, 0), (-1, 0), (0, -1)):
            t.tint(lx + dx, ly + dy, LAMP_ON, 0.3)
    if melted:
        for sx, sy, h, seed in ((9, 14, 8, 310), (22, 15, 10, 311), (16, 10, 6, 312)):       # steam off the pool
            for dy in range(h):
                drift = (dy * dy) // 16
                for dx in (-1, 0, 1):
                    n = noise(sx + dx, dy, seed)
                    if dx and (n < 110 or dy < 2 or dy > h - 2):
                        continue
                    t.veil(sx + dx + drift, sy - dy, STEAM, max(30, 150 - dy * 12 - abs(dx) * 40 + n // 10))
        smoke(t, 14, 6, 6, 313)
    return t.im


def research_entombed():
    """The pool poured full and capped: a low round stepped cap on the old square surround."""
    t = Tile()
    x0, x1, top, front, bot = 1, 30, 12, 23, 30
    concrete(t, x0, top, x1, front - 1, 1, 321)
    for x in range(x0, x1 + 1):
        t.tint(x, top, CONC[0], 0.55)
    concrete(t, x0, front, x1, bot, 3, 324, lifts=4)
    for x in range(x0, x1 + 1):
        t.put(x, front, CONC[0] if x < 23 else CONC[1])
    for y in range(top, bot + 1):
        t.tint(x1, y, CONC[6], 0.35)
        t.tint(x1 - 1, y, CONC[6], 0.15)

    for cy, rx, ry, thick, seed in ((13.0, 12.0, 5.0, 4, 322), (9.5, 7.0, 2.8, 3, 323)):         # the cap's two steps
        def wall(nx, w, x, seed=seed, thick=thick):
            col = step(CONC, 2 if nx < -0.7 else 3 if nx < 0.45 else 4 if nx < 0.8 else 5)
            if w < 1:
                col = mix(col, CONC[0], 0.5)         # the arris
            n = noise(x, int(w), seed)
            return mix(col, CONC[6], 0.16) if n < 40 else mix(col, CONC[0], 0.2) if n > 224 else col

        def face(fx, fy, r, seed=seed):
            col = CONC[0] if r > 0.82 and fy < 0.3 else CONC[1]
            return mix(col, CONC[6], 0.12) if noise(int(fx * 24), int(fy * 24), seed) < 36 else col

        drum(t, 15.5, rx, cy, cy + thick, ry, wall)
        for x in range(int(15.5 - rx), int(15.5 + rx) + 1):      # its shadow on the face it stands on
            e = ry * math.sqrt(max(0.0, 1 - ((x + 0.5 - 15.5) / rx) ** 2))
            t.tint(x, int(cy + thick + e), CONC[6], 0.35)
        disc(t, 15.5, cy, rx, ry, face)
    for x, y, col in ((15, 8, STEEL[0]), (16, 8, STEEL[2]), (14, 9, STEEL[1]), (15, 9, STEEL[2]), (16, 9, STEEL[3]),
                      (17, 9, STEEL[5]), (15, 10, STEEL[3]), (16, 10, STEEL[5])):
        t.put(x, y, col)                             # the steel plug over the old core
    for x in range(7, 30, 6):                        # shutter joints in the old surround
        if not 12 <= x <= 19:
            for y in range(24, 31):
                t.tint(x, y, CONC[6], 0.22)
    for x, y0, y1 in ((4, 24, 29), (22, 24, 28), (27, 24, 30), (9, 17, 20), (23, 16, 20)):
        for y in range(y0, y1):                      # rain streaks
            t.tint(x, y, CONC[6], 0.2)
    trefoil(t, 12, 23)
    t.outline()
    return t.im


# ----------------------------------------------------------- research items --

def triga_element(spent=False):
    t = Tile()
    ramp = SPENT if spent else STEEL
    x0, x1, y0 = 9, 22, 15                           # the clad: one slim rod, three pixels through
    for y in range(y0, y0 + 3):
        s = (0, 2, 4)[y - y0]
        for x in range(x0, x1 + 1):
            k = s
            if x in (x0 + 2, x1 - 2):
                k = s + 2                            # the welds where the graphite end plugs sit
            elif x in (x0 + 3, x1 - 1):
                k = max(0, s - 1)
            col = step(ramp, k)
            t.put(x, y, stain(col, x, y, 331) if spent else col)
    for y in range(y0, y0 + 3):                      # end fittings: a spacer collar at each end
        t.put(x0 - 1, y, step(ramp, (2, 3, 5)[y - y0]))
        t.put(x1 + 1, y, step(ramp, (1, 3, 5)[y - y0]))
    t.put(x0 - 2, y0 + 1, step(ramp, 2))             # the bottom pin
    t.put(x0 - 3, y0 + 1, step(ramp, 4))
    t.put(x1 + 2, y0 + 1, step(ramp, 1))             # the neck and the grapple knob on top
    t.put(x1 + 3, y0 + 1, step(ramp, 3))
    for y in range(y0, y0 + 3):
        t.put(x1 + 4, y, step(ramp, (0, 2, 4)[y - y0]))
    edge = t.outline()
    if spent:
        decay_halo(t, edge)
    return t.im


def irradiation_capsule():
    t = Tile()
    x0, x1, y0, y1 = 13, 18, 13, 24
    w = x1 - x0 + 1
    for y in range(y0, y1 + 1):                      # the body: a rounded aluminium cylinder
        for x in range(x0, x1 + 1):
            if y == y1 and x in (x0, x1):
                continue
            s = (2, 0, 1, 2, 3, 5)[x - x0]
            if y == y1:
                s += 1
            if y == y0 + 7:
                s += 2                               # the engraved line under the sample number
            t.put(x, y, step(ALU, s))
    for x, y in ((14, 16), (15, 17), (16, 16), (16, 18)):
        t.put(x, y, ALU[5])                          # a stamped mark
    for y in range(y0 - 3, y0):                      # the screw cap: wider, knurled
        for x in range(x0 - 1, x1 + 2):
            s = (3, 1, 4, 2, 5, 3, 6, 5)[x - x0 + 1]
            if y == y0 - 3:
                s = max(0, s - 2)
            t.put(x, y, step(ALU, s))
    for x in range(x0, x1 + 1):                      # the seam under the cap
        t.put(x, y0, ALU[5] if x > x0 else ALU[4])
    for x, y, s in ((15, 9, 3), (16, 9, 5), (14, 8, 1), (17, 8, 4), (14, 7, 1), (17, 7, 4), (14, 6, 0), (17, 6, 3),
                    (15, 5, 0), (16, 5, 2)):
        t.put(x, y, step(STEEL, s))                  # the hook eye
    t.outline()
    for x, y in ((15, 6), (16, 6), (15, 7), (16, 7), (15, 8), (16, 8)):
        t.clear(x, y)                                # open: the hook goes through it
    return t.im


def isotope_heat_source():
    t = Tile()
    cx, rx, top, bot, ry = 16.0, 6.0, 11.5, 24.0, 2.2
    seams = []

    def wall(nx, w, x):
        s = round_shade(nx) + 1
        rib = int(w) % 3
        if rib == 0:
            return step(LEAD, max(0, s - 2))         # the crest of each cooling rib
        if rib == 1:
            return step(LEAD, s)
        col = step(LEAD, min(6, s + 3))              # the seam between two ribs, warm from inside
        heat = max(0.0, 1.0 - abs(nx + 0.1) * 1.25)
        return mix(col, GLOW, 0.78 * heat) if heat > 0 else col

    drum(t, cx, rx, top, bot, ry, wall)
    disc(t, cx, top, rx, ry, lambda fx, fy, r: (
        step(LEAD, 0 if fx + fy < -0.3 else 3 if fx + fy > 0.6 else 1) if r > 0.7
        else step(LEAD, 2 if fx + fy < 0.1 else 3)))
    for x, y, col in ((15, 10, LEAD[0]), (16, 10, LEAD[4]), (15, 11, LEAD[2]), (16, 11, LEAD[5])):
        t.put(x, y, col)                             # the lifting stud on the lid
    for x, y, c in ((15, 16, 'Y'), (16, 16, 'Y'), (17, 16, 'Y'), (15, 17, 'Y'), (16, 17, 'K'), (17, 17, 'Y'),
                    (15, 18, 'Y'), (16, 18, 'Y'), (17, 18, 'Y')):
        t.put(x, y, SIGN_Y if c == 'Y' else SIGN_K)  # the trefoil dot
    edge = t.outline()
    for x, y in edge:                                # the warmth just shows on the outline at the seams
        if 13 <= y <= 26 and any(t.get(x + d, y) not in (None, OUTLINE) and t.get(x + d, y)[0] > t.get(x + d, y)[2] + 40
                                 for d in (-1, 1)):
            t.put(x, y, mix(OUTLINE, FIRE[3], 0.5))
    return t.im


# ---------------------------------------------------------- compact reactor --

# naval grey paint, light to dark
NAVY = [(178, 184, 188), (154, 160, 165), (132, 138, 144), (110, 116, 122), (89, 94, 100), (66, 70, 76),
        (47, 50, 55)]
CR_X0, CR_X1 = 7, 25                                 # the shield cylinder, lying along the skid
CR_Y0, CR_Y1 = 10, 23
CR_LAMP = (3, 15)
CR_HATCH = (16.0, 8.0, 5.5, 2.3)                     # the hatch plate: cx, cy, rx, ry
CR_LEGS = ((11, RED), (18, BLUE))                    # top row of the hot and the cold leg, and their bands


def hazard(x, y):
    """Yellow-black warning stripes leaning right."""
    return YELLOW[1] if (x + y) % 6 < 3 else SIGN_K


def cr_skid(t):
    """The skid: a striped steel beam on two runners, a lifting eye in the plate at each end."""
    for x in range(1, 31):
        t.put(x, 25, STEEL[1] if x < 22 else STEEL[2])
        for y in range(26, 29):
            t.put(x, y, hazard(x, y))
        t.put(x, 29, IRON[6])
    for x0 in (1, 27):                               # end plates with the lifting eyes
        for y in range(23, 29):
            for x in range(x0, x0 + 4):
                s = 1 + (x == x0 + 3) + (y == 28) * 2 - (y == 23)
                t.put(x, y, step(STEEL, s))
        t.put(x0, 23, STEEL[2])
        t.put(x0 + 3, 23, STEEL[3])
        t.put(x0 + 1, 25, HOLE)
        t.put(x0 + 2, 25, HOLE)
        t.put(x0 + 1, 26, HOLE)
        t.put(x0 + 2, 26, (44, 46, 52))
    for x0 in (4, 24):                               # the runners' feet
        for x in range(x0, x0 + 4):
            t.put(x, 30, IRON[7] if x > x0 else IRON[5])


def compact_reactor(mode='idle', frame=0):
    t = Tile()
    melted = mode == 'melted'
    cr_skid(t)
    for x in range(9, 13):                           # two cradles carry the cylinder
        t.put(x, 24, IRON[3] if x < 11 else IRON[6])
        t.put(x + 11, 24, IRON[3] if x < 11 else IRON[6])
    h = CR_Y1 - CR_Y0 + 1
    for y in range(CR_Y0 - 1, CR_Y1 + 2):
        s = roll((y - CR_Y0 + 0.5) / h)
        for x in range(CR_X0 - 1, CR_X1 + 2):
            cap = x in (CR_X0, CR_X0 + 1, CR_X1 - 1, CR_X1)
            head = x in (CR_X0 - 1, CR_X1 + 1)
            if head and not (CR_Y0 + 3 <= y <= CR_Y1 - 3):
                continue                             # the dished heads
            if not cap and not (CR_Y0 <= y <= CR_Y1):
                continue                             # only the heavy end caps stand proud
            k = s
            if head:
                k = s + 2
            elif x in (CR_X0, CR_X1 - 1):
                k = max(0, s - 1)
            elif x in (CR_X0 + 1, CR_X1):
                k = s + 1
            elif x in (CR_X0 + 5, CR_X1 - 6):
                k = max(0, s - 1)                    # shield rings shrunk on round the barrel
            elif x in (CR_X0 + 6, CR_X1 - 5):
                k = s + 2
            else:
                k = s + 1                            # the barrel itself: dull, heavy plate
            t.put(x, y, step(LEAD if not (cap or head) else STEEL, min(6, k)))
    for x in (CR_X0, CR_X1 - 1):                     # bolts round the end caps
        for y in (CR_Y0 + 2, CR_Y0 + 6, CR_Y0 + 10):
            t.put(x, y, STEEL[5])
    trefoil(t, 13, 14)
    # the hot and the cold leg: two flanged pipe stubs out of the right head
    for i, (y0, band) in enumerate(CR_LEGS):
        burst = melted and i == 0
        for x in range(CR_X1 + 2, 30 if not burst else 28):
            for j, s in enumerate((1, 0, 2, 4)):
                t.put(x, y0 + j, step(TANK, s))
        for j, s in enumerate((0, 0, 1, 2)):
            t.put(CR_X1 + 2, y0 + j, step(band, s))  # a painted band says which is which
        if burst:
            t.put(28, y0 + 1, FIRE[1])
            t.put(28, y0 + 2, FIRE[2])
            t.put(28, y0 + 3, HOLE)
            continue
        for j, s in enumerate((1, 0, 1, 2, 3, 5)):
            t.put(30, y0 - 1 + j, step(STEEL, s))
        for j, s in enumerate((0, 0, 1, 3)):
            t.put(29, y0 + j, step(STEEL, s + 1))
    # the control box on its post at the left end
    for y in range(22, 25):
        t.put(3, y, IRON[2] if y < 24 else IRON[5])
    for y in range(13, 22):
        for x in range(1, 6):
            s = 2 - (y == 13) * 2 + (y == 21) * 2 + (x == 5) - (x == 1 and 13 < y < 21)
            t.put(x, y, step(PLATE, s))
    lamp = LAMP_OFF
    if mode == 'on':
        lamp = (LAMP_ON, mix(LAMP_ON, (255, 255, 255), 0.35), mix(LAMP_ON, LAMP_OFF, 0.65))[frame]
    t.put(CR_LAMP[0], CR_LAMP[1], lamp)
    t.put(2, 17, WHITE[0])                           # a dial
    t.put(3, 17, WHITE[1])
    t.put(2, 18, WHITE[1])
    t.put(3, 18, SIGN_K)
    t.put(4, 19, BRASS[1])                           # the key switch
    t.put(2, 20, RED[1])
    t.put(6, 17, RUBBER[1])                          # its cable into the head
    # the hatch plate bolted down over the sealed core
    cx, cy, rx, ry = CR_HATCH
    if melted:
        disc(t, cx, cy + 1.0, rx - 0.5, ry - 0.3, lambda fx, fy, r: (
            step(STEEL, 5) if r > 0.8 else FIRE[0] if r < 0.35 else FIRE[1] if r < 0.62 else FIRE[2]))
        lid_disc(t, cx + 6.0, cy - 2.5, rx - 0.5, ry - 0.3, 2, bolts=False)   # the plate thrown aside
        for x in range(19, 27):
            t.tint(x, 5, SOOT, 0.35)
    else:
        lid_disc(t, cx, cy, rx, ry, 3)
        t.put(15, 7, STEEL[0])                       # the lifting stud in the middle
        t.put(16, 7, STEEL[3])
        t.put(15, 8, STEEL[2])
        t.put(16, 8, STEEL[5])
    if melted:
        soot(t, 16.0, 13.0, 11.0, 281, 0.42)
        soot(t, 3.0, 17.0, 5.0, 282, 0.3)
        crack(t, ((10, 10), (11, 13), (9, 16), (11, 19), (10, 23)), wide=True)
        crack(t, ((22, 11), (21, 14), (23, 17), (22, 21)))
        crack(t, ((13, 21), (15, 22), (17, 24)))
        for x, y, run in ((13, 10, 8), (17, 11, 13), (19, 10, 5), (10, 17, 6), (22, 15, 9)):
            ooze(t, x, y, run, stop=29)
        slag_pool(t, 8, 23, 30, 283, deep=range(14, 20))
        glow(t, 16.0, 9.0, 8.0, 0.4)
        glow(t, 16.0, 29.0, 6.0, 0.3)
    t.outline()
    if mode == 'on':
        if frame < 2:
            lamp_shine(t, CR_LAMP[0], CR_LAMP[1])
        shimmer(t, range(10, 23), (1, 2, 3, 4), frame, 284)
    if melted:
        smoke(t, 15, 6, 7, 285)
        smoke(t, 18, 7, 5, 286)
    return t.im


def compact_entombed():
    """The module cast solid in its own skid: a long low block with raked ends and lifting hoops."""
    t = Tile()
    cr_skid(t)
    x0, x1, top, front, bot = 4, 27, 9, 13, 24
    for x in range(x0, x1 + 1):
        rake = max(0, 4 - (x - x0), 4 - (x1 - x))    # the ends rake back to the top
        for y in range(top + rake, front):
            s = 1
            if rake and x - x0 < 5:
                s = 0
            elif rake:
                s = 3
            conc_px(t, x, y, s, 291)
        if not rake:
            t.tint(x, top, CONC[0], 0.55)
        for y in range(max(front, top + rake), bot + 1):
            s = 3 - (x == x0) + (x >= x1 - 1)
            conc_px(t, x, y, s, 292)
            if (y - front) % 4 == 3:
                t.tint(x, y, CONC[6], 0.18)          # lift lines of the pour
        t.put(x, front, CONC[0] if x < 21 else CONC[1])
    for x in (10, 16, 22):                           # shutter joints
        for y in range(front + 1, bot + 1):
            t.tint(x, y, CONC[6], 0.22)
    for x, y0, y1 in ((7, 14, 20), (12, 14, 17), (25, 14, 22), (19, 20, 24)):
        for y in range(y0, y1):                      # rain streaks
            t.tint(x, y, CONC[6], 0.2)
    for x in range(x0, x1 + 1):                      # the block's shade on the skid
        t.tint(x, 25, IRON[7], 0.35)
    for hx in (8, 20):                               # cast-in lifting hoops on the top
        for dx, s in ((0, 1), (1, 0), (2, 1), (3, 4)):
            t.put(hx + dx, 6, step(STEEL, s))
        t.put(hx, 7, STEEL[1])
        t.put(hx + 3, 7, STEEL[4])
        t.put(hx, 8, STEEL[2])
        t.put(hx + 3, 8, STEEL[5])
    trefoil(t, 12, 15)
    for x in range(12, 20):
        t.tint(x, 22, CONC[6], 0.3)
    t.outline()
    return t.im


# ------------------------------------------------------------ naval reactor --

NV_LAMP = (16, 23)                                   # the lamp on the turbine casing
NV_SHAFT = (26, 31, 16, 20)                          # the shaft stub runs off the right edge


def navy_px(t, x, y, s, seed):
    col = step(NAVY, s)
    n = noise(x, y, seed)
    if n < 26:
        col = mix(col, NAVY[6], 0.12)
    elif n > 236:
        col = mix(col, NAVY[0], 0.2)
    t.put(x, y, col)


def naval_reactor(on=False, frame=0):
    t = Tile()
    # the bedplate under the machinery
    for x in range(12, 31):
        t.put(x, 26, NAVY[3] if x < 24 else NAVY[4])
        t.put(x, 27, NAVY[5])
        t.put(x, 28, NAVY[5] if (x % 4) else IRON[7])    # holding-down bolts
        t.put(x, 29, NAVY[6])
    # the reactor compartment: a steel bulkhead box
    for y in range(3, 7):
        for x in range(1, 12):
            navy_px(t, x, y, 0 if y == 3 else 1, 301)
    for x in (4, 8):                                 # welded seams across the top
        for y in range(4, 7):
            t.tint(x, y, NAVY[4], 0.4)
    for y in range(7, 30):
        for x in range(1, 12):
            s = 3 - (x == 1) + (x >= 11) + (y >= 28)
            if y == 7:
                s = 0                                # the top arris
            navy_px(t, x, y, s, 302)
    for y in range(9, 28, 3):                        # rivets down both edges
        t.put(2, y, NAVY[5])
        t.put(10, y, NAVY[5])
    for x in range(1, 12):
        t.tint(x, 28, GREEN[4], 0.6)                 # the green band round the foot
        t.tint(x, 29, GREEN[5], 0.7)
    trefoil(t, 3, 9)
    # the round shielded hatch: a dished door in a dark seat, a brass handwheel, a hinge and a dog
    disc(t, 6.5, 21.5, 4.5, 4.5, lambda fx, fy, r: (
        (NAVY[5] if fx + fy < 0 else NAVY[6]) if r > 0.8
        else step(NAVY, 0 if fx + fy < -0.5 else 1 if fx + fy < 0.25 else 3)))
    for x, y, col in ((6, 21, BRASS[0]), (7, 21, BRASS[1]), (6, 22, BRASS[1]), (7, 22, BRASS[2]),
                      (5, 20, NAVY[4]), (8, 23, NAVY[5]), (8, 20, NAVY[3]), (5, 23, NAVY[4])):
        t.put(x, y, col)
    for y in (21, 22):
        t.put(1, y, IRON[5])                         # the hinge
        t.put(11, y, IRON[6])                        # the dog
    # the steam main: a lagged pipe from the compartment to the turbine's steam chest
    for x in range(12, 16):
        t.put(x, 10, WHITE[0])
        t.put(x, 11, WHITE[2])
    t.put(13, 10, NAVY[3])
    t.put(13, 11, NAVY[5])                           # a lagging band
    for x in range(14, 19):                          # the steam chest on the casing
        t.put(x, 11, GREEN[0] if x < 17 else GREEN[2])
        t.put(x, 12, GREEN[1] if x < 17 else GREEN[3])
    for x in range(15, 18):
        t.put(x, 10, GREEN[0] if x < 17 else GREEN[2])
    t.put(16, 9, BRASS[0])                           # the throttle valve wheel
    t.put(17, 9, BRASS[1])
    t.put(15, 9, BRASS[1])
    t.put(16, 8, BRASS[1])
    # the turbine casing: a horizontal green drum, flanged at the joint and both ends
    y0, y1 = 13, 25
    for y in range(y0, y1 + 1):
        s = roll((y - y0 + 0.5) / (y1 - y0 + 1.0))
        for x in range(12, 21):
            if x in (12, 20):
                if not (y0 + 2 <= y <= y1 - 1):
                    continue
                col = step(NAVY, min(6, s + 1 + (x == 20)))      # end flanges, in grey
            else:
                if x in (13, 19) and y == y0:
                    continue
                k = min(5, s)
                if y == 19:
                    k = 0                            # the horizontal joint flange
                elif y == 20:
                    k = 5
                col = step(GREEN, k)
            t.put(x, y, col)
    for x in (14, 16, 18):
        t.put(x, 19, GREEN[4])                       # the joint's bolts
    for y in range(22, 25):                          # the lamp plate on the casing
        for x in range(15, 18):
            t.put(x, y, step(PLATE, 1 + (y == 24) * 2 + (x == 17)))
    lamp = LAMP_OFF
    if on:
        lamp = mix(LAMP_ON, (255, 255, 255), 0.3) if frame == 1 else LAMP_ON
    t.put(NV_LAMP[0], NV_LAMP[1], lamp)
    # the reduction gear box
    for y in range(11, 26):
        for x in range(21, 26):
            if y < 13:
                s = 0 if y == 11 else 1
            else:
                s = 3 - (x == 21) + (x == 25) * 2 + (y == 25)
                if y == 13:
                    s = 0
            navy_px(t, x, y, s, 303)
    for y in range(15, 21):                          # its green inspection cover
        for x in range(22, 25):
            t.put(x, y, step(GREEN, 1 + (y > 15) + (x == 24) + (y == 20)))
    t.put(22, 15, GREEN[0])
    t.put(23, 17, BRASS[1])                          # the oil sight
    t.put(22, 23, NAVY[5])
    t.put(24, 23, NAVY[5])
    # the propeller shaft stub, its coupling flange and the plummer block under it
    x0, x1, sy0, sy1 = NV_SHAFT
    for y in range(sy1 + 1, 26):
        for x in range(28, 31):
            t.put(x, y, step(GREEN, 0 + (x == 30) * 2 + (y == 25) + (y > sy1 + 1)))
    for y in range(sy0, sy1 + 1):
        s = roll((y - sy0 + 0.5) / (sy1 - sy0 + 1.0))
        for x in range(x0, x1 + 1):
            k = s
            if on and x > x0:
                band = (x + (y - sy0) + frame) % 3   # bands sliding along as it turns
                k = max(0, s - 2) if band == 0 else s + 2 if band == 1 else s
            t.put(x, y, step(STEEL, min(6, k)))
    for y in range(sy0 - 1, sy1 + 2):                # the coupling flange
        t.put(x0, y, step(STEEL, min(6, roll((y - sy0 + 1.5) / (sy1 - sy0 + 3.0)) + 2)))
    if not on:
        for x in range(x0 + 2, x1 + 1):
            t.put(x, sy0 + 2, STEEL[4])              # the keyway
    t.outline()
    if on:
        lamp_shine(t, NV_LAMP[0], NV_LAMP[1])
        shimmer(t, range(13, 26), (4, 5, 6, 7), frame, 304)
    return t.im


# -------------------------------------------------------------- sealed core --

def sealed_core(spent=False):
    t = Tile()
    steel = SPENT if spent else STEEL
    cx = 16.0

    def cap(nx, w, x):
        col = step(steel, min(6, round_shade(nx) + (w >= 2)))
        return stain(col, x, int(w) + 40, 311) if spent else col

    def wall(nx, w, x):
        s = round_shade(nx) + 1
        if 3 <= w < 7:                               # the trefoil band
            col = step(YELLOW, min(4, (s * 2 + 1) // 3 + (1 if spent else 0)))
            if spent:
                col = mix(col, SPENT[4], 0.45)
            return col
        if 2 <= w < 3 or 7 <= w < 8:
            s += 2
        col = step(steel, min(6, s))
        return stain(col, x, int(w), 312) if spent else col

    drum(t, cx, 6.5, 21.0, 24.0, 2.2, cap)           # the heavy bottom cap
    drum(t, cx, 5.5, 12.0, 21.6, 2.0, wall)
    drum(t, cx, 6.5, 10.0, 13.0, 2.2, cap)           # and the top one
    disc(t, cx, 10.0, 6.5, 2.2, lambda fx, fy, r: (
        step(steel, 0 if fx + fy < -0.3 else 3 if fx + fy > 0.6 else 1) if r > 0.7
        else step(steel, 2 if fx + fy < 0.1 else 3)))
    for x, y in ((11, 10), (20, 10), (13, 11), (18, 11), (13, 8), (18, 8)):
        t.put(x, y, steel[5])                        # cap bolts
    for x, y in ((14, 17), (16, 17), (15, 18), (14, 19), (15, 19), (16, 19)):
        t.put(x, y + 0, SIGN_K)                      # the trefoil stencilled on the band
    t.put(15, 17, t.get(15, 16) or SIGN_Y)
    for x, y, s in ((14, 5, 1), (15, 5, 0), (16, 5, 0), (17, 5, 2), (14, 6, 1), (17, 6, 4), (14, 7, 1), (17, 7, 4),
                    (14, 8, 2), (17, 8, 5), (14, 9, 2), (17, 9, 5)):
        t.put(x, y, step(steel, s))                  # the lifting lug: a bail welded to the cap
    edge = t.outline()
    if spent:
        decay_halo(t, edge)
    return t.im


# ------------------------------------------------------------------- sheet --

def all_states():
    """[(name, frames, delay)]"""
    return [
        ('graphite_pile', [graphite_pile()], 0),
        ('graphite_pile_on', [graphite_pile('on', f) for f in range(FRAMES)], DELAY),
        ('graphite_pile_melted', [graphite_pile('melted')], 0),
        ('graphite_pile_entombed', [entombed_pile()], 0),
        ('uranium_mill', [uranium_mill()], 0),
        ('fuel_bench', [fuel_bench()], 0),
        ('fuel_pool', [fuel_pool()], 0),
        ('fuel_pool_full', [fuel_pool(True)], 0),
        ('dry_cask', [dry_cask()], 0),
        ('dry_cask_open', [dry_cask(True)], 0),
        ('debris', [debris()], 0),
        ('fuel_slug', [fuel_slug()], 0),
        ('fuel_slug_spent', [fuel_slug(True)], 0),
        ('yellowcake', [yellowcake()], 0),
        ('waste', [waste()], 0),
        ('magnox_reactor', [magnox_reactor()], 0),
        ('magnox_reactor_on', [magnox_reactor('on', f) for f in range(FRAMES)], DELAY),
        ('magnox_reactor_melted', [magnox_reactor('melted')], 0),
        ('magnox_reactor_entombed', [magnox_entombed()], 0),
        ('candu_reactor', [candu_reactor()], 0),
        ('candu_reactor_on', [candu_reactor('on', f) for f in range(FRAMES)], DELAY),
        ('candu_reactor_melted', [candu_reactor('melted')], 0),
        ('candu_reactor_entombed', [candu_entombed()], 0),
        ('heavy_water_plant', [heavy_water_plant()], 0),
        ('heavy_water_plant_on', [heavy_water_plant(True, f) for f in range(FRAMES)], PLANT_DELAY),
        ('magnox_element', [magnox_element()], 0),
        ('magnox_element_spent', [magnox_element(True)], 0),
        ('candu_bundle', [candu_bundle()], 0),
        ('candu_bundle_spent', [candu_bundle(True)], 0),
        ('heavy_water', [heavy_water()], 0),
        ('lwr_reactor', [lwr_reactor()], 0),
        ('lwr_reactor_on', [lwr_reactor('on', f) for f in range(FRAMES)], DELAY),
        ('lwr_reactor_melted', [lwr_reactor('melted')], 0),
        ('lwr_reactor_entombed', [lwr_entombed()], 0),
        ('steam_generator', [steam_generator()], 0),
        ('steam_generator_on', [steam_generator(True, f) for f in range(FRAMES)], DELAY),
        ('conversion_plant', [conversion_plant()], 0),
        ('conversion_plant_on', [conversion_plant(True, f) for f in range(FRAMES)], PLANT_DELAY),
        ('centrifuge_cascade', [centrifuge_cascade()], 0),
        ('centrifuge_cascade_on', [centrifuge_cascade(True, f) for f in range(FRAMES)], SPIN_DELAY),
        ('uf6_cylinder', [uf6_cylinder()], 0),
        ('enriched_uranium', [enriched_uranium()], 0),
        ('lwr_assembly', [lwr_assembly()], 0),
        ('lwr_assembly_spent', [lwr_assembly(True)], 0),
        ('research_reactor', [research_reactor()], 0),
        ('research_reactor_on', [research_reactor('on', f) for f in range(FRAMES)], DELAY),
        ('research_reactor_melted', [research_reactor('melted')], 0),
        ('research_reactor_entombed', [research_entombed()], 0),
        ('triga_element', [triga_element()], 0),
        ('triga_element_spent', [triga_element(True)], 0),
        ('irradiation_capsule', [irradiation_capsule()], 0),
        ('isotope_heat_source', [isotope_heat_source()], 0),
        ('compact_reactor', [compact_reactor()], 0),
        ('compact_reactor_on', [compact_reactor('on', f) for f in range(FRAMES)], DELAY),
        ('compact_reactor_melted', [compact_reactor('melted')], 0),
        ('compact_reactor_entombed', [compact_entombed()], 0),
        ('naval_reactor', [naval_reactor()], 0),
        ('naval_reactor_on', [naval_reactor(True, f) for f in range(FRAMES)], SPIN_DELAY),
        ('sealed_core', [sealed_core()], 0),
        ('sealed_core_spent', [sealed_core(True)], 0),
    ]


def build(states):
    icons = [im for _, frames, _ in states for im in frames]
    cols = int(len(icons) ** 0.5 + 0.999)
    rows = (len(icons) + cols - 1) // cols
    sheet = Image.new('RGBA', (cols * SIZE, rows * SIZE))
    for i, im in enumerate(icons):
        sheet.paste(im, ((i % cols) * SIZE, (i // cols) * SIZE))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = %d\n\theight = %d\n' % (SIZE, SIZE)
    for name, frames, delay in states:
        text += 'state = "%s"\n\tdirs = 1\n\tframes = %d\n' % (name, len(frames))
        if len(frames) > 1:
            text += '\tdelay = %s\n' % ','.join(['%g' % delay] * len(frames))
    text += '# END DMI\n'
    return sheet, text


def encode(sheet, text):
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    buf = io.BytesIO()
    sheet.save(buf, format='PNG', pnginfo=meta, optimize=True)
    return buf.getvalue()


def write_dmi(path, sheet, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(encode(sheet, text))


def same(path, sheet, text):
    """Same metadata and pixels (the bytes can differ between Pillow/zlib builds)."""
    if not path.exists():
        return False
    old = Image.open(path)
    return old.info.get('Description') == text and old.size == sheet.size \
        and old.convert('RGBA').tobytes() == sheet.tobytes()


# ----------------------------------------------------------------- preview --

def preview(path, states, scale=4):
    floor = (104, 100, 92, 255)                      # a plain worn-floor backdrop
    pad, label_w, head = 8, 200, 18
    cell = SIZE * scale + pad
    most = max(len(frames) for _, frames, _ in states)
    width = label_w + most * cell + pad + SIZE + pad * 2
    out = Image.new('RGBA', (width, head + len(states) * cell + pad), (38, 40, 46, 255))
    draw = ImageDraw.Draw(out)
    draw.text((label_w + 4, 4), '4x, one cell per frame', fill=(220, 220, 220))
    draw.text((label_w + most * cell + 2, 4), '1x', fill=(220, 220, 220))
    y = head
    for name, frames, delay in states:
        label = name if len(frames) == 1 else '%s\n%d frames, delay %g' % (name, len(frames), delay)
        draw.text((6, y + cell // 2 - 12), label, fill=(235, 235, 235))
        for i, im in enumerate(frames):
            tile = Image.new('RGBA', (SIZE, SIZE), floor)
            tile.alpha_composite(im)
            out.paste(tile.resize((SIZE * scale,) * 2, Image.NEAREST), (label_w + i * cell, y))
        tile = Image.new('RGBA', (SIZE, SIZE), floor)
        tile.alpha_composite(frames[0])
        out.paste(tile, (label_w + most * cell + pad, y + (cell - SIZE) // 2))
        y += cell
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    out.convert('RGB').save(path)


def arg(argv, flag, default):
    return argv[argv.index(flag) + 1] if flag in argv else default


def main(argv):
    out = Path(arg(argv, '--out', DEFAULT_OUT))
    states = all_states()
    sheet, text = build(states)
    if '--check' in argv:
        if not same(out, sheet, text):
            print('%s does not match this script' % out)
            sys.exit(1)
        exact = out.read_bytes() == encode(sheet, text)
        print('%s matches%s' % (out, ' byte for byte' if exact else ' (pixels and metadata)'))
    else:
        write_dmi(out, sheet, text)
        print('wrote %s (%dx%d)' % (out, sheet.width, sheet.height))
    if '--preview' in argv:
        only = arg(argv, '--preview-states', None)   # a comma-separated list of name prefixes
        if only:
            states = [st for st in states if st[0].startswith(tuple(only.split(',')))]
        preview(arg(argv, '--preview', None), states)
        print('wrote preview %s' % arg(argv, '--preview', None))


if __name__ == '__main__':
    main(sys.argv[1:])
