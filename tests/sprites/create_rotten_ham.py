"""Draw the rotten ham from the raw ham in icons/obj/complex_foods.dmi.

The shape and shading are the raw ham's; the flesh takes the tan and green
colours the sheet's other rotten meats use, and the hoof stays as it is.

    python3 tests/sprites/create_rotten_ham.py
"""
import re
from pathlib import Path

from PIL import Image, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT / 'icons/obj/complex_foods.dmi'
SOURCE, STATE = 'bloody_ham', 'rotten_ham'
SIZE = 32
# Dark to light, sampled from minced_meat_rotten and sausage_rotten.
RAMP = ((82, 70, 44), (120, 101, 62), (158, 134, 84), (180, 170, 110), (196, 200, 146), (214, 208, 164))


def states(text):
    """Return {state: first cell index} and the number of cells used."""
    cells, index = {}, 0
    for name, body in re.findall(r'state = "(.*?)"\n((?:\t.*\n)+)', text):
        cells[name] = index
        index += int(re.search(r'dirs = (\d+)', body)[1]) * int(re.search(r'frames = (\d+)', body)[1])
    return cells, index


def rotten(cell):
    out = cell.copy()
    flesh = {}
    for y in range(SIZE):
        for x in range(SIZE):
            r, g, b, a = cell.getpixel((x, y))
            if a and r - max(g, b) > 12:  # the hoof is grey
                flesh[x, y] = (r + g + b, a)
    low, high = min(v for v, _ in flesh.values()), max(v for v, _ in flesh.values())
    for spot, (value, alpha) in flesh.items():
        step = round((value - low) / (high - low) * (len(RAMP) - 1))
        out.putpixel(spot, RAMP[step] + (alpha,))
    return out


def main():
    image = Image.open(SHEET)
    text = image.text['Description']
    sheet = image.convert('RGBA')
    columns = sheet.width // SIZE
    cells, used = states(text)

    def corner(index):
        return index % columns * SIZE, index // columns * SIZE

    if STATE in cells:
        target = cells[STATE]
    else:
        target = used
        text = text.replace('# END DMI', 'state = "%s"\n\tdirs = 1\n\tframes = 1\n# END DMI' % STATE)
        if used >= columns * (sheet.height // SIZE):
            raise SystemExit('the sheet has no free cell')
    x, y = corner(cells[SOURCE])
    sheet.paste(rotten(sheet.crop((x, y, x + SIZE, y + SIZE))), corner(target))
    info = PngImagePlugin.PngInfo()
    info.add_text('Description', text, zip=True)
    sheet.save(SHEET, 'PNG', pnginfo=info)


if __name__ == '__main__':
    main()
