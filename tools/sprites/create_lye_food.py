"""Draw icons/obj/food/lye_food.dmi: food made with lye water (code/modules/1713/lye_work.dm).

Each state recolours a sprite already in icons/obj/food/food.dmi.

    python3 tools/sprites/create_lye_food.py
"""
import re
from pathlib import Path

from PIL import Image, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'icons/obj/food/food.dmi'
TARGET = ROOT / 'icons/obj/food/lye_food.dmi'
SIZE = 32


def frames(path):
    sheet = Image.open(path)
    text = sheet.text['Description']
    sheet = sheet.convert('RGBA')
    columns, index, found = sheet.width // SIZE, 0, {}
    for name, body in re.findall(r'state = "([^"]*)"\n((?:\t[^\n]*\n)*)', text):
        x, y = index % columns * SIZE, index // columns * SIZE
        found.setdefault(name, sheet.crop((x, y, x + SIZE, y + SIZE)))
        index += int(re.search(r'dirs = (\d+)', body)[1]) * int(re.search(r'frames = (\d+)', body)[1])
    return found


def ramp(image, colours, keep=lambda pixel: False):
    """Map the picture's own shades, dark to light, onto colours."""
    def light(p):
        return p[0] * 3 + p[1] * 6 + p[2]
    pixels = image.load()
    spots = [(x, y) for x in range(SIZE) for y in range(SIZE) if pixels[x, y][3] and not keep(pixels[x, y])]
    low, high = min(light(pixels[s]) for s in spots), max(light(pixels[s]) for s in spots)
    out = image.copy()
    for spot in spots:
        step = (light(pixels[spot]) - low) / max(1, high - low)
        out.putpixel(spot, colours[min(len(colours) - 1, int(step * len(colours)))] + (pixels[spot][3],))
    return out


def olives(image):
    """Green olives: each dark blob gets a lit upper left and a shaded lower edge."""
    alpha = image.getchannel('A').load()
    out = Image.new('RGBA', image.size)
    solid = lambda x, y: 0 <= x < SIZE and 0 <= y < SIZE and alpha[x, y] > 0
    for x in range(SIZE):
        for y in range(SIZE):
            if not solid(x, y):
                continue
            colour = (118, 130, 48)
            if not solid(x, y + 1):
                colour = (66, 76, 26)
            elif not solid(x, y - 1):
                colour = (160, 170, 84)
            out.putpixel((x, y), colour + (255,))
    return out


def main():
    food = frames(SOURCE)
    bowl = food['boiledrice']
    # The bowl is tan (red clearly over blue); the rice in it is grey to white.
    states = {
        'hominy': ramp(bowl, [(190, 160, 92), (222, 196, 124), (240, 222, 160), (250, 240, 200)], lambda p: p[0] - p[2] > 12),
        'cured_olives': olives(food['olives']),
        'lutefisk': ramp(food['fishfillet'], [(168, 164, 132), (206, 202, 172), (226, 224, 198), (244, 243, 226)]),
        'rawpretzel': ramp(food['poppypretzel'], [(150, 126, 84), (206, 184, 136), (226, 208, 164), (242, 230, 196)]),
        'pretzel': ramp(food['poppypretzel'], [(52, 24, 10), (104, 50, 18), (142, 74, 28), (190, 114, 54)]),
    }
    sheet = Image.new('RGBA', (SIZE * len(states), SIZE))
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
    for index, (name, picture) in enumerate(states.items()):
        sheet.paste(picture, (index * SIZE, 0))
        text += f'state = "{name}"\n\tdirs = 1\n\tframes = 1\n'
    info = PngImagePlugin.PngInfo()
    info.add_text('Description', text + '# END DMI\n', zip=True)
    sheet.save(TARGET, 'PNG', pnginfo=info)


if __name__ == '__main__':
    main()
