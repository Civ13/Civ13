"""Compose the native fixture's exported game sprites and masks with Pillow."""
import argparse
import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


X0, X1, Y0, Y1 = 3, 15, 3, 12
TILE = 32
SIZE = ((X1 - X0 + 1) * TILE, (Y1 - Y0 + 1) * TILE)


def position(x, y):
    return ((x - X0) * TILE, (Y1 - y) * TILE)


def stamp(image, sprites, x, y, file):
    if X0 <= x <= X1 and Y0 <= y <= Y1:
        image.alpha_composite(sprites[file], position(x, y))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("evidence", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    scene = json.loads((args.evidence / "scene.json").read_text())
    sprites = {}
    for file in args.evidence.glob("*.png"):
        with Image.open(file) as sprite:
            sprites[file.name] = sprite.convert("RGBA")
    terrain = Image.new("RGBA", SIZE)
    for x in range(X0, X1 + 1):
        for y in range(Y0, Y1 + 1):
            stamp(terrain, sprites, x, y, "grass.png")

    margin = 24
    gap = 16
    top = 129
    width = 2 * margin + 2 * gap + 3 * SIZE[0]
    card = Image.new("RGB", (width, top + SIZE[1] + 62), "#151a1a")
    draw = ImageDraw.Draw(card)
    title = ImageFont.truetype("DejaVuSans-Bold.ttf", 28)
    label = ImageFont.truetype("DejaVuSans-Bold.ttf", 18)
    detail = ImageFont.truetype("DejaVuSans.ttf", 15)
    faint = "#b6c1ba"
    draw.text((margin, 20), "Civ13 wall shadows", fill="#eef3ee", font=title)
    draw.text((margin, 60), "Same plank walls, roofed room and open ground at 45° north in spring",
              fill=faint, font=detail)

    for index, (phase, name) in enumerate((("Morning", "Morning"), ("Midday", "Noon"), ("Evening", "Evening"))):
        x_start = margin + index * (SIZE[0] + gap)
        data = scene["phases"][phase]
        azimuth, elevation = data["sun"]
        draw.text((x_start, 98), name, fill="#eef3ee", font=label)
        draw.text((x_start + 120, 101), f"Sun {azimuth:.0f}° azimuth / {elevation:.0f}° elevation",
                  fill=faint, font=detail)
        panel = terrain.copy()
        for x, y, file in data["ground"]:
            stamp(panel, sprites, x, y, file)
        for x, y, file, _ in sorted(scene["art"], key=lambda row: row[3]):
            stamp(panel, sprites, x, y, file)
        card.paste(panel.convert("RGB"), (x_start, top))

    draw.text((margin, top + SIZE[1] + 20),
              "Headless composite of exported Civ13 sprites and native shadow masks. Dream Seeker rendering unverified.",
              fill=faint, font=detail)
    card.save(args.output)


if __name__ == "__main__":
    main()
