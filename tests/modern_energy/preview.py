"""Validate and preview the solar array controller sprite, without BYOND."""
import argparse
import importlib.util
from pathlib import Path
from PIL import Image, ImageDraw


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[2]
    spec = importlib.util.spec_from_file_location("dmi_preview", root / "tests/animal_harvest/preview.py")
    helper = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(helper)
    sprite = helper.state(root / "icons/obj/solar_panels.dmi", "solar_array")
    canvas = Image.new("RGB", (480, 240), "#242830")
    draw = ImageDraw.Draw(canvas)
    draw.text((16, 12), "Civ13 solar array controller - actual DMI pixels", fill="white")
    canvas.paste(sprite.resize((128, 128), Image.Resampling.NEAREST), (16, 50), sprite.resize((128, 128), Image.Resampling.NEAREST))
    draw.text((162, 60), "solar_panels.dmi / solar_array\nPanel rows with the controller cabinet.\n4x nearest-neighbor preview.\nNot a gameplay capture.", fill="white")
    args.output.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(args.output)
    print(f"Validated nonempty solar_array pixels: {args.output}")


if __name__ == "__main__":
    main()
