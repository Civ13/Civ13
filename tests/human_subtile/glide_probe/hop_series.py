"""Glide or hop: reads walk_client_check.py's series.json and, for each hop*
clip, reports how many captured frames each tile step of the mover is spread
over and the largest single-frame jump (screen px). A glided step at glide_size
4 spreads over about 0.3 s; a hop lands in one or two frames."""
import json
import sys

import numpy as np

series = json.load(open(sys.argv[1]))
for name, s in series.items():
    if not name.startswith('hop'):
        continue
    t = np.array(s['t'])
    x = np.array(s['body_x'])
    ok = ~np.isnan(x)
    t, x = t[ok], x[ok]
    d = np.diff(x)
    moving = np.abs(d) > 0.3
    # Group moving frames into steps separated by >= 0.12 s of stillness.
    steps, cur, last = [], [], None
    for i in np.nonzero(moving)[0]:
        if last is not None and t[i] - t[last] > 0.12:
            steps.append(cur)
            cur = []
        cur.append(i)
        last = i
    if cur:
        steps.append(cur)
    spans = [round(float(t[c[-1] + 1] - t[c[0]]), 3) for c in steps]
    frames = [len(c) for c in steps]
    print(f"{name}: steps {len(steps)}, frames per step {frames}, step durations s {spans}, "
          f"largest frame jump {np.abs(d).max():.1f}px, total moved {x[-1] - x[0]:.1f}px")
