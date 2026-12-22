"""Smooth noise for lands: gradient noise read through a bent grid.

Only the four float operations are used on constants written out in full, so
a seed gives the same field on every machine. Standard library only.
"""
M64 = (1 << 64) - 1
# Sixteen headings a sixteenth of a turn apart, east first, anticlockwise.
HEADINGS = [(1.0, 0.0), (0.924, 0.383), (0.707, 0.707), (0.383, 0.924), (0.0, 1.0), (-0.383, 0.924), (-0.707, 0.707),
            (-0.924, 0.383), (-1.0, 0.0), (-0.924, -0.383), (-0.707, -0.707), (-0.383, -0.924), (0.0, -1.0),
            (0.383, -0.924), (0.707, -0.707), (0.924, -0.383)]


def mix(salt, i):
    """A well-mixed 64-bit value for cell i (splitmix64 finalizer)."""
    z = (salt + i * 0x9E3779B97F4A7C15) & M64
    z = ((z ^ (z >> 30)) * 0xBF58476D1CE4E5B9) & M64
    z = ((z ^ (z >> 27)) * 0x94D049BB133111EB) & M64
    return z ^ (z >> 31)


class Fields:
    """Noise fields over a w x h map, as flat rows from the south up.
    draw(stage, x, y) is the seed's stable 64-bit draw."""

    def __init__(self, w, h, draw):
        self.w, self.h, self.draw = w, h, draw
        self._bends = {}

    def noise(self, stage, scale, gw=None, gh=None):
        """Gradient noise, one value about -0.7..0.7 a cell of a gw x gh grid."""
        gw, gh = gw or self.w, gh or self.h
        scale = max(2, scale)
        lw, lh = gw // scale + 2, gh // scale + 2
        grad = [[HEADINGS[self.draw(stage, gx, gy) % 16] for gx in range(lw)] for gy in range(lh)]
        ease = [(t := (k + 0.5) / scale) * t * t * (t * (t * 6 - 15) + 10) for k in range(scale)]
        cols = [(x // scale, (x % scale + 0.5) / scale, ease[x % scale]) for x in range(gw)]

        def rows(g):
            # A lattice row as its value at its own height and its slope up from there.
            line = grad[g]
            base = [(a := line[c][0] * fx) + (line[c + 1][0] * (fx - 1) - a) * e for c, fx, e in cols]
            rise = [(a := line[c][1]) + (line[c + 1][1] - a) * e for c, fx, e in cols]
            return base, rise

        out = []
        low = rows(0)
        for g in range(lh - 1):
            high = rows(g + 1)
            for k in range(scale):
                if len(out) >= gw * gh:
                    break
                fy, e = (k + 0.5) / scale, ease[k]
                out.extend([(p := a + b * fy) + (c + d * (fy - 1) - p) * e
                            for a, b, c, d in zip(low[0], low[1], high[0], high[1])])
            low = high
        return out

    def layered(self, stage, scale, gw=None, gh=None):
        """Three octaves of noise, about -1..1."""
        a, b, c = (self.noise(stage + "-" + k, max(3, scale // d), gw, gh) for k, d in (("a", 1), ("b", 2), ("c", 4)))
        return [p + q * 0.5 + r * 0.25 for p, q, r in zip(a, b, c)]

    def warped(self, stage, scale, reach=None):
        """Layered noise read through a bent grid, so nothing lines up with the map's axes."""
        w = self.w
        reach = max(3, scale // 2 if reach is None else reach)
        gw = w + 2 * reach
        source = self.layered(stage, scale, gw, self.h + 2 * reach)
        # Fields of about the same grain share one bent grid.
        grain = 9 if scale < 14 else 24 if scale < 40 else 70
        if grain not in self._bends:
            self._bends[grain] = [self.layered("bend-%d-%s" % (grain, axis), grain) for axis in "xy"]
        ex, ey = self._bends[grain]
        # How far each cell reaches sideways and up, as an offset into the wider source.
        side = [max(-reach, min(reach, int(p * reach * 1.4))) for p in ex]
        up = [max(-reach, min(reach, int(q * reach * 1.4))) * gw for q in ey]
        out = []
        for y in range(self.h):
            base, at = y * w, (y + reach) * gw + reach
            out.extend([source[i + a + b] for i, a, b in zip(range(at, at + w), side[base:base + w], up[base:base + w])])
        return out
