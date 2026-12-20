"""Agent walks: reads walk_client_check.py's series.json and, for each agent_*
clip, reports how the walker (fixed camera) or the camera (follow) moved:
the share of 50 Hz frames with no motion while walking, the largest per-frame
jump, and backward jerks (motion against the walk, in screen px)."""
import json
import sys

import numpy as np

SIGN = {'east': (0, 1), 'west': (0, -1), 'north': (1, -1), 'south': (1, 1)}


def motion(t, p, sign):
    ok = ~np.isnan(p)
    if not sign:  # camera phase has no fixed sign: take the walk's
        sign = 1 if np.nanmean(p[-5:]) >= np.nanmean(p[:5]) else -1
    t, p = t[ok], p[ok] * sign
    d = np.diff(p)
    moving = np.nonzero(np.abs(d) > 0.3)[0]
    if not len(moving):
        return None
    t0, t1 = t[moving[0]], t[moving[-1] + 1]
    grid = np.arange(t0, t1, 0.02)
    held = p[np.searchsorted(t, grid, side='right') - 1]
    span = (t >= t0) & (t <= t1)
    dd = np.diff(p[span])
    return {'walking_s': round(float(t1 - t0), 2), 'distance_px': round(float(p[span][-1] - p[span][0]), 1),
            'still_50hz': round(float(np.mean(np.abs(np.diff(held)) < 0.2)), 3),
            'largest_frame_jump_px': round(float(np.abs(dd).max()), 1),
            'backward_frames': int((dd < -0.5).sum()), 'largest_backward_px': round(float(max(0, -dd.min())), 1)}


rows = {}
series = json.load(open(sys.argv[1]))
series = series.get('series', series)
for name, s in series.items():
    if not name.startswith('agent'):
        continue
    t = np.array(s['t'])
    axis, sign = SIGN[name.rsplit('_', 1)[1]]
    body = np.array(s['body_y' if axis else 'body_x'], dtype=float)
    row = {'walker_on_screen': motion(t, body, sign)}
    if '_fixed_' not in name:
        cam = np.array(s['camera'], dtype=float)
        row['camera'] = motion(t, cam, 0)
        row['walker_swing_px'] = round(float(np.nanmax(np.abs(body - np.nanmedian(body[:5])))), 1)
    rows[name] = row
    print(name, json.dumps(row))
