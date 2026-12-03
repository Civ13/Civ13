"""Compose the native fixture's exported game sprites and masks with Pillow."""
import argparse
import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


ROOM = (3, 15, 3, 12)
WALL_RUN = (3, 11, 3, 13)
TILE = 32


def read_scene(directory, name):
    return json.loads((directory / f"{name}.json").read_text())


def read_sprites(directory):
    sprites = {}
    for file in directory.glob("*.png"):
        with Image.open(file) as sprite:
            sprites[file.name] = sprite.convert("RGBA")
    return sprites


def composite(bounds, grass, structure_sprites, art, mask_sprites, ground):
    x0, x1, y0, y1 = bounds
    panel = Image.new("RGBA", ((x1 - x0 + 1) * TILE, (y1 - y0 + 1) * TILE))

    def stamp(x, y, sprite):
        if x0 <= x <= x1 and y0 <= y <= y1:
            panel.alpha_composite(sprite, ((x - x0) * TILE, (y1 - y) * TILE))

    for x in range(x0, x1 + 1):
        for y in range(y0, y1 + 1):
            stamp(x, y, grass)
    for x, y, file in ground:
        stamp(x, y, mask_sprites[file])
    for x, y, file, _ in sorted(art, key=lambda row: row[3]):
        stamp(x, y, structure_sprites[file])
    return panel.convert("RGB")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("evidence", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--before", type=Path, help="Baseline fixture export for a matched dusk comparison")
    args = parser.parse_args()
    sprites = read_sprites(args.evidence)
    grass = sprites["grass.png"]

    if args.before:
        old = read_scene(args.before, "wall-closed")
        closed = read_scene(args.evidence, "wall-closed")
        opened = read_scene(args.evidence, "wall-open")
        if not old["sun"] == closed["sun"] == opened["sun"]:
            raise ValueError("Dusk comparisons require matching solar angles")
        original = read_sprites(args.before)
        title = "Civ13 wall shadows at dusk"
        subtitle = "The same roofed corner and plank wall, with the doorway open in the third panel"
        closed_art = closed["art"]
        panels = [
            ("Before · closed door", old["sun"],
             composite(WALL_RUN, grass, sprites, closed_art, original, old["ground"])),
            ("After · closed door", closed["sun"],
             composite(WALL_RUN, grass, sprites, closed_art, sprites, closed["ground"])),
            ("After · open door", opened["sun"],
             composite(WALL_RUN, grass, sprites, opened["art"], sprites, opened["ground"])),
        ]
    else:
        scene = read_scene(args.evidence, "scene")
        title = "Civ13 wall shadows"
        subtitle = "Same plank walls, roofed room and open ground at 45° north in spring"
        panels = []
        for phase, name in (("Morning", "Morning"), ("Midday", "Noon"), ("Evening", "Evening")):
            data = scene["phases"][phase]
            panels.append((name, data["sun"], composite(ROOM, grass, sprites, scene["art"], sprites, data["ground"])))

    margin = 24
    gap = 16
    top = 129
    panel_width, panel_height = panels[0][2].size
    width = 2 * margin + 2 * gap + 3 * panel_width
    card = Image.new("RGB", (width, top + panel_height + 62), "#151a1a")
    draw = ImageDraw.Draw(card)
    title_font = ImageFont.truetype("DejaVuSans-Bold.ttf", 28)
    label = ImageFont.truetype("DejaVuSans-Bold.ttf", 18)
    detail = ImageFont.truetype("DejaVuSans.ttf", 15)
    faint = "#b6c1ba"
    draw.text((margin, 20), title, fill="#eef3ee", font=title_font)
    draw.text((margin, 60), subtitle, fill=faint, font=detail)
    if args.before:
        azimuth, elevation = panels[0][1]
        draw.text((margin, 80), f"Sun {azimuth:.0f}° azimuth / {elevation:.0f}° elevation",
                  fill=faint, font=detail)

    for index, (name, (azimuth, elevation), panel) in enumerate(panels):
        x_start = margin + index * (panel_width + gap)
        draw.text((x_start, 104 if args.before else 98), name, fill="#eef3ee", font=label)
        if not args.before:
            draw.text((x_start + 120, 101), f"Sun {azimuth:.0f}° azimuth / {elevation:.0f}° elevation",
                      fill=faint, font=detail)
        card.paste(panel, (x_start, top))

    draw.text((margin, top + panel_height + 20),
              "Headless composite of Civ13 sprites and native shadow masks. Dream Seeker rendering unverified.",
              fill=faint, font=detail)
    card.save(args.output)


if __name__ == "__main__":
    main()
