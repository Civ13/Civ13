"""Original scripted art for fire smoke drifting in the open air.

Indoors, fire smoke fills each tile with the square "smoke" state of
icons/effects/effects.dmi, and the walls hide its edges. Under the open sky a
lone tile of that drew as a hard-edged square patch. This sheet is a round,
feathered wisp twice a tile wide, so neighbouring wisps run together and a
lone one fades out with no edge.

Every pixel comes from the formula in this file; there is no external, traced
or generated artwork. Released under Civ13's AGPL-3.0 licence. Run with Pillow
from the repository root:

    python3 tests/sprites/create_fire_haze.py [--check] [--preview sheet.png]

It owns icons/effects/fire_haze.dmi, state "haze": 64x64, four looping frames.
The game draws it 16 pixels down and left so it is centred on its tile.
To change the look, edit this script and rerun it; do not hand-edit the DMI.
"""
import math
import sys
from pathlib import Path
from PIL import Image, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
DMI = 'icons/effects/fire_haze.dmi'
SIZE = 64
FRAMES = 4
DELAY = 4
# the grey of the indoor smoke state, so the two read as the same smoke
GREY = (171, 171, 171)
# The densest part is as dense as the indoor state's densest part.
PEAK_ALPHA = 178
REACH = 30.0          # pixels from the centre to where it has faded to nothing


def density(x, y, frame):
    """0..1: a soft round body, thinned by slow billows that turn with the frame."""
    cx = cy = (SIZE - 1) / 2.0
    dx, dy = x - cx, y - cy
    d = math.hypot(dx, dy) / REACH
    if d >= 1.0:
        return 0.0
    body = (1.0 - d * d) ** 1.6
    turn = frame * math.pi / 2.0
    billow = (math.sin(dx / 6.5 + turn) * math.cos(dy / 7.5 - turn)
              + 0.6 * math.sin((dx + dy) / 4.3 - turn)
              + 0.4 * math.cos((dx - dy) / 3.1 + turn))
    return max(0.0, min(1.0, body * (0.72 + 0.14 * billow)))


def frame_image(frame):
    im = Image.new('RGBA', (SIZE, SIZE))
    for y in range(SIZE):
        for x in range(SIZE):
            alpha = int(round(PEAK_ALPHA * density(x, y, frame)))
            if alpha > 2:
                im.putpixel((x, y), GREY + (alpha,))
    return im


def build():
    frames = [frame_image(f) for f in range(FRAMES)]
    sheet = Image.new('RGBA', (SIZE * FRAMES, SIZE))
    for i, f in enumerate(frames):
        sheet.paste(f, (i * SIZE, 0))
    text = ('# BEGIN DMI\nversion = 4.0\n\twidth = %d\n\theight = %d\nstate = "haze"\n\tdirs = 1\n\tframes = %d\n\tdelay = %s\n# END DMI\n'
            % (SIZE, SIZE, FRAMES, ','.join([str(DELAY)] * FRAMES)))
    return sheet, text, frames


def preview(frames, out, scale=4):
    """A lone wisp and a row of three on grass-green, at each frame."""
    tile = 32
    ground = (96, 124, 76, 255)
    sheet = Image.new('RGBA', (7 * tile, FRAMES * 3 * tile), ground)
    for f, im in enumerate(frames):
        top = f * 3 * tile
        for tx in (1, 3, 4, 5):
            sheet.alpha_composite(im, (tx * tile - 16, top + tile - 16))
    sheet.resize((sheet.width * scale, sheet.height * scale), Image.NEAREST).save(out)
    print('wrote', out)


def main():
    sheet, text, frames = build()
    path = ROOT / DMI
    if '--preview' in sys.argv:
        preview(frames, sys.argv[sys.argv.index('--preview') + 1])
        return 0
    if '--check' in sys.argv:
        ok = False
        if path.exists():
            old = Image.open(path)
            ok = old.info.get('Description') == text and old.size == sheet.size and old.convert('RGBA').tobytes() == sheet.tobytes()
        print('%s %s' % (DMI, 'matches' if ok else 'DIFFERS from the script'))
        return 0 if ok else 1
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    sheet.save(path, format='PNG', pnginfo=meta, optimize=True)
    print('wrote', DMI)
    return 0


if __name__ == '__main__':
    sys.exit(main())
