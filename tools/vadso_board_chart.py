"""Regenerate the Vadso wall board's static surface chart with python3 -m tools.vadso_board_chart."""
from pathlib import Path

from PIL import Image, ImageColor, ImageDraw, ImageFont

from .mapmerge2.dmm import DMM


ROOT = Path(__file__).resolve().parents[1]
COLORS = {
    "Land": "#c6cbaa",
    "Woodland": "#708768",
    "Rock": "#8e8b82",
    "Sand": "#e2d3a1",
    "Water": "#739daa",
    "Shallows": "#a6c6c5",
    "Road": "#f4eace",
    "Built area": "#555951",
}


def terrain(tile):
    paths = [atom.split("{", 1)[0] for atom in tile]
    # In a DMM tile with stacked turfs, BYOND displays the last one over the others.
    ground = next(path for path in reversed(paths) if path.startswith("/turf/"))
    if ground.startswith("/turf/floor/beach/water/deep"):
        return "Water"
    if ground.startswith("/turf/floor/beach/water"):
        return "Shallows"
    if ground.startswith("/turf/floor/beach/sand"):
        return "Sand"
    if ground.startswith("/turf/wall/rockwall"):
        return "Rock"
    if ground.startswith(("/turf/floor/plating/road", "/turf/floor/plating/cobblestone")) or any(
        path.startswith("/obj/covers/road") for path in paths
    ):
        return "Road"
    if ground.startswith(("/turf/wall", "/turf/floor/wood", "/turf/floor/plating")) or any(
        path.startswith(("/obj/roof/", "/obj/covers/wood_wall", "/obj/covers/stone_wall", "/obj/covers/generic_wall"))
        for path in paths
    ):
        return "Built area"
    if any(path.startswith("/obj/structure/wild/tree") for path in paths):
        return "Woodland"
    return "Land"


def main():
    layout = DMM.from_file(ROOT / "maps/milsim/vadso_city.dmm")
    surface = Image.new("RGB", (layout.size.x, layout.size.y))
    colors = {key: ImageColor.getrgb(COLORS[terrain(tile)]) for key, tile in layout.dictionary.items()}
    for (x, y, z), key in layout.grid.items():
        if z == 1:
            surface.putpixel((x - 1, layout.size.y - y), colors[key])

    chart = Image.new("RGB", (600, 600), "#f6f2e7")
    draw = ImageDraw.Draw(chart)
    ink = "#343b35"
    title_font = ImageFont.load_default(size=23)
    label_font = ImageFont.load_default(size=14)
    draw.text((14, 10), "Vadso City", fill=ink, font=title_font)
    draw.text((567, 14), "N", fill=ink, font=label_font)
    draw.polygon([(585, 12), (580, 26), (585, 23), (590, 26)], fill=ink)
    width = 572
    height = round(width * surface.height / surface.width)
    chart.paste(surface.resize((width, height), Image.Resampling.NEAREST), (14, 42))
    draw.rectangle((13, 41, 14 + width, 42 + height), outline=ink)
    for index, (name, color) in enumerate(COLORS.items()):
        x = 14 + 146 * (index % 4)
        y = 535 + 27 * (index // 4)
        draw.rectangle((x, y + 2, x + 12, y + 14), fill=color, outline=ink)
        draw.text((x + 18, y), name, fill=ink, font=label_font)
    chart.save(ROOT / "icons/vadso_city_chart.png", optimize=True)


if __name__ == "__main__":
    main()
