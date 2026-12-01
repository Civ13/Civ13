"""Convert the extracted, approved directional-cover prototype glyphs to DMI."""
from pathlib import Path

from PIL import Image, ImageFilter, PngImagePlugin

# Pixel masks extracted from the approved 2x concept render, reduced to one
# game tile. Kept here so regeneration needs only Pillow and the checkout.
MASKS = (
    ((255, 228, 166), ("####..###..###..####", "####..###..###..####", "##................##", "##................##")),
    ((212, 248, 219), ("####################", "####################", "##................##", "##................##")),
)

sheet = Image.new("RGBA", (128, 64))
for row, (color, lines) in enumerate(MASKS):
    alpha = Image.new("L", (32, 32))
    for y, line in enumerate(lines, 1):
        for x, pixel in enumerate(line, (32 - len(line)) // 2):
            if pixel == "#":
                alpha.putpixel((x, y), 255)
    icon = Image.new("RGBA", (32, 32), (17, 23, 17, 255))
    icon.putalpha(alpha.filter(ImageFilter.MaxFilter(3)))
    glyph = Image.new("RGBA", (32, 32), (*color, 255))
    glyph.putalpha(alpha)
    icon.alpha_composite(glyph)
    for col, angle in enumerate((180, 0, 270, 90)):  # DMI: S, N, E, W
        sheet.paste(icon.rotate(angle), (col * 32, row * 32))
desc = '# BEGIN DMI\nversion = 4.0\n\twidth = 32\n\theight = 32\n'
for state in ("partial", "stronger"):
    desc += f'state = "{state}"\n\tdirs = 4\n\tframes = 1\n'
meta = PngImagePlugin.PngInfo()
meta.add_text("Description", desc + "# END DMI\n", zip=True)
sheet.save(Path(__file__).resolve().parents[2] / "icons" / "effects" / "directional_cover.dmi", format="PNG", pnginfo=meta)
